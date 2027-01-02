#!/usr/bin/env python3
"""Thai translation pack builder for reFrozen (Warcraft III 1.26a).

Pure Python 3 stdlib (runs on host PC and directly on R36H playOS):
  1. Applies Thai PUA pre-shaping (matching scripts/build_thai_font.py) and
     color-tag-safe line wrapping to in-game strings (war3map.wts, CampaignStrings.txt).
  2. Leaves FMV cinematic captions (UI/Captions/Tutorial*.txt) in standard UTF-8
     Unicode Thai (U+0E00-U+0E7F) because src/cinematic_player.cpp shapes them natively.
  3. Reads the user's read-only war3.mpq, extracts Maps/Campaign/Prologue01.w3m
     in memory, replaces war3map.wts inside the .w3m MPQ v1 archive, and writes
     the patched .w3m to the output override directory.
"""
import argparse
import os
import re
import shutil
import struct
import sys
import zlib

# ---- MPQ v1 Constants & Crypto ----------------------------------------------

MPQ_FILE_IMPLODE     = 0x00000100
MPQ_FILE_COMPRESS    = 0x00000200
MPQ_FILE_ENCRYPTED   = 0x00010000
MPQ_FILE_FIX_KEY     = 0x00020000
MPQ_FILE_SINGLE_UNIT = 0x01000000
MPQ_FILE_EXISTS      = 0x80000000


def _build_crypt_table():
    tbl = [0] * 0x500
    seed = 0x00100001
    for i in range(0x100):
        idx = i
        for _ in range(5):
            seed = (seed * 125 + 3) % 0x2AAAAB
            t1 = (seed & 0xFFFF) << 16
            seed = (seed * 125 + 3) % 0x2AAAAB
            t2 = seed & 0xFFFF
            tbl[idx] = t1 | t2
            idx += 0x100
    return tbl


_CRYPT = _build_crypt_table()


def mpq_hash(name: str, hash_type: int) -> int:
    seed1 = 0x7FED7FED
    seed2 = 0xEEEEEEEE
    for ch in name.upper().encode("ascii"):
        seed1 = (_CRYPT[(hash_type << 8) + ch] ^ ((seed1 + seed2) & 0xFFFFFFFF)) & 0xFFFFFFFF
        seed2 = (ch + seed1 + seed2 + (seed2 << 5) + 3) & 0xFFFFFFFF
    return seed1


def mpq_decrypt(data: bytes, key: int) -> bytes:
    n = len(data) // 4
    vals = list(struct.unpack(f"<{n}I", data[: n * 4]))
    seed = 0xEEEEEEEE
    for i in range(n):
        seed = (seed + _CRYPT[0x400 + (key & 0xFF)]) & 0xFFFFFFFF
        ch = vals[i] ^ ((key + seed) & 0xFFFFFFFF)
        key = (((~key << 21) + 0x11111111) | (key >> 11)) & 0xFFFFFFFF
        seed = (ch + seed + (seed << 5) + 3) & 0xFFFFFFFF
        vals[i] = ch
    return struct.pack(f"<{n}I", *vals) + data[n * 4 :]


def mpq_encrypt(data: bytes, key: int) -> bytes:
    n = len(data) // 4
    vals = list(struct.unpack(f"<{n}I", data[: n * 4]))
    seed = 0xEEEEEEEE
    for i in range(n):
        seed = (seed + _CRYPT[0x400 + (key & 0xFF)]) & 0xFFFFFFFF
        ch = vals[i]
        vals[i] = ch ^ ((key + seed) & 0xFFFFFFFF)
        key = (((~key << 21) + 0x11111111) | (key >> 11)) & 0xFFFFFFFF
        seed = (ch + seed + (seed << 5) + 3) & 0xFFFFFFFF
    return struct.pack(f"<{n}I", *vals) + data[n * 4 :]


