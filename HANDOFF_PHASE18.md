# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ Phase 18 (Map Loading Round 2: ดัน `DotA AI < 60s`)

อัปเดตล่าสุด: 2026-12-27 (จบ Phase 16 + Phase 17 ครบถ้วน และ push ขึ้น `origin/r36h` แล้ว)

---

## 1. สถานะปัจจุบัน (VERIFIED — จบ Phase 17)

- **Git State:**
  - Root repo (`/mnt/d/r36h/wc3/refrozen`): branch **`r36h`**, synced กับ `origin/r36h` (`a5039fd`: Phase 16 `5d0a926` + Phase 17 `421a56a` + `AGENTS_R36H.md` `a5039fd`)
  - `tools/x86recomp`: branch **`refrozen`**, HEAD **`f6ba6bd`** (clean working tree; patches `0053`–`0054` export แล้ว)
- **ผลวัดจริงล่าสุดบน R36H (`render_scale = 1.0` Native `640×480`, `performance` governor, Online-Ready 100%, `err=0x0`, `VmSwap=0`, screenshots verified):**
  - **`DotA AI v6.90G`:** Load **`76.00s`** *(ลดรวม `-88s` / `-53.7%` จาก `164s`)* | Gameplay **`27.9 FPS` (`35.90 ms` med, peak `31.2 FPS`)**, `VmRSS = 590.9 MB`
  - **`(4)LostTemple.w3x`:** Load **`42.35s`** | Gameplay **`42.4 FPS` (`23.60 ms` med, peak `50.0 FPS`!)**, `VmRSS = 535.2 MB`
  - **Steady Main Menu:** **`49.0 FPS` (`20.40 ms`, peak `52.4 FPS`)** *(หรือ `58.5 FPS` เมื่อตั้ง `render_scale = 0.75` Hybrid 3D-Only ใน `ports/refrozen.cfg`)*
  - **Intro 3D Icecrown:** **`57.1 FPS` (`17.50 ms`, peak `58.5 FPS`)**
- **โครงสร้าง Binary & PGO ปัจจุบัน:**
  - Single static `refrozen` binary (`122 MB`, 0 `librecomp_*.so` deps, cross-TU ThinLTO ข้าม runtime + hot lifted TUs + `src/replaced.cpp`)
  - Weighted PGO **`3:1`** (`3× Gameplay + 1× Loading`, `game/pgo/r36h_weighted_p17.profdata`) + `config/r36h_hot_tus.cmake` (Top 68 Gameplay + Top 15 Loading-only TUs) + `config/r36h_hot_order.txt` (Gameplay-only Top 450 symbols)
  - ไฟล์ profile อ้างอิงพร้อมใช้: `game/pgo/p17_loading_funcs.txt`, `game/pgo/p17_all_funcs.txt`, `game/pgo/p17_loading.profdata`, `game/pgo/p17_gameplay.profdata`
- **สถานะเครื่อง R36H (`ark@playos.local`):** deploy Phase 17 ล่าสุดครบใน `/roms/ports/refrozen/`, `playfe.service = active`, governors คืนค่า `conservative dmc_ondemand simple_ondemand`, ลบ `/roms/ports/refrozen_pgo_*` แล้ว

---

## 2. แผนงาน Phase 18 — Map Loading Round 2 (ดัน `DotA AI < 60s`)

> **เป้าหมาย:**
> - **`DotA AI v6.90G` Load Time:** ลดจาก **`76.0s` → `< 60s`** (เป้า `55–60s`)
> - **`(4)LostTemple.w3x` Load Time:** ลดจาก **`42.35s` → `~35–38s`**
> - **Gameplay FPS Guardrail (`1.0` Native):** ยอมให้ขยับได้ไม่เกิน `<= 1–2 FPS` จาก Phase 17 (`LostTemple ~42.4 FPS`, `DotA AI ~27.9 FPS`)
> - **กฎเหล็ก:** Online-Ready 100% bit-exact (ห้าม `-ffast-math` ใน `war3_lifted`), Shadow-Verify **`0 MISMATCH`** ทุกฟังก์ชันที่แทนที่, Selective re-lift (ไม่แก้ `lifted.h`/`x87.h`/`ctx.h`), ตรวจ screenshots (`intro/lt/dota.bmp`), `err=0x0`, `VmSwap=0`, คืน `playfe.service` + governors และลบ `/roms/ports/refrozen_pgo_*`

