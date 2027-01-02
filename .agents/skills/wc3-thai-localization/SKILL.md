---
name: wc3-thai-localization
description: >-
  Workflow, font-building invariants, MPQ patching rules, and medieval-fantasy
  translation glossary for Warcraft III 1.26a (reFrozen on R36H and PC) Thai
  localization. Use whenever editing Thai fonts (build_thai_font.py), MPQ
  override packing (thai_pack.py), CampaignStrings, FMV captions, or running
  Gemini campaign translation (wc3_translate.py).
---

# Warcraft III (`reFrozen`) Thai Localization Guide

## 1. Pipeline Overview (Data-Only PUA Override)

- **Plain-text sources (Standard UTF-8, tracked in Git):** `ports/lang/th/source/`
  - `*.wts`: All 77 campaign map strings (42 RoC `.w3m` + 35 TFT `.w3x`). Note: `Prologue01.wts`, `TutorialIn.txt`, and `TutorialOp.txt` are hand-tuned outside `translation_cache.json` — do not overwrite them with `--include-untranslated`.
  - `CampaignStrings_patch.ini` & `CampaignStrings_exp_patch.ini`: Overrides applied onto 1.26a `UI\CampaignStrings.txt` (RoC) and `UI\CampaignStrings_exp.txt` (TFT).
  - `*.txt`: All 9 FMV cinematic captions (`UI\Captions\*.txt`).
- **Font builder:** `scripts/build_thai_font.py` (run inside `refrozen-fonttools:latest` Docker image) -> `ports/lang/th/Fonts/FRIZQT__.ttf`.
- **Docker font build mount:** `refrozen-fonttools:latest` lacks Noto fonts; always pass `-v /usr/share/fonts/truetype/noto:/usr/share/fonts/truetype/noto:ro`.
- **UI FDF / `MiscUI.txt` overrides:** Place story-only overrides under `ports/lang/th/source/UI/` (`CinematicPanel.fdf`, `QuestDialog.fdf`, `MiscUI.txt`, `Glue/Loading.fdf`); `thai_pack.py` mirrors them to `override/UI/`. Leave `UpperButtonBar.fdf` and `ResourceBar.fdf` untouched so top HUD stays inside bounds.
- **Override packer (pure Python 3 stdlib, runs on PC and R36H):** `scripts/thai_pack.py` -> generates git-ignored `ports/lang/th/override/` from read-only `war3.mpq` / `War3xlocal.mpq` / `War3Patch.mpq`.
- **Gemini batch translator:** `scripts/wc3_translate.py` (config at git-ignored `scripts/wc3_translate_config.json`, work cache at `game/thai_work/`).
- **R36H toggle:** `language=en|th` in `ports/refrozen.cfg`, managed in `ports/Refrozen_Config.sh`, applied via `Allow Local Files` (`01000000`/`00000000`) + `$GAME_VIEW` symlinks for `Fonts/`, `UI/`, `Maps/Campaign/`, and `Maps/FrozenThrone/Campaign/` in `ports/Refrozen.sh`.

## 2. Verified WC3 1.26a Font & Thai Shaping Invariants

1. **WC3 ignores FreeType `bitmap_left`/`xMin` (both positive and negative)** and draws every glyph bitmap flush-left at `pen_x + 0`:
   - Every combining mark MUST have `advanceWidth = 0`, `xMin >= 0`, and an invisible `1x1`-unit anchor contour at `(0, yMin)` (`add_zero_x_anchor()`) so FreeType bakes the left offset directly into the bitmap.
   - `scripts/thai_pack.py` MUST emit each Thai cluster in **prefix order**: `<shaped_combining_marks><base_consonant>`.