class MpqReader:
    def __init__(self, path_or_bytes):
        if isinstance(path_or_bytes, (bytes, bytearray)):
            self._buf = bytes(path_or_bytes)
            self._fp = None
            total_size = len(self._buf)
        else:
            self._buf = None
            self._fp = open(path_or_bytes, "rb")
            self._fp.seek(0, os.SEEK_END)
            total_size = self._fp.tell()
        off = 0
        while off < total_size:
            if self._pread(off, 4) == b"MPQ\x1a":
                break
            off += 512
        else:
            raise ValueError("No MPQ header found")
        self.base = off
        (
            self.sig,
            self.hdr_size,
            self.arch_size,
            self.fmt_ver,
            self.sec_shift,
            self.ht_off,
            self.bt_off,
            self.ht_cnt,
            self.bt_cnt,
        ) = struct.unpack_from("<4sIIHHIIII", self._pread(off, 32), 0)
        self.sector_size = 512 << self.sec_shift
        ht_raw = mpq_decrypt(
            self._pread(off + self.ht_off, self.ht_cnt * 16),
            mpq_hash("(hash table)", 3),
        )
        bt_raw = mpq_decrypt(
            self._pread(off + self.bt_off, self.bt_cnt * 16),
            mpq_hash("(block table)", 3),
        )
        self.ht = [list(struct.unpack_from("<IIHHI", ht_raw, i * 16)) for i in range(self.ht_cnt)]
        self.bt = [list(struct.unpack_from("<IIII", bt_raw, i * 16)) for i in range(self.bt_cnt)]

    def _pread(self, offset: int, size: int) -> bytes:
        if self._buf is not None:
            return self._buf[offset : offset + size]
        self._fp.seek(offset)
        return self._fp.read(size)

    def close(self):
        if self._fp is not None:
            self._fp.close()
            self._fp = None

    def find_index(self, name: str):
        n = len(self.ht)
        idx = mpq_hash(name, 0) % n
        ha = mpq_hash(name, 1)
        hb = mpq_hash(name, 2)
        for step in range(n):
            e = self.ht[(idx + step) % n]
            if e[4] == 0xFFFFFFFF:
                return None
            if e[0] == ha and e[1] == hb and e[4] < len(self.bt):
                return e[4]
        return None

    def read(self, name: str) -> bytes:
        bidx = self.find_index(name)
        if bidx is None:
            raise KeyError(name)
        off, csize, fsize, flags = self.bt[bidx]
        raw = self._pread(self.base + off, csize)
        if fsize == 0:
            return b""
        base_name = name.replace("/", "\\").split("\\")[-1]
        key = mpq_hash(base_name, 3)
        if flags & MPQ_FILE_FIX_KEY:
            key = ((key + off) ^ fsize) & 0xFFFFFFFF
        if flags & MPQ_FILE_SINGLE_UNIT:
            if flags & MPQ_FILE_ENCRYPTED:
                raw = mpq_decrypt(raw, key)
            if (flags & MPQ_FILE_COMPRESS) and len(raw) < fsize:
                return self._decompress(raw)
            return raw[:fsize]
        if not (flags & (MPQ_FILE_COMPRESS | MPQ_FILE_IMPLODE)):
            if flags & MPQ_FILE_ENCRYPTED:
                out = bytearray()
                n_sec = (fsize + self.sector_size - 1) // self.sector_size
                for i in range(n_sec):
                    s = raw[i * self.sector_size : (i + 1) * self.sector_size]
                    out.extend(mpq_decrypt(s, (key + i) & 0xFFFFFFFF))
                return bytes(out[:fsize])
            return raw[:fsize]
        n_sec = (fsize + self.sector_size - 1) // self.sector_size
        ofs_len = (n_sec + 1) * 4
        ofs_raw = raw[:ofs_len]
        if flags & MPQ_FILE_ENCRYPTED:
            ofs_raw = mpq_decrypt(ofs_raw, (key - 1) & 0xFFFFFFFF)
        offsets = struct.unpack(f"<{n_sec + 1}I", ofs_raw)
        out = bytearray()
        for i in range(n_sec):
            s = raw[offsets[i] : offsets[i + 1]]
            if flags & MPQ_FILE_ENCRYPTED:
                s = mpq_decrypt(s, (key + i) & 0xFFFFFFFF)
            expect = min(self.sector_size, fsize - len(out))
            if len(s) == expect:
                out.extend(s)
            elif flags & MPQ_FILE_COMPRESS:
                out.extend(self._decompress(s))
            else:
                raise NotImplementedError(f"Unsupported flags 0x{flags:x} for {name}")
        return bytes(out[:fsize])

    @staticmethod
    def _decompress(s: bytes) -> bytes:
        if s[0] == 0x02:
            return zlib.decompress(s[1:])
        raise NotImplementedError(f"Unsupported MPQ compression 0x{s[0]:02x}")