### แทร็กงานหลัก (อ้างอิง `game/pgo/p17_loading_funcs.txt`)

1. **Track 18A — Top Unreplaced Loading Hotspots (`~26%` ของ block count ตอนโหลด, คาดลด `-12 ถึง -18s`):**
   - **`#1 f_6F75C550` (`8.56%`, `356.4M`, `gen_game_165.cpp`):** คอขวดอันดับ 1 ของหน้าโหลดทั้งหมด
   - **`Storm.dll` (`6.34%` รวม):** `#4 f_1503F630` (`4.69%`), `#17 f_1503F4F0` (`0.91%`), `#22 f_1503EEB0` (`0.74%`) — ตรวจสอบว่าเป็น MPQ/zlib decompression หรือ Storm heap allocator (ถ้าเป็น zlib สามารถใช้ `libz.so.1` ที่ตรง SONAME บน `playOS` ได้)
   - **`game.dll` JASS & SLK/Terrain:**
     - JASS Flex lexer `#8 f_6F45FF30` (`2.73%`) + Bison parser `#9 f_6F464460` (`2.73%`) = `5.46%`
     - Terrain / SLK / ObjectData: `#11 f_6F74CC90` (`1.88%`), `#14 f_6F4A0E80` (`1.39%`), `#15 f_6F4CB3F0` + `#18 f_6F4CB320` (`1.97%`), `#21 f_6F7E1059` (`0.79%`)
   - ใช้ **selective re-lift** ลง `/tmp/p18_lift` คัดลอกเฉพาะ `gen_*.cpp` ที่ byte-different และผ่าน `REFROZEN_VERIFY_REPLACED=1` **`0 MISMATCH`** ทุกตัว!
2. **Track 18B — เร่ง Replaced Hot Loops ที่ยังติด Top 10 (`src/replaced.cpp`, คาดลด `-2 ถึง -4s`):**
   - **`#10 Sha1TransformNative` (`1.96%`, `32.4M`):** ตรวจ `/proc/cpuinfo` บน RK3326 ว่ามี ARMv8 `sha1` crypto extension หรือใช้ `libcrypto` / unrolled SHA-1 เพื่อเร่งให้เร็วขึ้น 3–5× (Shadow-Verify `0 diff`)
   - **`#5 f_6F6FA2A0` (`4.55%`, `94.6M`):** เร่ง linear scan stride-`0x18` ด้วย unroll / ARM64 NEON
   - **`#2 f_6F706B40` (`7.68%`):** รีด inner loop ของ `TSHashTable::Ptr` + string compare
3. **Track 18C — Refresh Weighted PGO (`3:1`) + Deploy (`zstd -9` + `scp -q`) + Full R36H A/B Verification:**
   - Rebuild Pass 1 แบบ incremental (`build/r36h-arm64-pgo-gen`), stage บน `/roms/ports/refrozen_pgo_gen/`, เก็บ Loading-only + Gameplay-only `.profraw`
   - Merge **`3:1`** (`--weighted-input=3,p18_gameplay.profdata --weighted-input=1,p18_loading.profdata`) → `game/pgo/r36h_weighted_p18.profdata`, อัปเดต `config/r36h_hot_tus.cmake` (Top 68 Gameplay + Top 15 Loading-only TUs) และ `config/r36h_hot_order.txt` (Gameplay-only Top 450 symbols), dump `game/pgo/p18_loading_funcs.txt` & `game/pgo/p18_all_funcs.txt`
   - Rebuild Pass 2 (`build/r36h-arm64`, ตรวจ `0 hash mismatch`), deploy atomic ด้วย `zstd -9 -T0` + `scp -q`
   - วัด A/B จริงบน R36H (`1.0` Native): เวลาโหลด + Gameplay FPS ของ `DotA AI v6.90G`, `(4)LostTemple.w3x`, Main Menu, Intro 3D + ตรวจ screenshots (`intro/lt/dota.bmp`) + `err=0x0` + `VmSwap=0`
   - อัปเดต `R36H_KNOWLEDGE.md` + `CHANGELOG.md`, export patches (ถ้ามี), Auto-Learn (ถ้ามี gotcha ใหม่ → sync `my-skill`), **commit locally บน branch `r36h` อย่างเดียว (ห้าม `git push`, ห้ามปิดเครื่อง)** แล้วหยุดสรุปผลครับ

