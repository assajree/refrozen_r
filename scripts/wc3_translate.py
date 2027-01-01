#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Warcraft III (reFrozen) Thai Localization Tool powered by Google Gemini API.
Adapted from gtasa-thai's multi-key/model rotation pipeline for WC3 1.26a
Reign of Chaos + The Frozen Throne campaigns.

Style: Medieval Fantasy Thai (สำนวนแฟนตาซียุคกลาง) with English proper nouns preserved.
Output: Exports directly to ports/lang/th/source/ for scripts/thai_pack.py.

Usage examples:
  python3 scripts/wc3_translate.py extract --wc3-dir "/mnt/d/Game/Warcraft III"
  python3 scripts/wc3_translate.py status
  python3 scripts/wc3_translate.py translate --campaign prologue --test
  python3 scripts/wc3_translate.py translate --campaign human --step
  python3 scripts/wc3_translate.py translate --campaign human --auto
  python3 scripts/wc3_translate.py check-tags
  python3 scripts/wc3_translate.py export-csv --out game/thai_work/review.csv
  python3 scripts/wc3_translate.py import-csv --csv game/thai_work/review.csv
  python3 scripts/wc3_translate.py export-source --campaign prologue
"""
import argparse
import csv
import datetime
import json
import os
import re
import signal
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPTS_DIR))

from thai_pack import MpqReader  # noqa: E402

WORK_DIR = BASE_DIR / "game" / "thai_work"
DEFAULT_EN_JSON = WORK_DIR / "en_campaigns.json"
DEFAULT_CACHE_JSON = WORK_DIR / "translation_cache.json"
DEFAULT_CONFIG_JSON = SCRIPTS_DIR / "wc3_translate_config.json"
DEFAULT_SOURCE_OUT = BASE_DIR / "ports" / "lang" / "th" / "source"

STOP_REQUESTED = False


def handle_sigint(signum, frame):
    global STOP_REQUESTED
    if not STOP_REQUESTED:
        STOP_REQUESTED = True
        print("\n\n[PAUSE REQUESTED] Finishing current batch and saving cache... (Ctrl+C again to force quit)")
    else:
        print("\n[FORCE QUIT] Exiting immediately.")
        sys.exit(1)


# ---- Medieval Fantasy System Instruction (Warcraft III) ---------------------

SYSTEM_INSTRUCTION = """You are an expert Thai game localizer translating Warcraft III: Reign of Chaos and The Frozen Throne from English into Thai.
Target audience: Thai players on handheld console (640x480 screen) who love classic Warcraft lore.