def _pack_mpq_zlib_sectors(payload: bytes, sector_size: int) -> bytes:
    """Pack payload into MPQ v1 zlib-compressed sector table format (flags 0x80000200)."""
    fsize = len(payload)
    if fsize == 0:
        return b""
    n_sec = (fsize + sector_size - 1) // sector_size
    offsets = [(n_sec + 1) * 4]
    chunks = []
    for i in range(n_sec):
        raw_sec = payload[i * sector_size : (i + 1) * sector_size]
        comp = b"\x02" + zlib.compress(raw_sec, 6)
        chunk = comp if len(comp) < len(raw_sec) else raw_sec
        chunks.append(chunk)
        offsets.append(offsets[-1] + len(chunk))
    return struct.pack(f"<{n_sec + 1}I", *offsets) + b"".join(chunks)


def patch_mpq_file_in_archive(archive_bytes: bytes, target_name: str, new_payload: bytes) -> bytes:
    """Replace an existing file inside an MPQ v1 archive (e.g., war3map.wts inside a .w3m).

    Preserves the HM3W prefix header and all other files/raw sectors byte-for-byte,
    compresses the replacement payload in Blizzard's standard zlib-sector format (0x80000200),
    updates the (attributes) CRC32 entry so Storm.dll passes integrity verification,
    and rewrites the encrypted hash & block tables.
    """
    m = MpqReader(archive_bytes)
    bidx = m.find_index(target_name)
    if bidx is None:
        raise KeyError(f"{target_name} not found in archive")

    prefix = archive_bytes[: m.base]
    mpq_body = bytearray(archive_bytes[m.base : m.base + m.arch_size])

    def append_block(block_idx: int, raw_data: bytes):
        while len(mpq_body) % 4 != 0:
            mpq_body.append(0)
        off = len(mpq_body)
        packed = _pack_mpq_zlib_sectors(raw_data, m.sector_size)
        mpq_body.extend(packed)
        m.bt[block_idx] = [off, len(packed), len(raw_data), MPQ_FILE_EXISTS | MPQ_FILE_COMPRESS]

    append_block(bidx, new_payload)

    # Update (attributes) CRC32 table if present (Storm.dll validates CRC32 on read!)
    attr_idx = m.find_index("(attributes)")
    if attr_idx is not None:
        attr_data = bytearray(m.read("(attributes)"))
        if len(attr_data) >= 8 + len(m.bt) * 4:
            ver, aflags = struct.unpack_from("<II", attr_data, 0)
            if aflags & 0x01:  # CRC32 array present
                new_crc = zlib.crc32(new_payload) & 0xFFFFFFFF
                struct.pack_into("<I", attr_data, 8 + bidx * 4, new_crc)
                # (attributes)'s own CRC entry is always 0
                struct.pack_into("<I", attr_data, 8 + attr_idx * 4, 0)
                append_block(attr_idx, bytes(attr_data))

    # Write updated encrypted hash table & block table at the end
    while len(mpq_body) % 4 != 0:
        mpq_body.append(0)
    new_ht_off = len(mpq_body)
    ht_plain = b"".join(struct.pack("<IIHHI", *e) for e in m.ht)
    mpq_body.extend(mpq_encrypt(ht_plain, mpq_hash("(hash table)", 3)))

    new_bt_off = len(mpq_body)
    bt_plain = b"".join(struct.pack("<IIII", *e) for e in m.bt)
    mpq_body.extend(mpq_encrypt(bt_plain, mpq_hash("(block table)", 3)))

    new_arch_size = len(mpq_body)
    struct.pack_into(
        "<4sIIHHIIII",
        mpq_body,
        0,
        b"MPQ\x1a",
        m.hdr_size,
        new_arch_size,
        m.fmt_ver,
        m.sec_shift,
        new_ht_off,
        new_bt_off,
        m.ht_cnt,
        m.bt_cnt,
    )
    return prefix + bytes(mpq_body)