2. **Strip TrueType hinting on merged fonts:** Merging `NotoSans-Bold.ttf` + `NotoLoopedThai-Bold.ttf` MUST delete `GSUB`, `GPOS`, `GDEF`, `kern`, `fpgm`, `prep`, `cvt `, `hdmx`, `LTSH`, `VDMX` and clear per-glyph `g.program` (otherwise mismatched hinting collapses thin strokes like `i`, `l`, `ิ`, `ี`).
3. **Calibrated alignment (`1000 UPM`):**
   - Vertical metrics: `ascent = 1220`, `descent = -340` (prevents clipping high tones).
   - Upper vowels (`ั ิ ี ึ ื ็`): `xMin = 80`.
   - Lower vowels (`ุ ู ฺ`): right-aligned to `xMax = 525` (`low_vowel_dy = -165` under `ฎ ฏ`).
   - Tone marks & Thanthakhat (`่ ้ ๊ ๋ ์`) + Nikhahit (`ํ`): right-aligned to `xMax = 560` (aligns with right stem of `ี`), `low_tone_dy = -15`, `high_tone_dy = +244`.
   - Tall ascenders (`ป ฝ ฟ ฬ`): `left_dx = -135` (`U+F701..U+F717`).
   - Wide consonants (`ณ ญ ฒ ฌ`, adv ~920): dedicated PUA `U+F720..U+F729` shifted `+290` (`xMax ~ 850`) so Thanthakhat/tones sit at the right stem.
4. **Uniform Scaling & Line Spacing (`build_thai_font.py`):**
   - Apply `--scale 1.10` **after** PUA shifts and `add_zero_x_anchor()` so relative alignments stay exact; adjust vertical metrics to `ascent = 1360`, `descent = -380` (left-shifted tall-ascender marks stay `xMin <= 0`, e.g. `U+F701 xMin = -61`).
   - **WC3 1.26a ignores `hhea.lineGap` / `OS/2.sTypoLineGap`** on `Frame "TEXT"` (pixel-verified). Real multi-line spacing comes from `CGxString::m_lineGap` (`[s+0x6C]`) via runtime hook `f_6F7C7340` gated by `REFROZEN_THAI_LINE_SPACING` (default `1.0` keeps PC/EN untouched; `ports/Refrozen.sh` exports `1.25` only for `language=th`).
5. **Loading Screen Text & Indicator Invariants (`game.dll` 1.26a):**
   - Never convert `LoadingText` in `UI\FrameDef\Glue\Loading.fdf` to `TEXTAREA` (immediate `SIGSEGV` at guest `0x00000000`; engine expects `CTextFrame`).
   - `FRIZQT__.ttf` lacks `▲`/`▼` (`U+25B2`/`U+25BC`); use ASCII `[^]`, `[v]`, `[^/v]` for scroll indicators.
   - Verified offsets: `CLoadingScreen` (`0x6F5A38F0`): `+0x198`=Title, `+0x19C`=Subtitle, `+0x1A0`=LoadingText; `CTextFrame`: `+0x1EC`=`m_text`, `+0x204`=`CGxString*`, `+0x208`=**X**, `+0x20C`=**Y**; `CGxString`: `+0x1C`=`fontH`, `+0x28`=**X**, `+0x2C`=**Y**, `+0x40`=`boxH`, `+0x5C`=`m_text`, `+0x6C`=`m_lineGap`, `+0x70`=`m_flags` (`0x02`=single-line).
   - Hook `f_6F6116C0` (`CTextFrame::CreateGxString`) return for initial Virtual Line Window setup (since `[tf+0x204]` is still `0` during the first `f_6F7C7340` call), and hook `f_6F50B1A0` (2D+3D render batch loop, NOT `f_6F5336F0`/`f_6F5339C0` 3D-only) for live 2D loading-screen scroll updates.

## 3. Verified MPQ & `Allow Local Files` Invariants

1. **`Storm.dll` validates `(attributes)` CRC32 on `.w3m`/`.w3x` reads** (mismatch triggers fatal error `0x85100083` -> unimplemented `user32.dll!LoadStringA`):
   - Always pack replaced files using zlib-sector format (`0x80000200`) and update the `(attributes)` CRC32 table entry for the replaced block index.
