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

## 3. Verified MPQ & `Allow Local Files` Invariants

1. **`Storm.dll` validates `(attributes)` CRC32 on `.w3m`/`.w3x` reads** (mismatch triggers fatal error `0x85100083` -> unimplemented `user32.dll!LoadStringA`):
   - Always pack replaced files using zlib-sector format (`0x80000200`) and update the `(attributes)` CRC32 table entry for the replaced block index.
2. **MPQ Priority Order:** Always read base files in order `War3Patch.mpq` -> `War3xlocal.mpq` -> `War3x.mpq` -> `war3.mpq`.
   - Both `UI\CampaignStrings.txt` (RoC) and `UI\CampaignStrings_exp.txt` (TFT) MUST come from `War3xlocal.mpq` (1.26a format with `[Index]` and `CampaignList=`), NEVER `war3.mpq`.
3. **23-Byte First-Column Buffer Limit:** First-column header strings in `IntroCinematic`, `OpenCinematic`, `EndCinematic`, and `Mission*` entries of `CampaignStrings*.txt` truncate at **23 bytes** (~7 Thai UTF-8 chars; e.g., use `คัตซีน` 18B, `บทสรุป` 18B, `บทที่ 1` 17B — never 8-char words like `ภาพยนตร์` or `บทส่งท้าย` = 24B). Always validate `len(col0.encode('utf-8')) <= 23` before packing.
4. **FMV Captions (`UI\Captions\*.txt`) MUST stay Standard UTF-8 Thai (NO PUA / NO prefix swap):** `src/cinematic_player.cpp` shapes standard Unicode Thai (`U+0E00-U+0E7F`) natively.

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
  - Lead with responsive models: `gemini-3-flash-preview` -> `gemini-3.5-flash-lite` -> `gemini-3.1-flash-lite`, followed by `gemini-3.8-flash` -> `gemini-3.7-flash` -> `gemini-3.6-flash` -> `gemini-3.5-flash` (which can hit `HTTP 503` during high demand).
- **Error handling & exit codes:**
  - `HTTP 402` (depleted credits) / `HTTP 403` (free tier unavailable): immediately mark key `day_limited` to avoid wasted retries.
  - `HTTP 503` or `45s` read timeout `>= 2` consecutive times: immediately rotate to the next model (`exit 2` if all models are temporarily overloaded; `exit 3` if all keys/models hit daily quota).
- **Unattended batch runner (`scripts/run_translate_all.sh`):**
  - Runs story order (`human undead orc nightelf tft_nightelf tft_human tft_undead tft_orc`, or pass specific campaigns; `--bg` runs detached).
  - Saves strictly to `game/thai_work/translation_cache.json` (manual `check-tags` -> `export-source` -> `thai_pack.py` afterward), logs to `game/thai_work/translate_run.log`, and retries `rc=2` up to 5 rounds (120s sleep).