# ---- Thai PUA Pre-Shaper (matches scripts/build_thai_font.py) ---------------

TALL_ASCENDERS = set("\u0E1B\u0E1D\u0E1F\u0E2C")  # ป ฝ ฟ ฬ
DEEP_DESCENDERS = set("\u0E0E\u0E0F")              # ฎ ฏ
WIDE_CONSONANTS = set("\u0E13\u0E0D\u0E12\u0E0C")  # ณ ญ ฒ ฌ (adv ~900-927)

UPPER_VOWEL_LEFT = {
    "\u0E34": "\uF701",  # ิ
    "\u0E35": "\uF702",  # ี
    "\u0E36": "\uF703",  # ึ
    "\u0E37": "\uF704",  # ื
    "\u0E31": "\uF710",  # ั
    "\u0E4D": "\uF711",  # ํ
    "\u0E47": "\uF712",  # ็
}
UPPER_VOWELS = set(UPPER_VOWEL_LEFT.keys())

LOWER_VOWEL_LOW = {
    "\u0E38": "\uF718",  # ุ
    "\u0E39": "\uF719",  # ู
    "\u0E3A": "\uF71A",  # ฺ
}
LOWER_VOWELS = set(LOWER_VOWEL_LOW.keys())

TONES = ["\u0E48", "\u0E49", "\u0E4A", "\u0E4B", "\u0E4C"]
TONE_LOW_LEFT   = {ch: chr(0xF705 + i) for i, ch in enumerate(TONES)}
TONE_LOW        = {ch: chr(0xF70A + i) for i, ch in enumerate(TONES)}
TONE_HIGH_LEFT  = {ch: chr(0xF713 + i) for i, ch in enumerate(TONES)}
TONE_HIGH       = {ch: chr(0xF71B + i) for i, ch in enumerate(TONES)}
TONE_WIDE_LOW   = {ch: chr(0xF720 + i) for i, ch in enumerate(TONES)}
TONE_WIDE_HIGH  = {ch: chr(0xF725 + i) for i, ch in enumerate(TONES)}
TONE_SET        = set(TONES)

THAI_COMBINING = UPPER_VOWELS | LOWER_VOWELS | TONE_SET | {"\u0E4E"}