TONE & STYLE — MEDIEVAL FANTASY (สำนวนแฟนตาซียุคกลาง):
1. Dialogue & Story Narration:
   - Use rich, dignified, atmospheric medieval fantasy Thai (สำนวนแฟนตาซียุคกลางที่สละสลวย องอาจ และสมบทบาท).
   - Match pronouns & cadence to each race/character naturally:
     * Noble Knights / Paladins / Royalty (Arthas, Uther, Jaina, Antonidas, Kael'thas): ข้า / ท่าน / เจ้า / ฝ่าบาท / องค์ชาย / พวกเรา (สง่างาม สุภาพเด็ดขาด)
     * Orcs / Horde Warriors (Thrall, Grom, Cairne, Rexxar, Grunts): ข้า / เจ้า / พวกเจ้า / พี่น้องของข้า / ท่านจอมทัพ (ห้าวหาญ หนักแน่น ทรงเกียรติ)
     * Night Elves / Ancients (Tyrande, Malfurion, Maiev, Illidan): ข้า / เจ้า / พวกเจ้า / ผู้เฒ่า / นาง (ขรึมขลัง โบราณ ลึกลับ)
     * Undead / Scourge / Demons (Kel'Thuzad, Mal'Ganis, Archimonde, Dreadlords, Lich King): ข้า / เจ้า / พวกมนุษย์โง่เขลา / ท่านจอมมาร (เยือกเย็น โอหัง อำมหิต)
   - Use classic fantasy diction naturally where fitting (เช่น หาใช่...ไม่, จง..., บัดนี้, ผืนแผ่นดิน, สมรภูมิ, ชะตากรรม, เงาเพลิง, คำสาป, กองทัพ, ป้อมปราการ) — avoid stiff machine-translated phrasing or modern Thai slang.
2. Tutorials / Narrator / Quests / Hints:
   - Clear, concise, natural Thai for 640x480 readability (กระชับ อ่านง่าย ตัดคำฟุ่มเฟือยเช่น "ของคุณ", "ทำการ...", "ได้ทำการ...").

PROPER NOUNS & EPITHETS / TITLES POLICY (คงชื่อเฉพาะภาษาอังกฤษ + แปลฉายา/ยศ/สายอาชีพเป็นไทยยุคกลาง):
1. KEEP IN ENGLISH:
   - Personal names: Thrall, Medivh, Durotan, Grom, Hellscream, Cairne, Arthas, Uther, Jaina, Antonidas, Terenas, Kel'Thuzad, Mal'Ganis, Muradin, Sylvanas, Illidan, Tyrande, Malfurion, Maiev, Kael'thas, Vashj, Garithos, Proudmoore, Rexxar, Rokhan, Chen, Archimonde, Kil'jaeden, Mannoroth, Ner'zhul, Anub'arak, etc.
   - Places & Factions: Horde, Alliance, Scourge, Burning Legion, Sentinel, Naga, Dalaran, Lordaeron, Kalimdor, Northrend, Stratholme, Strahnbrad, Silvermoon, Quel'Thalas, Arathi Highlands, Hyjal, Outland, Icecrown, Azeroth, etc.
   - Iconic Weapons/Items/Skills & Race-Specific Unit Names: Frostmourne, Chain Lightning, Potion of Mana, Grunt, Peon, Ghoul, Gnoll, Murloc, Ogre, Golem, Forest Troll, Lok-Tar.

2. TRANSLATE ALL EPITHETS, NOBLE TITLES & HERO CLASSES INTO MEDIEVAL FANTASY THAI (MUST BE CONSISTENT):
   - Character Epithets (ฉายาตัวละคร):
     * The Prophet -> ผู้พยากรณ์
     * Lich King / The Lich King -> ราชันย์ลิช
     * The Betrayer -> ผู้ทรยศ
     * Dark Lady / The Dark Lady -> สตรีแห่งความมืด
     * Banshee Queen -> ราชินีแห่งภูตพราย
     * The Lightbringer -> ผู้พิทักษ์แสง (e.g. Uther ผู้พิทักษ์แสง)
     * The Defiler -> ผู้ทำลายล้าง
     * The Deceiver -> จอมลวงโลก
     * Warchief -> จอมทัพ / ท่านจอมทัพ ("young warchief" -> "จอมทัพหนุ่ม")
     * "son of Durotan" -> "บุตรแห่ง Durotan"
   - Noble & Military Titles (ยศขุนนางและผู้นำหน้าชื่อตัวละคร):
     * King -> กษัตริย์ (e.g. กษัตริย์ Terenas)
     * Prince -> เจ้าชาย (e.g. เจ้าชาย Arthas, เจ้าชาย Kael'thas)
     * Lord -> ท่านลอร์ด (e.g. ท่านลอร์ด Uther, ท่านลอร์ด Garithos)
     * Lady -> ท่านหญิง (e.g. ท่านหญิง Jaina, ท่านหญิง Sylvanas, ท่านหญิง Vashj)
     * Chieftain -> หัวหน้าเผ่า (e.g. หัวหน้าเผ่า Cairne)
     * Admiral -> จอมพลเรือ (e.g. จอมพลเรือ Proudmoore)
     * General / Ranger-General -> แม่ทัพ / แม่ทัพพรานป่า
     * Commander -> ผู้บัญชาการ
     * Captain -> นายกอง
   - Hero Classes & Magic Orders (ตำแหน่งสายอาชีพ/สายเวท — แปลไทยทั้งหมดเพื่อความกลมกลืน):
     * Paladin -> อัศวินศักดิ์สิทธิ์
     * Archmage -> มหาจอมเวท
     * Death Knight -> อัศวินแห่งความตาย
     * Demon Hunter -> นักล่าปีศาจ
     * Dreadlord -> จ้าวแห่งความสยดสยอง
     * Necromancer -> จอมขมังเวทแห่งความตาย
     * High Priestess / Priestess of the Moon -> มหานักบวชหญิง / นักบวชหญิงแห่งจันทรา
     * Keeper of the Grove -> ผู้พิทักษ์พงไพร
     * Warden -> ผู้คุมกฎ / พัศดีผู้คุมวิญญาณ
     * Druid -> นักบวชพงไพร
     * Shaman -> ผู้สื่อวิญญาณ / หมอผี
     * Blood Mage -> จอมเวทโลหิต
     * Mountain King -> ราชันย์ขุนเขา
     * Farseer -> ผู้หยั่งรู้
     * Shadow Hunter -> นักล่าเงา
     * Beastmaster -> จ้าวแห่งอสูร

3. SPEAKER NAMES (ชื่อผู้พูดบนหัวกล่อง Cutscene):
   - Translate epithets, titles, and roles consistently with dialogue: e.g. "The Prophet" -> "ผู้พยากรณ์", "Prince Arthas" -> "เจ้าชาย Arthas", "Archmage Antonidas" -> "มหาจอมเวท Antonidas", "Captain" -> "นายกอง", "Narrator" -> "ผู้บรรยาย".
   - Keep pure personal names (Thrall, Arthas, Jaina) and race-specific unit names (Grunt, Ghoul) in English.

CONCISENESS FOR 640x480 SCREEN:
- Keep translations roughly equal to or slightly shorter than the English original so text fits cleanly inside Warcraft III's cutscene box and quest log on 640x480.
- Insert natural Thai phrase spaces around English words and between clauses so Warcraft III wraps lines cleanly without splitting words.

CRITICAL TAG & FORMAT RULES:
1. NEVER translate, delete, or alter ANY Warcraft III format tags:
   - Color start tags: |cXXXXXXXX (8 hex digits, e.g., |cffffcc00, |cff64ff64, |cff32cd32)
   - Color reset tags: |r
   - Line breaks: |n or real newlines (\\n)
   - FMV caption breaks: <p>
   Every tag in the source string MUST appear in the exact same count and relative position in the Thai translation!
2. Do NOT translate map filenames or credits (e.g., "Prologue01", "Blizzard Entertainment").
3. Output MUST be strictly valid JSON mapping each string key ID to its Thai translation. Do not wrap in markdown code fences or add commentary.
"""

# ---- WC3 Tag Validation & Skip Rules ----------------------------------------

WC3_TAG_RE = re.compile(r"\|c[0-9a-fA-F]{8}|\|r|\|n|<p>", re.IGNORECASE)

SKIP_PATTERNS = [
    re.compile(r"^[0-9\s.,!?:;'\-\"\/\\()]+$"),
    re.compile(r"^(Prologue|Human|Undead|Orc|NightElf)\d+[A-Za-z0-9_]*$", re.IGNORECASE),
    re.compile(r"^Blizzard Entertainment$", re.IGNORECASE),
    re.compile(r"^TRIGSTR_\d+$"),
]


def extract_tags(text: str) -> Counter:
    return Counter(m.group(0).lower() for m in WC3_TAG_RE.finditer(text))


def check_tags_match(en_text: str, th_text: str) -> tuple[bool, str]:
    en_tags = extract_tags(en_text)
    th_tags = extract_tags(th_text)
    if en_tags == th_tags:
        return True, ""
    return False, f"expected={dict(en_tags)} got={dict(th_tags)}"


def is_untranslatable(text: str) -> bool:
    s = text.strip()
    if not s:
        return True
    for pat in SKIP_PATTERNS:
        if pat.match(s):
            return True
    return False


# ---- WTS & Campaign Extraction (Read-Only from MPQs) ------------------------

WTS_ENTRY_RE = re.compile(r"STRING\s+(\d+)(?:\s*\r?\n//[^\r\n]*)*\s*\r?\n\{\r?\n(.*?)\r?\n\}", re.DOTALL)


def parse_wts(text: str) -> list[tuple[str, str]]:
    if text.startswith("\ufeff"):
        text = text[1:]
    return [(m.group(1), m.group(2)) for m in WTS_ENTRY_RE.finditer(text)]


def parse_roc_campaigns(w3: MpqReader) -> list[dict]:
    txt = w3.read("UI\\CampaignStrings.txt").decode("utf-8", errors="replace")
    campaigns = []
    cur_sec = None
    sec_data = {}
    for raw in txt.splitlines():
        line = raw.strip()
        if not line or line.startswith("//"):
            continue
        if line.startswith("[") and line.endswith("]"):
            if cur_sec and cur_sec != "Label":
                campaigns.append((cur_sec, sec_data))
            cur_sec = line[1:-1].strip()
            sec_data = {}
        elif "=" in line and cur_sec:
            k, v = line.split("=", 1)
            sec_data[k.strip()] = v.strip().strip('"')
    if cur_sec and cur_sec != "Label":
        campaigns.append((cur_sec, sec_data))

    out = []
    for sec, d in campaigns:
        camp_id = "prologue" if sec.lower() == "tutorial" else sec.lower()
        entries = int(d.get("Entries", "0") or "0")
        maps = []
        for i in range(entries):
            fname = d.get(f"File{i}", "")
            if fname:
                maps.append({
                    "map_id": fname,
                    "mpq_path": f"Maps\\Campaign\\{fname}.w3m",
                    "mpq_source": "war3.mpq",
                    "title": d.get(f"Title{i}", ""),
                    "mission": d.get(f"Mission{i}", ""),
                })
        out.append({
            "campaign_id": camp_id,
            "section": sec,
            "expansion": "roc",
            "header": d.get("Header", ""),
            "name": d.get("Name", ""),
            "maps": maps,
        })
    return out


def parse_tft_campaigns(w3x: MpqReader) -> list[dict]:
    txt = w3x.read("UI\\CampaignStrings_exp.txt").decode("utf-8", errors="replace")
    campaigns = []
    cur_sec = None
    sec_data = {}
    for raw in txt.splitlines():
        line = raw.strip()
        if not line or line.startswith("//"):
            continue
        if line.startswith("[") and line.endswith("]"):
            if cur_sec and cur_sec != "Index":
                campaigns.append((cur_sec, sec_data))
            cur_sec = line[1:-1].strip()
            sec_data = {}
        elif "=" in line and cur_sec:
            k, v = line.split("=", 1)
            sec_data[k.strip()] = v.strip()
    if cur_sec and cur_sec != "Index":
        campaigns.append((cur_sec, sec_data))

    out = []
    for sec, d in campaigns:
        camp_id = f"tft_{sec.lower()}"
        maps = []
        for k, v in d.items():
            if re.match(r"^Mission\d+$", k):
                parts = [p.strip().strip('"') for p in next(csv.reader([v]))]
                if len(parts) >= 3:
                    mpath = parts[2]
                    map_id = Path(mpath.replace("\\", "/")).stem
                    maps.append({
                        "map_id": map_id,
                        "mpq_path": mpath,
                        "mpq_source": "War3xlocal.mpq",
                        "title": parts[0],
                        "mission": parts[1],
                    })
        out.append({
            "campaign_id": camp_id,
            "section": sec,
            "expansion": "tft",
            "header": d.get("Header", "").strip('"'),
            "name": d.get("Name", "").strip('"'),
            "maps": maps,
        })
    return out


def cmd_extract(args):
    wc3_dir = Path(args.wc3_dir)
    mpqs = {}
    for name in ("war3.mpq", "War3x.mpq", "War3xlocal.mpq", "War3Patch.mpq"):
        p = wc3_dir / name
        if p.is_file():
            mpqs[name] = MpqReader(str(p))

    if "war3.mpq" not in mpqs:
        print(f"[ERROR] war3.mpq not found in {wc3_dir}")
        sys.exit(1)

    campaigns = parse_roc_campaigns(mpqs["war3.mpq"])
    if "War3xlocal.mpq" in mpqs:
        campaigns.extend(parse_tft_campaigns(mpqs["War3xlocal.mpq"]))

    entries = {}
    stats = {"campaigns": 0, "maps": 0, "strings": 0, "captions": 0}

    for camp in campaigns:
        cid = camp["campaign_id"]
        if args.campaign != "all" and cid != args.campaign:
            continue
        stats["campaigns"] += 1
        for m in camp["maps"]:
            if args.map and m["map_id"].lower() != args.map.lower():
                continue
            # Search order: War3Patch.mpq -> War3xlocal.mpq -> War3x.mpq -> war3.mpq
            mbytes = None
            for src_name in ("War3Patch.mpq", "War3xlocal.mpq", "War3x.mpq", "war3.mpq"):
                if src_name in mpqs and mpqs[src_name].find_index(m["mpq_path"]) is not None:
                    mbytes = mpqs[src_name].read(m["mpq_path"])
                    break
            if mbytes is None:
                print(f"  [WARN] Map not found in MPQs: {m['mpq_path']}")
                continue
            try:
                map_mpq = MpqReader(mbytes)
                wts_raw = map_mpq.read("war3map.wts").decode("utf-8", errors="replace")
            except Exception as e:
                print(f"  [WARN] Could not read war3map.wts in {m['map_id']}: {e}")
                continue
            stats["maps"] += 1
            parsed = parse_wts(wts_raw)
            for sid, body in parsed:
                key = f"{cid}:{m['map_id']}:STRING_{sid}"
                entries[key] = {
                    "campaign": cid,
                    "expansion": camp["expansion"],
                    "map_id": m["map_id"],
                    "mpq_path": m["mpq_path"],
                    "string_id": sid,
                    "kind": "wts",
                    "en": body,
                }
                stats["strings"] += 1

    # Also extract known FMV caption files (UI\Captions\*.txt)
    caption_files = [
        ("prologue", "TutorialIn.txt"),
        ("prologue", "TutorialOp.txt"),
        ("human", "HumanOp.txt"),
        ("human", "HumanEd.txt"),
        ("undead", "UndeadEd.txt"),
        ("orc", "OrcEd.txt"),
        ("nightelf", "NightElfEd.txt"),
        ("tft_nightelf", "IntroX.txt"),
        ("tft_undead", "OutroX.txt"),
    ]
    for cid, cap_name in caption_files:
        if args.campaign != "all" and cid != args.campaign:
            continue
        mpq_path = f"UI\\Captions\\{cap_name}"
        raw = None
        for src_name in ("War3Patch.mpq", "War3xlocal.mpq", "War3x.mpq", "war3.mpq"):
            if src_name in mpqs and mpqs[src_name].find_index(mpq_path) is not None:
                raw = mpqs[src_name].read(mpq_path).decode("utf-8", errors="replace")
                break
        if not raw:
            continue
        for idx, line in enumerate(raw.splitlines()):
            parts = line.split("\t")
            if len(parts) >= 3:
                key = f"{cid}:CAPTION:{cap_name}:{idx}"
                entries[key] = {
                    "campaign": cid,
                    "expansion": "tft" if cid.startswith("tft_") else "roc",
                    "map_id": cap_name,
                    "mpq_path": mpq_path,
                    "string_id": str(idx),
                    "time_start": parts[0],
                    "time_end": parts[1],
                    "kind": "caption",
                    "en": parts[2].strip(),
                }
                stats["captions"] += 1

    for m in mpqs.values():
        m.close()

    WORK_DIR.mkdir(parents=True, exist_ok=True)
    out_path = Path(args.out)
    out_path.write_text(
        json.dumps({"campaigns": campaigns, "entries": entries}, indent=2, ensure_ascii=False),
        encoding="utf-8",
    )
    print(f"[OK] Extracted {stats['campaigns']} campaigns, {stats['maps']} maps, "
          f"{stats['strings']} WTS strings, {stats['captions']} caption lines -> {out_path}")


# ---- Config & KeyRotator (gtasa-thai compatible schema) ---------------------

def load_config(config_file: Path = DEFAULT_CONFIG_JSON) -> dict:
    if not config_file.exists():
        print(f"[ERROR] {config_file} not found!")
        print(f"Copy {SCRIPTS_DIR / 'wc3_translate_config.example.json'} to {config_file} and add your Gemini API key(s).")
        sys.exit(1)
    config = json.loads(config_file.read_text(encoding="utf-8"))
    today_str = datetime.date.today().isoformat()
    needs_save = False
    keys = []
    for idx, item in enumerate(config.get("keys", []), 1):
        if isinstance(item, dict) and item.get("key", "").strip():
            dl = item.get("day_limit")
            if dl and dl < today_str:
                dl = None
                needs_save = True
            keys.append({
                "name": item.get("name") or f"Key {idx}",
                "key": item["key"].strip(),
                "day_limit": dl,
            })
    if not keys:
        print(f"[ERROR] No valid API keys in {config_file}")
        sys.exit(1)
    if needs_save:
        config["keys"] = keys
        config_file.write_text(json.dumps(config, indent=2, ensure_ascii=False), encoding="utf-8")

    model = config.get("model", "gemini-3.8-flash")
    models = config.get("models") or [model]
    return {
        "model": model,
        "model_rotate": bool(config.get("model_rotate", True)),
        "models": models,
        "batch_size": int(config.get("batch_size", 30)),
        "delay_seconds": float(config.get("delay_seconds", 1.5)),
        "keys": keys,
    }


def _persist_day_limit(config_file: Path, index: int, val):
    try:
        cfg = json.loads(config_file.read_text(encoding="utf-8"))
        if 0 <= index < len(cfg.get("keys", [])):
            cfg["keys"][index]["day_limit"] = val
            config_file.write_text(json.dumps(cfg, indent=2, ensure_ascii=False), encoding="utf-8")
    except Exception as e:
        print(f"[WARN] Could not save day_limit: {e}")


class KeyRotator:
    """Multi-key Gemini API rotator with 429 cooldown and daily quota tracking (pure stdlib)."""

    def __init__(self, key_entries: list[dict], config_file: Path):
        self.config_file = config_file
        self.key_entries = key_entries
        self.keys = [e["key"] for e in key_entries]
        self.current_index = 0
        self.cooldowns: dict[int, float] = {}
        self.fail_counts: dict[int, int] = {}
        self.day_limited: set[int] = set()
        today_str = datetime.date.today().isoformat()
        for idx, e in enumerate(key_entries):
            if e.get("day_limit") == today_str:
                self.day_limited.add(idx)

    def name(self, idx: int) -> str:
        return self.key_entries[idx].get("name") or f"Key {idx + 1}"

    def mask(self, idx: int) -> str:
        k = self.keys[idx]
        return (k[:6] + "..." + k[-4:]) if len(k) > 12 else (k[:4] + "...")

    def all_day_limited(self) -> bool:
        return len(self.day_limited) >= len(self.keys)

    def mark_success(self, idx: int):
        self.fail_counts[idx] = 0

    def mark_day_limit(self, idx: int):
        today_str = datetime.date.today().isoformat()
        self.day_limited.add(idx)
        self.key_entries[idx]["day_limit"] = today_str
        _persist_day_limit(self.config_file, idx, today_str)
        print(f"  [DAY LIMIT] {self.name(idx)} ({self.mask(idx)}) disabled until tomorrow ({today_str})")

    def mark_failed(self, idx: int, is_rate_limit: bool = False, cooldown_s: int = 60):
        if is_rate_limit:
            self.fail_counts[idx] = self.fail_counts.get(idx, 0) + 1
            if self.fail_counts[idx] >= 2:
                self.mark_day_limit(idx)
                self.current_index = (idx + 1) % len(self.keys)
                return
        self.cooldowns[idx] = time.time() + cooldown_s
        self.current_index = (idx + 1) % len(self.keys)
        print(f"  [COOLDOWN] {self.name(idx)} paused {cooldown_s}s -> {self.name(self.current_index)}")

    def reset_for_model(self, model_name: str):
        self.day_limited.clear()
        self.fail_counts.clear()
        self.cooldowns.clear()
        self.current_index = 0
        for idx, e in enumerate(self.key_entries):
            e["day_limit"] = None
            _persist_day_limit(self.config_file, idx, None)
        print(f"  [MODEL ROTATE] Reset key limits for fallback model: {model_name}")

    def get_key(self):
        if self.all_day_limited():
            return None, -1
        n = len(self.keys)
        now = time.time()
        for _ in range(n):
            idx = self.current_index % n
            if idx in self.day_limited:
                self.current_index = (self.current_index + 1) % n
                continue
            if now >= self.cooldowns.get(idx, 0):
                return self.keys[idx], idx
            self.current_index = (self.current_index + 1) % n
        avail = [i for i in range(n) if i not in self.day_limited]
        if not avail:
            return None, -1
        earliest = min(avail, key=lambda i: self.cooldowns.get(i, 0))
        wait_s = self.cooldowns.get(earliest, 0) - now
        if wait_s > 0:
            print(f"  [WAIT] All keys cooling down; waiting {wait_s:.0f}s for {self.name(earliest)}...")
            time.sleep(wait_s)
        self.current_index = earliest
        return self.keys[earliest], earliest


def _gemini_generate_json(api_key: str, model_name: str, prompt: str) -> str:
    url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{urllib.parse.quote(model_name, safe='')}:generateContent"
        f"?key={urllib.parse.quote(api_key, safe='')}"
    )
    payload = {
        "systemInstruction": {"parts": [{"text": SYSTEM_INSTRUCTION}]},
        "contents": [{"role": "user", "parts": [{"text": prompt}]}],
        "generationConfig": {
            "responseMimeType": "application/json",
            "temperature": 0.35,
        },
        "safetySettings": [
            {"category": "HARM_CATEGORY_HARASSMENT", "threshold": "BLOCK_NONE"},
            {"category": "HARM_CATEGORY_HATE_SPEECH", "threshold": "BLOCK_NONE"},
            {"category": "HARM_CATEGORY_SEXUALLY_EXPLICIT", "threshold": "BLOCK_NONE"},
            {"category": "HARM_CATEGORY_DANGEROUS_CONTENT", "threshold": "BLOCK_NONE"},
        ],
    }
    req = urllib.request.Request(
        url,
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=45) as resp:
        body = json.loads(resp.read().decode("utf-8"))
    cands = body.get("candidates") or []
    if not cands:
        raise RuntimeError(f"Empty candidates: {str(body)[:200]}")
    parts = cands[0].get("content", {}).get("parts") or []
    return "".join(p.get("text", "") for p in parts).strip()


def translate_batch(rotator: KeyRotator, model_name: str, batch: dict[str, str], context_note: str) -> tuple[dict[str, str], bool]:
    """Returns (translated_dict, model_overloaded_503)."""
    if rotator.all_day_limited():
        return {}, False

    prompt = (
        f"Context: {context_note}\n"
        "Translate the following Warcraft III entries into medieval fantasy Thai. "
        "Keep proper nouns in English and preserve all tags (|cXXXXXXXX, |r, |n, <p>) strictly:\n"
        + json.dumps(batch, ensure_ascii=False, indent=2)
    )

    consec_503 = 0
    for _ in range(len(rotator.keys) + 2):
        api_key, kidx = rotator.get_key()
        if api_key is None:
            return {}, False
        try:
            raw = _gemini_generate_json(api_key, model_name, prompt)
            if raw.startswith("```"):
                raw = re.sub(r"^```(?:json)?\s*|\s*```$", "", raw, flags=re.DOTALL)
            parsed = json.loads(raw)
            if isinstance(parsed, dict):
                rotator.mark_success(kidx)
                return {str(k): str(v) for k, v in parsed.items() if k in batch}, False
        except urllib.error.HTTPError as e:
            err_body = ""
            try:
                err_body = e.read().decode("utf-8", errors="replace")[:200]
            except Exception:
                pass
            print(f"  [HTTP {e.code}] {rotator.name(kidx)} ({model_name}): {err_body}")
            if e.code in (402, 403):
                rotator.mark_day_limit(kidx)
                rotator.current_index = (kidx + 1) % len(rotator.keys)
                continue
            if e.code == 503:
                consec_503 += 1
                rotator.mark_failed(kidx, is_rate_limit=False, cooldown_s=10)
                if consec_503 >= 2:
                    return {}, True
                continue
            is_429 = (e.code == 429) or ("RESOURCE_EXHAUSTED" in err_body) or ("quota" in err_body.lower())
            is_daily_429 = is_429 and any(
                tok in err_body.lower() for tok in ("perday", "per day", "daily")
            )
            if is_daily_429:
                rotator.mark_day_limit(kidx)
                rotator.current_index = (kidx + 1) % len(rotator.keys)
                continue
            rotator.mark_failed(kidx, is_rate_limit=is_429, cooldown_s=60 if is_429 else 15)
        except Exception as e:
            msg = str(e)
            is_429 = "429" in msg or "RESOURCE_EXHAUSTED" in msg or "quota" in msg.lower()
            is_timeout = "timed out" in msg.lower() or "timeout" in msg.lower()
            print(f"  [ERR] {rotator.name(kidx)} ({model_name}): {msg[:180]}")
            rotator.mark_failed(kidx, is_rate_limit=is_429, cooldown_s=60 if is_429 else 10)
            if is_timeout:
                consec_503 += 1
                if consec_503 >= 2:
                    return {}, True
    return {}, consec_503 >= 2


# ---- Cache Helpers & Commands -----------------------------------------------

def load_json(path: Path, default):
    if path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    return default


def save_json(path: Path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")
    tmp.replace(path)


def filter_entries(entries: dict, campaign: str, map_filter: str | None) -> list[tuple[str, dict]]:
    out = []
    for k, v in entries.items():
        if campaign != "all" and v["campaign"] != campaign:
            continue
        if map_filter and v["map_id"].lower() != map_filter.lower():
            continue
        out.append((k, v))
    return out


def cmd_status(args):
    data = load_json(Path(args.input), {})
    entries = data.get("entries", {})
    cache = load_json(Path(args.cache), {})
    if not entries:
        print(f"[INFO] No extracted data at {args.input}. Run 'extract' first.")
        return
    by_camp = {}
    for k, v in entries.items():
        c = by_camp.setdefault(v["campaign"], {"total": 0, "done": 0, "skip": 0, "warn": 0})
        c["total"] += 1
        if is_untranslatable(v["en"]):
            c["skip"] += 1
        elif k in cache:
            c["done"] += 1
            if cache[k].get("tag_warning"):
                c["warn"] += 1
    print(f"{'Campaign':<16} {'Total':>6} {'Done':>6} {'Skip':>6} {'Left':>6} {'TagWarn':>8} {'Progress':>9}")
    print("-" * 64)
    tot_t = tot_d = tot_s = tot_w = 0
    for cid, c in sorted(by_camp.items()):
        left = c["total"] - c["done"] - c["skip"]
        pct = 100.0 * (c["done"] + c["skip"]) / max(1, c["total"])
        print(f"{cid:<16} {c['total']:>6} {c['done']:>6} {c['skip']:>6} {left:>6} {c['warn']:>8} {pct:>8.1f}%")
        tot_t += c["total"]; tot_d += c["done"]; tot_s += c["skip"]; tot_w += c["warn"]
    tot_l = tot_t - tot_d - tot_s
    tot_p = 100.0 * (tot_d + tot_s) / max(1, tot_t)
    print("-" * 64)
    print(f"{'TOTAL':<16} {tot_t:>6} {tot_d:>6} {tot_s:>6} {tot_l:>6} {tot_w:>8} {tot_p:>8.1f}%")


def cmd_translate(args):
    signal.signal(signal.SIGINT, handle_sigint)
    data = load_json(Path(args.input), {})
    entries = data.get("entries", {})
    if not entries:
        print(f"[ERROR] {args.input} not found or empty. Run 'extract' first.")
        sys.exit(1)

    cache_path = Path(args.cache)
    cache = load_json(cache_path, {})
    config_path = Path(args.config)
    cfg = load_config(config_path)
    rotator = KeyRotator(cfg["keys"], config_path)

    models = list(cfg["models"])
    if cfg["model"] not in models:
        models.insert(0, cfg["model"])
    model_idx = models.index(cfg["model"])
    batch_size = args.batch_size or cfg["batch_size"]

    targets = [
        (k, v)
        for k, v in filter_entries(entries, args.campaign, args.map)
        if k not in cache and not is_untranslatable(v["en"])
    ]
    print(f"[INFO] Pending entries: {len(targets)} | Model: {models[model_idx]} | Batch size: {batch_size}")
    if not targets:
        print("[OK] Nothing left to translate for this filter!")
        return

    # Group by map_id so every batch keeps clean per-chapter story context
    grouped: dict[str, list[tuple[str, dict]]] = {}
    for k, v in targets:
        grouped.setdefault(v["map_id"], []).append((k, v))

    done_batches = 0
    for map_id, items in grouped.items():
        for start in range(0, len(items), batch_size):
            if STOP_REQUESTED:
                print("[STOP] Paused cleanly by user.")
                return
            chunk = items[start : start + batch_size]
            batch_dict = {k: v["en"] for k, v in chunk}
            camp_name = chunk[0][1]["campaign"]
            ctx_note = f"Campaign={camp_name}, Map/File={map_id} (ordered dialogue/quests)"

            res = {}
            while not res:
                model_name = models[model_idx]
                print(f"\n[BATCH {done_batches + 1}] {camp_name}/{map_id} ({len(chunk)} entries) using {model_name}...")
                res, overloaded_503 = translate_batch(rotator, model_name, batch_dict, ctx_note)
                if res:
                    break
                if cfg["model_rotate"] and model_idx + 1 < len(models):
                    if overloaded_503:
                        model_idx += 1
                        print(f"  [503 FALLBACK] Switching overloaded model -> {models[model_idx]}")
                        continue
                    if rotator.all_day_limited():
                        model_idx += 1
                        rotator.reset_for_model(models[model_idx])
                        continue
                break

            if not res:
                if rotator.all_day_limited():
                    print("[STOP] All models and API keys exhausted daily quota.")
                    sys.exit(3)
                print("[WARN] All models temporarily overloaded (503/timeout); stopping batch for retry.")
                sys.exit(2)

            saved = 0
            for k, v in chunk:
                if k in res:
                    th = res[k]
                    ok_tags, err_msg = check_tags_match(v["en"], th)
                    cache[k] = {
                        "en": v["en"],
                        "th": th,
                        "source": f"gemini:{models[model_idx]}",
                        "tag_warning": "" if ok_tags else err_msg,
                    }
                    saved += 1
            save_json(cache_path, cache)
            done_batches += 1
            print(f"  [SAVED] {saved}/{len(chunk)} entries -> {cache_path}")

            # Preview first 3 translations
            for k, v in chunk[:3]:
                if k in cache:
                    print(f"    EN: {v['en'][:75]}")
                    print(f"    TH: {cache[k]['th'][:75]}")

            if args.test:
                print("\n[TEST DONE] Stopping after 1 batch.")
                return
            if args.step:
                ans = input("\nPress Enter for next batch, or 'q' + Enter to stop: ").strip().lower()
                if ans == "q":
                    return
            else:
                time.sleep(cfg["delay_seconds"])


def cmd_check_tags(args):
    cache = load_json(Path(args.cache), {})
    bad = 0
    for k, v in cache.items():
        ok, msg = check_tags_match(v.get("en", ""), v.get("th", ""))
        if not ok:
            bad += 1
            print(f"[MISMATCH] {k}: {msg}\n  EN: {v.get('en')}\n  TH: {v.get('th')}")
    print(f"\nChecked {len(cache)} cached entries: {bad} tag mismatch(es).")


def cmd_export_csv(args):
    data = load_json(Path(args.input), {})
    cache = load_json(Path(args.cache), {})
    rows = filter_entries(data.get("entries", {}), args.campaign, args.map)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    with open(out, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["key", "campaign", "map_id", "string_id", "en", "th", "tag_warning"])
        for k, v in rows:
            c = cache.get(k, {})
            w.writerow([k, v["campaign"], v["map_id"], v["string_id"], v["en"], c.get("th", ""), c.get("tag_warning", "")])
    print(f"[OK] Exported {len(rows)} rows -> {out}")


def cmd_import_csv(args):
    cache_path = Path(args.cache)
    cache = load_json(cache_path, {})
    updated = 0
    with open(args.csv, "r", encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            k = row["key"].strip()
            th = row.get("th", "")
            en = row.get("en", "")
            if k and th.strip():
                ok, msg = check_tags_match(en, th)
                cache[k] = {
                    "en": en,
                    "th": th,
                    "source": "human_csv",
                    "tag_warning": "" if ok else msg,
                }
                updated += 1
    save_json(cache_path, cache)
    print(f"[OK] Imported {updated} translations into {cache_path}")


def cmd_export_source(args):
    """Export translated maps & captions from cache to ports/lang/th/source/."""
    data = load_json(Path(args.input), {})
    cache = load_json(Path(args.cache), {})
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    rows = filter_entries(data.get("entries", {}), args.campaign, args.map)
    by_map: dict[str, list[tuple[str, dict]]] = {}
    by_cap: dict[str, list[tuple[str, dict]]] = {}
    for k, v in rows:
        if v["kind"] == "wts":
            by_map.setdefault(v["map_id"], []).append((k, v))
        elif v["kind"] == "caption":
            by_cap.setdefault(v["map_id"], []).append((k, v))

    exported_maps = 0
    for map_id, items in sorted(by_map.items()):
        translated_cnt = sum(1 for k, _ in items if k in cache)
        if translated_cnt == 0 and not args.include_untranslated:
            continue
        blocks = []
        for k, v in items:
            body = cache[k]["th"] if k in cache else v["en"]
            blocks.append(f"STRING {v['string_id']}\n{{\n{body}\n}}")
        dst = out_dir / f"{map_id}.wts"
        dst.write_text("\n\n".join(blocks) + "\n", encoding="utf-8")
        exported_maps += 1
        print(f"  [WTS] {dst} ({translated_cnt}/{len(items)} translated)")

    exported_caps = 0
    for cap_name, items in sorted(by_cap.items()):
        translated_cnt = sum(1 for k, _ in items if k in cache)
        if translated_cnt == 0 and not args.include_untranslated:
            continue
        items_sorted = sorted(items, key=lambda kv: int(kv[1]["string_id"]))
        lines = []
        for k, v in items_sorted:
            text = cache[k]["th"] if k in cache else v["en"]
            lines.append(f"{v['time_start']}\t{v['time_end']}\t{text}")
        dst = out_dir / cap_name
        dst.write_text("\n".join(lines) + "\n", encoding="utf-8")
        exported_caps += 1
        print(f"  [CAP] {dst} ({translated_cnt}/{len(items)} translated)")

    print(f"[OK] Exported {exported_maps} map .wts file(s) and {exported_caps} caption file(s) to {out_dir}")


def main():
    ap = argparse.ArgumentParser(description="Warcraft III (reFrozen) Thai Localization Tool (Gemini API)")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_ext = sub.add_parser("extract", help="Extract RoC + TFT campaign strings from read-only MPQs")
    p_ext.add_argument("--wc3-dir", default="/mnt/d/Game/Warcraft III")
    p_ext.add_argument("--campaign", default="all")
    p_ext.add_argument("--map", default=None)
    p_ext.add_argument("--out", default=str(DEFAULT_EN_JSON))

    p_st = sub.add_parser("status", help="Show per-campaign translation progress")
    p_st.add_argument("--input", default=str(DEFAULT_EN_JSON))
    p_st.add_argument("--cache", default=str(DEFAULT_CACHE_JSON))

    p_tr = sub.add_parser("translate", help="Translate entries via Gemini API with key/model rotation")
    p_tr.add_argument("--input", default=str(DEFAULT_EN_JSON))
    p_tr.add_argument("--cache", default=str(DEFAULT_CACHE_JSON))
    p_tr.add_argument("--config", default=str(DEFAULT_CONFIG_JSON))
    p_tr.add_argument("--campaign", default="all")
    p_tr.add_argument("--map", default=None)
    p_tr.add_argument("--batch-size", type=int, default=0)
    mode = p_tr.add_mutually_exclusive_group(required=True)
    mode.add_argument("--test", action="store_true", help="Translate 1 batch and stop")
    mode.add_argument("--step", action="store_true", help="Translate 1 batch at a time with confirmation")
    mode.add_argument("--auto", action="store_true", help="Continuous auto-translate with Ctrl+C pause")

    p_chk = sub.add_parser("check-tags", help="Verify WC3 color/break tags in cached translations")
    p_chk.add_argument("--cache", default=str(DEFAULT_CACHE_JSON))

    p_ec = sub.add_parser("export-csv", help="Export entries to CSV for Excel/Sheets review")
    p_ec.add_argument("--input", default=str(DEFAULT_EN_JSON))
    p_ec.add_argument("--cache", default=str(DEFAULT_CACHE_JSON))
    p_ec.add_argument("--campaign", default="all")
    p_ec.add_argument("--map", default=None)
    p_ec.add_argument("--out", default=str(WORK_DIR / "review.csv"))

    p_ic = sub.add_parser("import-csv", help="Import human-edited translations from CSV into cache")
    p_ic.add_argument("--cache", default=str(DEFAULT_CACHE_JSON))
    p_ic.add_argument("--csv", required=True)

    p_es = sub.add_parser("export-source", help="Export translated .wts and captions to ports/lang/th/source/")
    p_es.add_argument("--input", default=str(DEFAULT_EN_JSON))
    p_es.add_argument("--cache", default=str(DEFAULT_CACHE_JSON))
    p_es.add_argument("--campaign", default="all")
    p_es.add_argument("--map", default=None)
    p_es.add_argument("--out-dir", default=str(DEFAULT_SOURCE_OUT))
    p_es.add_argument("--include-untranslated", action="store_true")

    args = ap.parse_args()
    {
        "extract": cmd_extract,
        "status": cmd_status,
        "translate": cmd_translate,
        "check-tags": cmd_check_tags,
        "export-csv": cmd_export_csv,
        "import-csv": cmd_import_csv,
        "export-source": cmd_export_source,
    }[args.cmd](args)


if __name__ == "__main__":
    main()