2. **MPQ Priority Order:** Always read base files in order `War3Patch.mpq` -> `War3xlocal.mpq` -> `War3x.mpq` -> `war3.mpq`.
   - Read `UI\CampaignStrings.txt` (RoC) from `War3xlocal.mpq` (NEVER `war3.mpq`) and `UI\CampaignStrings_exp.txt` (TFT) from `War3Patch.mpq` (which adds `[Orc]` `Mission1` with trailing `,1` and `Mission2`).
   - **`War3Patch.mpq` shadows loose local files on Linux/reFrozen (`strace`-verified):** Even with `Allow Local Files = 1`, files present inside `War3Patch.mpq` (`UI\CampaignStrings_exp.txt`, `UI\war3skins.txt`) are never `stat`'d on disk. `scripts/thai_pack.py` therefore patches `UI\CampaignStrings_exp.txt` into a copy `ports/lang/th/override/War3Patch.mpq` (MPQ v1, no `(attributes)`/`(signature)`), and `ports/Refrozen.sh` symlinks `$GAME_VIEW/War3Patch.mpq` to it only when `language=th` (leaving `gamedata/War3Patch.mpq` untouched).
3. **23-Byte First-Column Buffer Limit:** First-column header strings in `IntroCinematic`, `OpenCinematic`, `EndCinematic`, and `Mission*` entries of `CampaignStrings*.txt` truncate at **23 bytes** (~7 Thai UTF-8 chars; e.g., use `คัตซีน` 18B, `บทสรุป` 18B, `บทที่ 1` 17B — never 8-char words like `ภาพยนตร์` or `บทส่งท้าย` = 24B). Always validate `len(col0.encode('utf-8')) <= 23` before packing.
4. **FMV Captions (`UI\Captions\*.txt`) MUST stay Standard UTF-8 Thai (NO PUA / NO prefix swap):** `src/cinematic_player.cpp` shapes standard Unicode Thai (`U+0E00-U+0E7F`) natively.
5. **`.wts` Comment-Line Regex:** WC3 dialogue blocks frequently include `// Sound\Dialogue\...` between `STRING N` and `{`. Both `scripts/thai_pack.py` (`shape_wts`) and `scripts/wc3_translate.py` (`WTS_ENTRY_RE`) MUST allow optional comment lines (`(?:\n//[^\n]*)*`) so spoken dialogue lines are never skipped or wiped blank (showing speaker name only).

## 4. Translation Style & Glossary (`scripts/wc3_translate.py`)

- **Tone:** Medieval Fantasy Thai (สำนวนแฟนตาซียุคกลาง), concise for `640x480` readability.
- **Keep in English:** Personal names (`Thrall`, `Arthas`, `Jaina`, `Uther`, `Illidan`), places/factions (`Horde`, `Alliance`, `Scourge`, `Kalimdor`, `Lordaeron`), and race-specific units/war cries (`Grunt`, `Ghoul`, `Lok-Tar`).
- **Translate ALL epithets, noble titles, and hero classes into medieval fantasy Thai consistently:**
  - `Warchief` -> `จอมทัพ` / `ท่านจอมทัพ` (`young warchief` -> `จอมทัพหนุ่ม`)
  - `The Prophet` -> `ผู้พยากรณ์`, `Lich King` -> `ราชันย์ลิช`, `The Betrayer` -> `ผู้ทรยศ`, `Dark Lady` -> `สตรีแห่งความมืด`, `The Lightbringer` -> `ผู้พิทักษ์แสง`
  - `King` -> `กษัตริย์`, `Prince` -> `เจ้าชาย`, `Lord` -> `ท่านลอร์ด`, `Lady` -> `ท่านหญิง`, `Chieftain` -> `หัวหน้าเผ่า`, `Admiral` -> `จอมพลเรือ`, `Captain` -> `นายกอง`
  - `Paladin` -> `อัศวินศักดิ์สิทธิ์`, `Archmage` -> `มหาจอมเวท`, `Death Knight` -> `อัศวินแห่งความตาย`, `Demon Hunter` -> `นักล่าปีศาจ`, `Dreadlord` -> `จ้าวแห่งความสยดสยอง`, `Necromancer` -> `จอมขมังเวทแห่งความตาย`, `High Priestess` -> `มหานักบวชหญิง`, `Druid` -> `นักบวชพงไพร`, `Shaman` -> `ผู้สื่อวิญญาณ`
- **Tags:** Strictly preserve `|cXXXXXXXX`, `|r`, `|n`, `<p>` and verify via `python3 scripts/wc3_translate.py check-tags`.

## 5. Gemini API & Long-Running Translation Runner