def shape_thai_pua(text: str) -> str:
    """Convert standard Unicode Thai into pre-shaped PUA codepoints for WC3 1.26a."""
    # Step 1: Decompose Sara Am (U+0E33) when preceded by a tone mark:
    #   <consonant><tone>ำ  ->  <consonant>ํ<tone>า
    # Also decompose plain ำ after tall ascender (ปำ, ฝำ, ฟำ) -> ป + ํ(left) + า
    chars = list(text)
    norm = []
    i = 0
    while i < len(chars):
        ch = chars[i]
        if ch == "\u0E33":  # ำ
            if norm and norm[-1] in TONE_SET:
                tone = norm.pop()
                norm.append("\u0E4D")
                norm.append(tone)
                norm.append("\u0E32")
            else:
                norm.append("\u0E4D")
                norm.append("\u0E32")
        else:
            norm.append(ch)
        i += 1

    # Step 2: Context-aware PUA mapping per consonant cluster.
    # VERIFIED ON R36H: WC3's FreeType renderer ignores negative xMin/lsb and draws
    # zero-advance marks forward from pen_x (over the NEXT glyph). Therefore we emit
    # each Thai cluster as <shaped_combining_marks><base_consonant> so the marks and
    # the consonant share the exact same pen_x!
    out = []
    i = 0
    n = len(norm)
    while i < n:
        ch = norm[i]
        # Collect any combining marks attached to this base character
        if ch not in THAI_COMBINING:
            base_ch = ch
            marks = []
            has_upper = False
            j = i + 1
            while j < n and norm[j] in THAI_COMBINING:
                m = norm[j]
                if m in UPPER_VOWELS:
                    has_upper = True
                    marks.append(UPPER_VOWEL_LEFT[m] if base_ch in TALL_ASCENDERS else m)
                elif m in LOWER_VOWELS:
                    marks.append(LOWER_VOWEL_LOW[m] if base_ch in DEEP_DESCENDERS else m)
                elif m in TONE_SET:
                    tall = base_ch in TALL_ASCENDERS
                    wide = base_ch in WIDE_CONSONANTS
                    if has_upper:
                        if tall:
                            marks.append(TONE_HIGH_LEFT[m])
                        elif wide:
                            marks.append(TONE_WIDE_HIGH[m])
                        else:
                            marks.append(TONE_HIGH[m])
                    else:
                        if tall:
                            marks.append(TONE_LOW_LEFT[m])
                        elif wide:
                            marks.append(TONE_WIDE_LOW[m])
                        else:
                            marks.append(TONE_LOW[m])
                else:
                    marks.append(m)
                j += 1
            # Emit marks BEFORE base_ch so zero-advance marks render over base_ch
            out.extend(marks)
            out.append(base_ch)
            i = j
        else:
            out.append(ch)
            i += 1
    return "".join(out)


# ---- WC3 Color-Tag-Safe Line Wrapper ----------------------------------------

_COLOR_TAG_RE = re.compile(r"\|c[0-9a-fA-F]{8}|\|r")


def visual_len(s: str) -> int:
    """Count visual character columns (ignoring WC3 color tags and Thai combining marks)."""
    stripped = _COLOR_TAG_RE.sub("", s)
    return sum(1 for ch in stripped if ch not in THAI_COMBINING and not (0xF700 <= ord(ch) <= 0xF71F))


def shape_wts(src_text: str) -> str:
    """Pre-shape all STRING { ... } bodies in a war3map.wts file to Thai PUA."""
    # Preserve CRLF line endings and UTF-8 BOM
    if src_text.startswith("\ufeff"):
        src_text = src_text[1:]

    def repl(m):
        header = m.group(1)
        body = m.group(2)
        shaped = shape_thai_pua(body)
        return f"{header}\r\n{{\r\n{shaped}\r\n}}"

    # Normalize to LF for matching (allowing optional // comment lines between STRING N and {), emit CRLF
    lf = src_text.replace("\r\n", "\n")
    out = re.sub(r"(STRING\s+\d+(?:\n//[^\n]*)*)\n\{\n(.*?)\n\}", repl, lf, flags=re.DOTALL)
    out = out.replace("\r\n", "\n").replace("\n", "\r\n")
    return "\ufeff" + out


def patch_campaign_strings(orig_bytes: bytes, patch_ini_path: str) -> bytes:
    """Apply translated [Section] Key=Value overrides onto original UI/CampaignStrings.txt."""
    overrides = {}
    cur_sec = None
    with open(patch_ini_path, "r", encoding="utf-8-sig") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("//") or line.startswith("#"):
                continue
            if line.startswith("[") and line.endswith("]"):
                cur_sec = line[1:-1].strip()
                overrides.setdefault(cur_sec, {})
            elif "=" in line and cur_sec is not None:
                k, v = line.split("=", 1)
                k = k.strip()
                v = v.strip()
                # Preserve quotes if present, shape inner text
                if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
                    v = '"' + shape_thai_pua(v[1:-1]) + '"'
                else:
                    v = shape_thai_pua(v)
                overrides[cur_sec][k] = v

    orig_lines = orig_bytes.decode("utf-8", errors="replace").replace("\r\n", "\n").split("\n")
    out_lines = []
    cur_sec = None
    for line in orig_lines:
        s = line.strip()
        if s.startswith("[") and s.endswith("]"):
            cur_sec = s[1:-1].strip()
            out_lines.append(line)
        elif "=" in line and cur_sec in overrides:
            k = line.split("=", 1)[0].strip()
            if k in overrides[cur_sec]:
                out_lines.append(f"{k}={overrides[cur_sec][k]}")
            else:
                out_lines.append(line)
        else:
            out_lines.append(line)
    return ("\r\n".join(out_lines)).encode("utf-8")