---

## 3. Starter Prompt สำหรับเปิด Session ใหม่ (Copy-Paste ได้ทันที)

```text
ใช้ skill r36h-gles-perf และอ่าน AGENTS_R36H.md, R36H_KNOWLEDGE.md (ช่วง Phase 16–17), HANDOFF_PHASE18.md และ Top 30 ของ game/pgo/p17_loading_funcs.txt แล้วลุยทำ Phase 18 (Map Loading Round 2) รอบเดียวจบครบทุกขั้นตอนบน R36H (render_scale=1.0 Native 640x480, Online-Ready 100% bit-exact):

1) Track 18A: แทนที่ Top Unreplaced Loading Hotspots ที่มี ROI สูงสุดใน src/replaced.cpp + manifests (selective re-lift ลง /tmp/p18_lift คัดลอกเฉพาะ gen_*.cpp ที่เปลี่ยน, ห้ามแตะ lifted.h/x87.h/ctx.h) โดยเฉพาะ #1 f_6F75C550 (8.56%), Storm.dll f_1503F630/f_1503F4F0/f_1503EEB0 (6.34%), JASS yylex f_6F45FF30 / yyparse f_6F464460 (5.46%), และ Terrain/SLK f_6F74CC90/f_6F4A0E80/f_6F4CB3F0/f_6F4CB320 พร้อม Shadow-Verify 100% (REFROZEN_VERIFY_REPLACED=1 ต้อง 0 MISMATCH ทุกตัว)
2) Track 18B: เร่ง Replaced Hot Loops ที่ยังติด Top 10 ได้แก่ Sha1TransformNative (1.96% — เช็ก ARMv8 sha1 hw extension บน RK3326 หรือ unrolled), f_6F6FA2A0 (4.55% — NEON/unrolled stride-0x18 scan), และ f_6F706B40 (7.68% — TSHashTable::Ptr) พร้อม Shadow-Verify 0 diff
3) Track 18C: เก็บ PGO ใหม่บน /roms, merge แบบ 3:1 Weighted PGO (3x Gameplay + 1x Loading) + Top 68 Gameplay + Top 15 Loading-only TUs ใน config/r36h_hot_tus.cmake แต่ล็อก config/r36h_hot_order.txt 450 ตัวแรกเป็น Gameplay-only ล้วน, rebuild Pass 2 (0 hash mismatch), deploy atomic ด้วย zstd -9 + scp -q, และวัด A/B จริงบน R36H ครบทุกฉาก (Intro, Main Menu, LostTemple, DotA AI)

เป้าหมายคือดันเวลาโหลด DotA AI จาก 76s ลงต่ำกว่า 60s และ LostTemple เหลือ ~35–38s โดยยอมให้ Gameplay FPS ขยับได้ <= 1–2 FPS จาก Phase 17 (LostTemple 42.4 FPS, DotA AI 27.9 FPS) พร้อมตรวจ screenshots (intro/lt/dota.bmp), err=0x0, VmSwap=0, คืน playfe.service + governors, ลบ /roms/ports/refrozen_pgo_*, อัปเดต R36H_KNOWLEDGE.md + CHANGELOG.md, Auto-Learn (ถ้ามี gotcha ใหม่ sync เข้า /mnt/d/Project/my-skill), และ commit locally บน branch r36h อย่างเดียว (ไม่ต้อง git push และไม่ต้องปิดเครื่อง) แล้วหยุดสรุปผลครับ
```