- **Zero-dependency REST client (`scripts/wc3_translate.py`):** Both `AQ.*` and `AIza*` keys work directly against `https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent` via Python 3 stdlib `urllib.request` (no `google-genai` package required).
- **Verified model order (`scripts/wc3_translate_config.json`, git-ignored):**
  - Do **not** use `gemini-2.5-flash` (returns `HTTP 404` on these keys).
  - Lead with high-quota Free tier Flash Lite models (`500 RPD / 15 RPM / 250K TPM` per key): `gemini-3.5-flash-lite` -> `gemini-3.1-flash-lite`, followed by lower-quota Flash models (`20 RPD / 5 RPM`): `gemini-3-flash-preview` -> `gemini-3.8-flash` -> `gemini-3.7-flash` -> `gemini-3.6-flash` -> `gemini-3.5-flash` (which can hit `HTTP 503` during high demand).
- **Error handling & exit codes:**
  - `HTTP 402` (depleted credits) / `HTTP 403` (free tier unavailable): immediately mark key `day_limited` to avoid wasted retries.
  - `HTTP 429` with `perday` / `per day` / `daily` in the error body: immediately mark key `day_limited` and rotate without wasting a 60s cooldown.
  - `HTTP 503` or `45s` read timeout `>= 2` consecutive times: immediately rotate to the next model (`exit 2` if all models are temporarily overloaded; `exit 3` if all keys/models hit daily quota).
- **Checking credits & rate limits (no REST endpoint):**
  - Gemini API has no programmatic balance endpoint (`wc3_translate.py status` shows translation progress only).
  - For `HTTP 402` (`Prepay credits depleted`), inspect `aistudio.google.com/billing`, `/usage`, `/spend`, or `/projects` (the `Rate Limit` page can still show `0 / 1K`).
  - For `HTTP 429`, check `aistudio.google.com/rate-limit` under the matching Google account/project to see per-model RPM/TPM/RPD usage.
- **Unattended batch runner (`scripts/run_translate_all.sh`):**
  - Runs story order (`human undead orc nightelf tft_nightelf tft_human tft_undead tft_orc`, or pass specific campaigns; `--bg` runs detached).
  - Saves strictly to `game/thai_work/translation_cache.json` (manual `check-tags` -> `export-source` -> `thai_pack.py` afterward), logs to `game/thai_work/translate_run.log`, and retries `rc=2` up to 5 rounds (120s sleep).

## 6. Export, QA & R36H Deployment Workflow

- **Export 8 main campaigns only (preserve hand-tuned `Prologue01.wts`, `TutorialIn.txt`, `TutorialOp.txt`):**
  `for c in human undead orc nightelf tft_nightelf tft_human tft_undead tft_orc; do python3 scripts/wc3_translate.py export-source --campaign "$c"; done`
- **Pre-pack QA checklist:** Verify `0` tag mismatches (`check-tags`), `0` empty translations, `0` code-fence (` ``` `) or replacement-char (`\ufffd`) artifacts, `CampaignStrings*.ini` first-column `<= 23` UTF-8 bytes, and inspect any `>35`-char entries without Thai characters (allow proper-name lists and chants only).
- **Pack MPQ overrides:**
  `python3 scripts/thai_pack.py --war3-mpq "/mnt/d/Game/Warcraft III/war3.mpq" --src ports/lang/th/source --font ports/lang/th/Fonts/FRIZQT__.ttf --out ports/lang/th/override`
- **When modifying `scripts/thai_pack.py`:** also sync it to `/roms/ports/refrozen/lang/thai_pack.py` on R36H, and copy `override/War3Patch.mpq` + `ports/Refrozen.sh` whenever `CampaignStrings_exp` changes.
- **Deploy to R36H (no `sshpass` required; passwordless SSH key works):**
  - Resolve live IP: `IP=$(avahi-resolve -n -4 playos.local | awk '{print $2}')`
  - Stream `override/` cleanly onto exFAT/FAT32 (`/roms`):
    `tar -C ports/lang/th -czf - override | ssh -o BatchMode=yes ark@"$IP" 'tar -C /roms/ports/refrozen/lang/th -xzf - --no-same-owner --no-same-permissions'`
  - Verify map count (`77` `.w3m`/`.w3x`) and byte size match against local `ports/lang/th/override/`.