def build_pack(war3_mpq: str, src_dir: str, font_path: str, out_dir: str) -> None:
    game_dir = os.path.dirname(os.path.abspath(war3_mpq))
    mpqs = []
    # Priority order: War3Patch.mpq -> War3xlocal.mpq -> War3x.mpq -> war3.mpq
    for mname in ("War3Patch.mpq", "War3xlocal.mpq", "War3xLocal.mpq", "War3x.mpq"):
        mp = os.path.join(game_dir, mname)
        if os.path.isfile(mp):
            mpqs.append((mname, MpqReader(mp)))
    mpqs.append(("war3.mpq", MpqReader(war3_mpq)))

    def read_from_mpqs(rel_path: str):
        for _, r in mpqs:
            if r.find_index(rel_path) is not None:
                return r.read(rel_path)
        return None

    # 1. Fonts/FRIZQT__.ttf
    fonts_out = os.path.join(out_dir, "Fonts")
    os.makedirs(fonts_out, exist_ok=True)
    shutil.copy2(font_path, os.path.join(fonts_out, "FRIZQT__.ttf"))

    # 2. UI/CampaignStrings.txt (RoC) & UI/CampaignStrings_exp.txt (TFT)
    ui_out = os.path.join(out_dir, "UI")
    os.makedirs(ui_out, exist_ok=True)
    for ini_name, mpq_rel, out_name in (
        ("CampaignStrings_patch.ini", "UI\\CampaignStrings.txt", "CampaignStrings.txt"),
        ("CampaignStrings_exp_patch.ini", "UI\\CampaignStrings_exp.txt", "CampaignStrings_exp.txt"),
    ):
        camp_patch = os.path.join(src_dir, ini_name)
        if os.path.isfile(camp_patch):
            orig_camp = read_from_mpqs(mpq_rel)
            if orig_camp is not None:
                patched_camp = patch_campaign_strings(orig_camp, camp_patch)
                with open(os.path.join(ui_out, out_name), "wb") as f:
                    f.write(patched_camp)
                # War3Patch.mpq contains UI\CampaignStrings_exp.txt and takes precedence
                # over loose local files in Storm.dll on Linux/reFrozen; write a patched
                # override/War3Patch.mpq copy for language=th (leaving gamedata untouched).
                if out_name == "CampaignStrings_exp.txt":
                    wp_path = os.path.join(game_dir, "War3Patch.mpq")
                    if os.path.isfile(wp_path):
                        with open(wp_path, "rb") as wf:
                            wp_bytes = wf.read()
                        wp_reader = MpqReader(wp_bytes)
                        has_exp = wp_reader.find_index(mpq_rel) is not None
                        wp_reader.close()
                        if has_exp:
                            patched_wp = patch_mpq_file_in_archive(wp_bytes, mpq_rel, patched_camp)
                            verify_wp = MpqReader(patched_wp).read(mpq_rel)
                            assert verify_wp == patched_camp, "Patched War3Patch.mpq verification mismatch!"
                            with open(os.path.join(out_dir, "War3Patch.mpq"), "wb") as wf:
                                wf.write(patched_wp)
                            print(f"Patched War3Patch.mpq OK ({len(patched_wp)} bytes, {mpq_rel}={len(patched_camp)} bytes)")

    # 3. UI/Captions/*.txt (Standard UTF-8 Thai — NO PUA! cinematic_player.cpp shapes natively)
    cap_out = os.path.join(ui_out, "Captions")
    os.makedirs(cap_out, exist_ok=True)
    for fname in sorted(os.listdir(src_dir)):
        if not fname.lower().endswith(".txt"):
            continue
        cap_src = os.path.join(src_dir, fname)
        if os.path.isfile(cap_src):
            raw = open(cap_src, "r", encoding="utf-8-sig").read()
            crlf = raw.replace("\r\n", "\n").replace("\n", "\r\n")
            with open(os.path.join(cap_out, fname), "wb") as f:
                f.write(crlf.encode("utf-8"))

    # 3.5. UI/ overrides (FDF story dialogs, MiscUI.txt font heights, etc.)
    src_ui = os.path.join(src_dir, "UI")
    ui_ov_cnt = 0
    if os.path.isdir(src_ui):
        for root, _, files in os.walk(src_ui):
            for fname in sorted(files):
                src_p = os.path.join(root, fname)
                rel_p = os.path.relpath(src_p, src_ui)
                dst_p = os.path.join(ui_out, rel_p)
                os.makedirs(os.path.dirname(dst_p), exist_ok=True)
                shutil.copy2(src_p, dst_p)
                ui_ov_cnt += 1
        print(f"Copied {ui_ov_cnt} UI override file(s) from {src_ui}")

    # 4. Dynamic map patching: pack every *.wts found in src_dir (RoC .w3m & TFT .w3x)
    patched_cnt = 0
    for fname in sorted(os.listdir(src_dir)):
        if not fname.lower().endswith(".wts"):
            continue
        map_stem = os.path.splitext(fname)[0]
        wts_src = os.path.join(src_dir, fname)
        candidates = [
            (f"Maps\\Campaign\\{map_stem}.w3m", os.path.join("Maps", "Campaign", f"{map_stem}.w3m")),
            (f"Maps\\FrozenThrone\\Campaign\\{map_stem}.w3x", os.path.join("Maps", "FrozenThrone", "Campaign", f"{map_stem}.w3x")),
        ]
        orig_map = None
        out_rel = None
        for mpq_rel, fs_rel in candidates:
            orig_map = read_from_mpqs(mpq_rel)
            if orig_map is not None:
                out_rel = fs_rel
                break
        if orig_map is None:
            print(f"[WARN] Original map not found in MPQs for {fname}; skipping")
            continue
        shaped_wts = shape_wts(open(wts_src, "r", encoding="utf-8-sig").read()).encode("utf-8")
        patched_map = patch_mpq_file_in_archive(orig_map, "war3map.wts", shaped_wts)
        verify = MpqReader(patched_map).read("war3map.wts")
        assert verify == shaped_wts, f"Patched {map_stem} verification mismatch!"
        dst_path = os.path.join(out_dir, out_rel)
        os.makedirs(os.path.dirname(dst_path), exist_ok=True)
        with open(dst_path, "wb") as f:
            f.write(patched_map)
        patched_cnt += 1
        print(f"Patched {out_rel} OK ({len(patched_map)} bytes, wts={len(shaped_wts)} bytes)")

    for _, r in mpqs:
        r.close()
    print(f"Thai pack built cleanly at {out_dir} ({patched_cnt} map(s))")


def main():
    ap = argparse.ArgumentParser(description="Build reFrozen Thai override pack from war3.mpq")
    ap.add_argument("--war3-mpq", required=True, help="Path to read-only war3.mpq")
    ap.add_argument("--src", default="ports/lang/th/source", help="Thai plain-text source directory")
    ap.add_argument("--font", default="ports/lang/th/Fonts/FRIZQT__.ttf", help="Path to Latin+Thai PUA FRIZQT__.ttf")
    ap.add_argument("--out", required=True, help="Output directory for generated override files")
    args = ap.parse_args()
    build_pack(args.war3_mpq, args.src, args.font, args.out)


if __name__ == "__main__":
    main()
