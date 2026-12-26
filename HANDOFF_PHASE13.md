# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ Phase 13 (Core 0 Gameplay FPS Push & Dead-Flag Elimination)

อัปเดตล่าสุด: 2026-12-26 (จบ Phase 12A + 12B + 12C ครบถ้วน และยืนยันผลบน R36H จริงแล้ว — หยุดตามคำสั่งผู้ใช้ก่อนเริ่ม Phase 13)

---

## 1. สถานะปัจจุบัน (VERIFIED — จบ Phase 12)

- **Git State:**
  - Root repo (`/mnt/d/r36h/wc3/refrozen`): branch **`r36h`**, commit ล่าสุดของ Phase 12 คือ **`405c005`** (`ahead 5` จาก `origin/r36h`, ยังไม่ได้ push)
  - `tools/x86recomp`: branch **`refrozen`**, HEAD **`f525485`** (clean working tree, ไม่มีการแก้ไขใน Phase 12)
- **สิ่งที่เสร็จแล้วใน Phase 12 (Map Loading Screen Optimization + Weighted PGO):**
  - **Phase 12A (Single-session `gdb` profile บน R36H):** แยกสัดส่วนเวลาโหลดจริงของทั้ง `(4)LostTemple.w3x` (`game.dll` 30.0%, `ijl15.dll` 16.7%, `msvcr80.dll` 9.2%, `Storm.dll` 5.0%) และ `DotA AI v6.90G` (`game.dll` 37.5%, `msvcr80.dll` 23.0% โดยเฉพาะ `_vsnprintf`/`_output_l` 18.5%, `Storm.dll` 15.0%, `ijl15.dll` 9.0%)
  - **Phase 12B (`src/replaced.cpp`, `config/{msvcr80,storm,ijl15}.manifest`, `CMakeLists.txt`, `docker/Dockerfile.r36h-cross`):**
    - แทนที่ **18 ฟังก์ชัน Pure-Integer / Exact-Semantics Online-Safe** (`msvcr80.dll`: `_vsnprintf`, `_strnicmp`, `_stricmp`, `strtol`, `strlen`, `memset`, `strcmp`, `strchr`, `strncmp`, `memcpy`, `memmove`, `strrchr`, `strcpy`, `strncpy`; `Storm.dll`: `SStrHash`, `SStrCmpI`, `SStrCopy`, `SStrChr`)
    - แทนที่ **1 ฟังก์ชัน `REFROZEN_FAST_FP=1`-gated** พร้อม fallback `*_lifted`: `ijl15.dll!ijlRead` (`600333D0`) ด้วย ARM64 NEON `libjpeg-turbo` (`libjpeg.so.62`, SONAME ตรงกับ `playOS`)
    - ผ่าน Shadow-Verify **`P12B_VERIFY_MISMATCH_COUNT=0`** (`64/64 PASS` 0 diff ทุกตัว pure-integer, `32/32 PASS` `max_px_diff=1` บน `ijlRead`)
  - **Phase 12C (Weighted PGO `10× Gameplay + 1× Loading`):**
    - เก็บ `game/pgo/p12_gameplay.profdata` + `game/pgo/p12_loading.profdata` แยกชุด → รวมเป็น `game/pgo/r36h_weighted_p12.profdata` (`96,492` functions)
    - สร้าง `config/r36h_hot_tus.cmake` (**Top 68 Gameplay TUs, `97.36%` lifted weight**) และ `config/r36h_hot_order.txt` (**Top 450 Gameplay Symbols**) จาก **`p12_gameplay.profdata` ล้วน** + dump `game/pgo/p12c_all_funcs.txt` (`7,637` active funcs)
    - Rebuild Pass 2 (`build/r36h-arm64`, `RECOMP_FAST_FP_INLINE=ON` parity, **0 `hash mismatch`**) + atomic deploy ทั้ง `refrozen` และ 4 runtime DSOs ลง R36H ครบแล้ว
- **ผลวัดจริงบน R36H (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, screenshots verified):**
  - **`DotA AI v6.90G` Load Time:** **`~164s → 102s`** (**`-62s` / `-37.8%`**, เข้าเป้า `<= 90–110s` แล้ว!)
  - **`DotA AI v6.90G` Gameplay:** **`43.0 ms` med (`23.3 FPS`, peak `24.0 FPS`)** steady early-game (`-2.7 ms` / `+6.4%` FPS vs Phase 11B) / **`46.5 ms` med (`21.5 FPS`)** hero-pick overlay, `VmRSS = 580 MB`, `VmSwap = 0`
  - **`(4)LostTemple.w3x` Load Time:** **`~55–66s → 49s`** (`-6 to -17s`)
  - **`(4)LostTemple.w3x` Gameplay:** **`33.0 ms` med (`30.3 FPS`, peak `33.0 FPS`)** (`-0.5 ms` vs Phase 11B), `VmRSS = 533 MB`, `VmSwap = 0`
  - **Steady Main Menu:** **`18.9–20.1 ms` (`49.8–52.9 FPS`)**, `VmRSS = 292 MB`, `VmSwap = 0`
  - **Intro 3D Icecrown:** **`16.7–17.1 ms` (`58.5–59.9 FPS` — ~60 FPS lock)**
- **สถานะเครื่อง R36H (`ark@playos.local` / `172.20.10.4`):** deploy Phase 12C ล่าสุดครบใน `/roms/ports/refrozen/`, `playfe.service = active`, governors คืนค่า `conservative dmc_ondemand simple_ondemand`, ลบ `/roms/ports/refrozen_pgo_*` เรียบร้อยแล้ว

---

## 2. แผนงาน Phase 13 — Core 0 Gameplay FPS Push (อ้างอิง `game/pgo/p12c_all_funcs.txt`)

> **กฎเหล็ก (ห้ามละเมิด):** Pure Native `640×480`, **Online-Ready 100%** (ห้ามใส่ `-ffast-math` ใน `war3_lifted`; ฟังก์ชัน pure-integer/exact 100% bit-exact; ฟังก์ชัน FP ที่ไม่ bit-exact ต้อง gate หลัง `REFROZEN_FAST_FP=1` พร้อม fallback `*_lifted`), Shadow-Verify `0 MISMATCH`, ตรวจ screenshots, `err=0x0`, `VmSwap=0`, คง `REFROZEN_WATCHDOG_SECS=0` + คืน `playfe.service` / governors + ลบ `/roms/ports/refrozen_pgo_*` ทุกครั้ง

Core 1 GPU (`rt = 7.2–10.0 ms` ใน Pass 2) ยังเหลือ headroom มหาศาลใต้ Core 0 (`33.0 ms` LostTemple / `43.0–46.5 ms` DotA AI) — แทร็กที่มี ROI สูงสุดจาก `game/pgo/p12c_all_funcs.txt`:

1. **Dead-Flag Elimination ในตัว Lifter (`tools/x86recomp` / `recomp_lift`, ROI สูงสุดระยะยาว +20–35% Core 0):**
   - เพิ่ม **intra-basic-block EFLAGS liveness analysis** เพื่อข้ามการคำนวณ `cf`/`of`/`af`/`zf`/`sf`/`pf` (`SetSZP`/`Parity`) ที่ถูกเขียนทับก่อนถูกอ่าน
   - ผ่าน test suite ของ `x86recomp` + `tests/test_lifter_patches.py` (ต้อง 100% bit-exact Online-safe) แล้ว re-lift ทั้ง 242 TUs รอบเดียว → ลดขนาด `.text` ~25–35% ช่วย **32 KB L1 I-cache** ของ Cortex-A35 และเร่งทั้งเกมเพลย์ + ลดเวลาโหลด LostTemple (`49s → <= 40–45s`) พร้อมกัน
2. **`gl::Context` & `GlesDevice` 3D Lit Fast-Path (`~26.5%` ของ weight รวมใน `p12c_all_funcs.txt`):**
   - `ToArgb` (`11.42%`), `GlesDevice::DrawImpl` (`9.64%` + lambda `1.27%`), `gl::Context::DrawElements` (`2.80%` — direct range `[min_idx..max_idx]` fast-path ข้าม `Compact<uint16_t>` เมื่อ vertex density สูง), `gl::Context::DrawVertices` (`1.42%` — ARM64 NEON vertex gather สำหรับ 3D lit meshes)
3. **Top Remaining `game.dll` & `Mss32.dll` Hotspots + Inline Thunk Dispatch:**
   - `Mss32.dll` software mixer (`f_2113D205` `2.49%`, `f_21120FC0` `0.98%`, `f_2113A432` `0.97%`)
   - `game.dll` รอบ 2: `f_6F356240` (`1.38%`), `f_6F512D40` (`1.31%`), `f_6F7B5F20_lifted` cache-miss path (`1.05%`), `f_6F4A8240` (pure-integer spatial grid visitor), `f_6F4D4100`, `f_6F00C910`, `f_6F47DB20`
   - Inline thunk lookup (`hle::CallThunk` `0.97%`) ใน `lifted.h` (ทำพร้อม re-lift / Full Weighted PGO รอบเดียว)
4. **Weighted PGO (`10× Gameplay + 1× Loading`) รอบใหม่หลังจบการแก้โค้ด Phase 13:**
   - คง `config/r36h_hot_tus.cmake` และ `config/r36h_hot_order.txt` จาก **`gameplay.profdata` ล้วน** เสมอ
   - ยืนยันผลจริงบน R36H ครบทุกฉาก (Intro, Main Menu, LostTemple, DotA AI)

---

## 3. Starter Prompt สำหรับเปิด Session ใหม่ (Copy-Paste ได้ทันที)

```text
/goal ใช้ skill phased-subagent-goal ร่วมกับ r36h-gles-perf และอ่าน AGENTS_R36H.md, R36H_KNOWLEDGE.md (ช่วง Phase 11–12), HANDOFF_PHASE13.md แล้วลุยยาวอัตโนมัติบน R36H (640x480 native, Pure Optimization, Online-Ready 100%) แบบ 1 sequential self subagent ต่อ 1 Phase (ห้ามรันขนานกัน) เริ่มจาก Phase 13 ตาม HANDOFF_PHASE13.md (Dead-Flag Elimination ใน recomp_lift + gl::Context/GlesDevice 3D fast-path/NEON gather + Top game.dll/Mss32.dll hotspots + Weighted PGO 10x/1x) แล้วต่อ Phase 14+ อัตโนมัติจนกว่าจะเข้า Stop Condition (DotA AI load <= 90-110s & LostTemple <= 40-45s พร้อม Gameplay FPS ชนเพดาน GPU Core 1 หรือ Diminishing Returns < 3% / < 1.0 ms)
```
