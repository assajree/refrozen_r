# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ Phase 11 (Core 0 Leaf Hotspots + Inline Dispatch/ConstValue + Full Gameplay PGO)

อัปเดตล่าสุด: 2026-12-26 (จบ Phase 10A + 10C-Pre + 10B และยืนยันบน R36H จริงครบถ้วนแล้ว)

---

## 1. สถานะปัจจุบัน (VERIFIED — จบ Phase 10)

- **Git State:**
  - Root repo (`/mnt/d/r36h/wc3/refrozen`): branch **`r36h`**, pushed ถึง `origin/r36h` (`240b52c`, clean working tree)
  - `tools/x86recomp`: branch **`refrozen`**, HEAD **`8111249`** (clean working tree)
  - Patch ล่าสุดที่ export แล้ว:
    - `patches/x86recomp/0046-runtime-r36h-pgo-gameplay-reset-flush.patch` (`#ifdef REFROZEN_PGO_GENERATE` `recomp_reset_pgo_profiles` + `REFROZEN_PGO_RESET_FILE` / `REFROZEN_PGO_FLUSH_FILE`)
- **สิ่งที่เสร็จแล้วใน Phase 10:**
  - **Phase 10A (Core 0 Profiling — `(4)LostTemple.w3x` & `DotA AI v6.90G ENG v4.3e.w3x`):**
    - วัด `REFROZEN_GL_PROFILE=1` + single-session `gdb` (`attach`/`detach` 150 samples ใน ~35 วิ) ยืนยันว่า Core 0 CPU เป็นคอขวด ~2.2×–3.5× เทียบกับ Core 1 GPU (`game.dll` + runtime กิน ~80% บน LostTemple และ ~85% บน DotA AI)
    - พบว่า **60.5%–72.4%** ของฟังก์ชันเกมเพลย์หลักเคยตกอยู่ `COLD (-O2)` นอก `config/r36h_hot_tus.cmake` เดิม
  - **Quick Phase 10C (`src/replaced.cpp`, `config/game.manifest`):**
    - แทนที่ 5 Gameplay leaf hotspots ผ่าน `REFROZEN_VERIFY_REPLACED=1` **`64/64 PASS` (`0 diff` / `max_err=0`)** ครบทุกตัว:
      - `f_6F509910` (3D point-to-segment `dist_sq`, `x87=899`), `f_6F5085F0` (bounding-sphere transform), `f_6F50BFC0` (model bounding-sphere ray pre-reject — **97.8% fast-reject**, `111 hits / 4,889 misses`), `f_6F47D8A0` (**100% pure-integer bit-exact Online-safe** spatial grid visitor + inlined `f_6F47D750` + fast `TSGrowableArray` append ที่ `self+0x0C`), `f_6F7B5F20` (spatial light cache — **98.9% cache hit**, `4,945 hits / 55 misses`)
  - **Phase 10B (Full Gameplay-Only PGO Pass 1 + Pass 2):**
    - เก็บ 10 `.profraw` แบบ **Gameplay ล้วน 100%** (รีเซ็ต counter หลังโหลดแมปเสร็จทั้ง LostTemple 60 วิ + DotA AI 75 วิ) → merge เป็น `game/pgo/r36h_gameplay.profdata` (`7,891` active lifted functions, `1.96B` gameplay block counts; dump อยู่ที่ `game/pgo/p10b_all_funcs.txt`)
    - อัปเดต `config/r36h_hot_tus.cmake` เป็น **Top 52 Gameplay TUs (`93.79%` weight)** และ `config/r36h_hot_order.txt` เป็น **Top 400 Gameplay Symbols**
    - Rebuild Pass 2 (`build/r36h-arm64`) ด้วย `RECOMP_FAST_FP_INLINE=ON` ตรงกัน (`0` `hash mismatch` บน `src/replaced.cpp` และ hot runtime paths) + deploy ทั้ง `refrozen` และ 4 runtime DSOs ลง R36H ครบแล้ว
  - **RK3326 Map-Load Watchdog Fix (`ports/Refrozen.sh`):**
    - เพิ่ม `export REFROZEN_WATCHDOG_SECS="${REFROZEN_WATCHDOG_SECS:-0}"` และ deploy ลง `/roms/ports/Refrozen.sh` แล้ว เพื่อกัน `SIGUSR2` `backtrace()` ใน `watchdog.cpp` ทำให้ `libgcc_s` fault ระหว่างโหลดแมปใหญ่/DotA (164 วิ)
- **ผลวัดจริงบน R36H (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, screenshot verified):**
  - **Live `(4)LostTemple.w3x`:** **`30.7–36.1 ms` (median `35.7 ms`, `27.7–32.6 FPS`)**, `st = 4.3 ms`, Core 1 **`rt = 15.6–16.3 ms`** (~60 FPS GPU ceiling), `VmRSS = 540 MB`, `VmSwap = 0`
  - **Live `DotA AI v6.90G`:** **`50.7–63.8 ms` (median `56.5 ms`, `17.7–19.7 FPS`)**, `st = 6.3–6.9 ms`, Core 1 **`rt = 24.2–25.8 ms`** (~40 FPS GPU ceiling), `VmRSS = 586 MB`, โหลด `164s` (`0s` regression!) — **เร็วขึ้น `+58%` (`-32.5 ms/เฟรม`) เทียบ Phase 9C (`11.2 FPS`)**
  - **Steady Main Menu:** **`19.4–21.0 ms` (`~48–51 FPS`)**, `st = 1.8–2.0 ms`, `VmRSS = 302.8 MB`, `VmSwap = 0`
- **สถานะเครื่อง R36H (`ark@playos.local` / `172.20.10.4`):** deploy Pass 2 ล่าสุดครบใน `/roms/ports/refrozen/` + `/roms/ports/Refrozen.sh`, `playfe.service` = `active`, governors คืนค่า `conservative dmc_ondemand simple_ondemand` แล้ว
- **แมป DotA AI บน R36H:** `/roms/ports/openwarcraft3/gamedata/Maps/Downloads/DotA AI v6.90G ENG v4.3e.w3x` (`7.8 MB`)

---

## 2. แผนงาน Phase 11 (รันต่อเนื่อง 11A → 11B จบครบในรอบเดียว)

> **กฎเหล็ก (ห้ามละเมิด):** Pure Native `640×480`, Online-Ready 100% (ห้ามใส่ `-ffast-math` ใน `war3_lifted`, ฟังก์ชัน FP ที่ไม่ bit-exact ต้อง gate หลัง `REFROZEN_FAST_FP=1` และผ่าน `REFROZEN_VERIFY_REPLACED=1` `0 diff` / `max_err=0` พร้อม fallback `*_lifted`), ห้ามใช้ UI caching / half-rate / resolution downscale เป็นค่าเริ่มต้น, และไม่ใช้ triple buffering (`kStagingSlots = 3`) เป็นค่าเริ่มต้น
>
> **เป้าหมาย FPS (Stop Condition):** ดันให้ใกล้เพดาน Core 0 มากที่สุดภายใน **Phase 11A + 11B** — ตั้งเป้า **`DotA AI v6.90G >= 24–28 FPS` (median `<= 42 ms`)** และ **`(4)LostTemple.w3x >= 36–42 FPS` (median `<= 28 ms`)** พร้อมตรวจ screenshot + Shadow-Verify 100%

### Phase 11A — แทร็ก 1: Top `game.dll` Hotspots (`src/replaced.cpp`) + `gl::Context` (Incremental, ไม่ rebuild 242 TUs)

จากข้อมูลจริงใน `game/pgo/p10b_all_funcs.txt` (`game.dll` = `49.9%` ของ block weight รวม) เป้าหมายหลักเรียงตาม ROI:

1. **Top 8–12 `game.dll` Leaf & Loop Hotspots ใน `src/replaced.cpp` + `config/game.manifest`** (re-lift ลง temp dir แล้วคัดลอกเฉพาะ `gen_game_*.cpp` ที่เปลี่ยนเท่านั้น):
   - **กลุ่ม x87 หนัก (`REFROZEN_FAST_FP=1` + `REFROZEN_VERIFY_REPLACED=1`):**
     - `f_6F7B7510` (`gen_game_174.cpp`, `2.97%` game, `617` lines, `x87=233`)
     - `f_6F73B120` (`gen_game_162.cpp`, `2.85%` game, `528` lines, `x87=201`)
     - `f_6F512D40` (`gen_game_115.cpp`, `2.18%` game, `1,515` lines, `x87=525`)
     - `f_6F719E80` (`gen_game_160.cpp`, `2.19%` game, `266` lines, `x87=84`)
     - `f_6F7B5F20` cache-miss path (`gen_game_174.cpp`, `1.63%` game, `1.3M` misses, `x87=590` — ทำ native attenuation + heap insert ลด miss cost)
     - `f_6F4D4100` (`gen_game_109.cpp`, `1.42%` game, `990` lines, `x87=157`) / `f_6F46C9C0` (`gen_game_100.cpp`, `1.41%` game, `673` lines, `x87=104`) / `f_6F4B5050` (`gen_game_107.cpp`, `x87=1,580`)
   - **กลุ่ม Pure-Integer 100% bit-exact (`x87=0`, Online-safe เสมอไม่ต้อง gate):**
     - `f_6F73B230` (`gen_game_162.cpp`, **`19.1M` calls!**, `317` lines)
     - `f_6F751EE0` (`gen_game_164.cpp`, **`8.2M` calls!**, `640` lines)
     - ชุด `f_6F6EEC00` (`4.1M` calls, `53` lines) / `f_6F6EEE20` (`1.76M` calls) / `f_6F6EF000` (`gen_game_156.cpp`)
     - `f_6F03FA30` (`gen_game_004.cpp`, `2.34M` calls, `183` lines)
   - **กลุ่ม DotA Picking Loop (`5.0%` game รวมกัน):**
     - `f_6F4D2D70` (`gen_game_109.cpp`, `2.93%` game, `276` lines) และ `f_6F0116E0` (`gen_game_001.cpp`, `2.04%` game, `402` lines) — ตัววนเรียก `f_6F50BFC0` ที่สามารถตัด lifted call overhead และ fast-skip ได้ตรงๆ
   - *(เลือกทำเฉพาะตัวที่แกะแล้วสะอาดปลอดภัยและผ่าน Shadow-Verify 100%)*

2. **รีด `gl::Context` & `GlesDevice` (`tools/x86recomp`):**
   - `gl::Context::Light` (`7.2M` calls ใน `r36h_gameplay.profdata`), `hle::opengl32 ReadFv` (`7.7M` calls), `gl::Context::ApplyMatrices` (`2.9M` calls) — ตรวจ redundant `glLightfv` calls (early-out ถ้าค่าเดิมไม่เปลี่ยน) และลด overhead copy/dirty flags
   - ตรวจ `GlesDevice::DrawImpl` staging สำหรับ 3D lit draws (`248` draws บน LT / `295` draws บน DotA) เพื่อกด `st` ลงอีก `~1–2 ms`

3. **วัดผล A/B กลางทางหลังจบ Phase 11A** บน R36H (`REFROZEN_VERIFY_REPLACED=1` + clean FPS run ทั้ง LostTemple และ DotA AI) ก่อนเข้าสู่ Phase 11B

---

### Phase 11B — แทร็ก 2: Inline `Dispatch` + Inline `x87::ConstValue` + Full Gameplay-Only PGO รอบเดียวจบ

> **หมายเหตุสำคัญ:** การแก้ `lifted.h` / `x87.h` จะบังคับ rebuild ทั้ง 242 TUs (~35–50 นาที) ดังนั้นให้ทำ **หลัง** Phase 11A เสร็จสมบูรณ์แล้ว เพื่อทำ Full Gameplay-Only PGO Pass 1 + Pass 2 **เพียงรอบเดียวจบ** (0 `hash mismatch`)

1. **Inline `recomp::Dispatch` fast path ใน `tools/x86recomp/src/runtime/lifted.h` + `dispatch.cpp`:**
   - ใน `r36h_gameplay.profdata` พบ `recomp::Dispatch` ถูกเรียกข้าม PLT เข้า `librecomp_runtime.so` สูงถึง **`23.5M` ครั้ง** (~95% hit `g_primary` = `game.dll`)
   - Export struct/pointer `g_primary_lo`, `g_primary_size`, `g_primary_table` (หรือ `FastRange g_primary` visibility default) แล้วเขียน `inline void DispatchFast(Ctx& c, uint32_t target, uint32_t va)` ใน `lifted.h` เช็ก `poff < g_primary.size` และเรียก `fn(c)` ตรงๆ (fallback เรียก `DispatchSlow` หรือ `Dispatch`) — ตัด PLT call + register spill ออก ~95% ของ `23.5M` indirect calls!
   - *(เช็กให้ชัวร์ว่าไม่กระทบ `RECOMP_FAULT_FRAME_FLAGS` / SEH / `test_loader` / linker `--no-undefined`)*
2. **Inline `x87::run::ConstValue` ใน `tools/x86recomp/src/runtime/x87.h`:**
   - ใน `r36h_gameplay.profdata` พบ `x87::run::ConstValue` / `ConstOf` ถูกเรียกข้าม PLT เข้า `librecomp_x87.so` สูงถึง **`12.8M` ครั้ง** แค่เพื่อโหลดค่าคงที่ (`0.0`, `1.0`, `pi`, `log2(10)`, `log2(e)`, `log10(2)`, `ln(2)`)
   - ย้าย lookup table ของค่าคงที่ (ทั้งโหมด `RECOMP_FAST_FP_INLINE` double และ SoftFloat F80) มาเป็น `inline` ใน `x87.h` (คง symbol ใน `x87.cpp` ไว้เพื่อ ABI compatibility) — ตัด PLT call `12.8M` ครั้งเหลือ 0!
3. **Full Gameplay-Only PGO Pass 1 → Pass 2 (รอบเดียวจบ):**
   - ตรวจ `CMakeCache.txt` ให้ **`RECOMP_FAST_FP_INLINE=ON`** ตรงกันระหว่าง `build/r36h-arm64-pgo-gen` และ `build/r36h-arm64` เสมอ!
   - Build Pass 1 (`build/r36h-arm64-pgo-gen`), deploy ลง `/roms/ports/refrozen_pgo_gen/` (ห้ามวาง `/tmp` `tmpfs`!), เก็บ `.profraw` แบบ **Gameplay ล้วน 100%** (รีเซ็ต counter หลังโหลดแมปเสร็จด้วย `REFROZEN_PGO_RESET_FILE` / `REFROZEN_PGO_FLUSH_FILE`) ทั้ง `(4)LostTemple.w3x` (60 วิ) และ `DotA AI v6.90G` (75 วิ) ลง `/roms/ports/refrozen_pgo_raw/` → ลบทิ้งหลังดึงกลับ host
   - Merge เป็น `game/pgo/r36h_gameplay_p11.profdata` แล้วอัปเดต `config/r36h_hot_tus.cmake` (พิจารณาขยายจาก 52 → **64–72 TUs** หาก coverage พุ่ง >96% โดยเฉพาะ `gen_game_162`, `gen_game_076`, `gen_game_156`, `gen_game_004`) และ `config/r36h_hot_order.txt` (Top 400–500 symbols)
   - Build Pass 2 (`build/r36h-arm64`: `refrozen` + 4 runtime DSOs), deploy แบบ atomic ลง `/roms/ports/refrozen/`, วัด A/B ครบทั้ง **Intro 3D + Main Menu + `(4)LostTemple.w3x` + `DotA AI v6.90G`**, ตรวจ screenshot + `VmRSS`/`VmSwap` + `err=0x0` + `playfe=active` + governors
4. **ปิดท้าย Phase 11:**
   - Export patches ของ `tools/x86recomp` (`0047-*.patch`, `0048-*.patch`) และ commit บน `tools/x86recomp` branch `refrozen`
   - อัปเดต `R36H_KNOWLEDGE.md` และ `CHANGELOG.md`
   - Commit locally บน root branch `r36h` (Conventional Commits, single-line, ไม่มี co-author trailer, ห้าม push โดยไม่ได้รับอนุญาต)

---

## 3. คำสั่ง Build, Deploy & Verification Guardrails (Verified จาก Phase 10)

### 3.1 Docker Cross-Compile (`refrozen-r36h-cross:latest`, mount exact host path เสมอ!)
```sh
# Rebuild เฉพาะ runtime/GLES (~3–8s)
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -e PKG_CONFIG_LIBDIR="/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
  -v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen \
  -v "/mnt/d/Game:/mnt/d/Game:ro" \
  -w /mnt/d/r36h/wc3/refrozen \
  refrozen-r36h-cross:latest \
  ninja -C build/r36h-arm64 recomp_gfx recomp_opengl recomp_runtime recomp_x87

# Rebuild refrozen binary (incremental ~20s–5m เมื่อแก้ src/replaced.cpp + 2–3 gen_*.cpp)
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -e PKG_CONFIG_LIBDIR="/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
  -v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen \
  -v "/mnt/d/Game:/mnt/d/Game:ro" \
  -w /mnt/d/r36h/wc3/refrozen \
  refrozen-r36h-cross:latest \
  ninja -C build/r36h-arm64 refrozen
```

### 3.2 R36H SSH & DotA AI Test Tips
- Host: resolve `playos.local` ด้วย Python `socket.gethostbyname` (IP ล่าสุด `172.20.10.4`), user `ark`, pass `ark`, ใช้ Python stdlib `pty` + `ssh` (`sshpass` ไม่มี)
- DotA AI map มีช่องว่างในชื่อไฟล์และมีหน้า `"Press Any Key to Continue"` หลังโหลดเสร็จ (~164 วิ):
  - สร้าง tmpfs symlink `/tmp/refrozen-game/Maps/p10a_target.w3x -> /roms/ports/openwarcraft3/gamedata/Maps/Downloads/DotA AI v6.90G ENG v4.3e.w3x` แล้วรัน `-loadfile 'Maps\p10a_target.w3x'`
  - ส่ง `REFROZEN_TEST_INPUT` กด `key Space` / `key Return` ทุก 10–15 วิ ช่วง `145–215s` (หรือ `180–390s` สำหรับ Pass 1)
  - ตั้ง `REFROZEN_WATCHDOG_SECS=0` เสมอ (ปิด `REFROZEN_GL_PROFILE` ตอนวัด FPS จริง ใช้เฉพาะ `REFROZEN_GLES_PROFILE=1`)
- ใน POSIX `sh` ห้ามเขียน `CNT=$(grep -cE ... || echo 0)` (ได้ `"0\n0"`), ให้ใช้ `CNT=$(grep -cE ... || true)`
- ใช้ `trap cleanup EXIT INT TERM HUP` คืน governors (`conservative`, `dmc_ondemand`, `simple_ondemand`) และ `systemctl start playfe.service` ทุกครั้ง

---

## 4. Starter Prompt สำหรับเปิด Session ใหม่ (Copy-Paste ได้ทันที)

```text
อ่าน AGENTS_R36H.md, R36H_KNOWLEDGE.md (ช่วง Phase 9–10), HANDOFF_PHASE11.md และใช้ skill r36h-gles-perf แล้วเริ่มลุยยาวอัตโนมัติทำ Phase 11A (Track 1: แทนที่ Top 8–12 game.dll hotspots ใน src/replaced.cpp + ปรับ gl::Context/GlesDevice + Shadow-Verify 100% + วัด A/B บน R36H) ต่อเนื่องด้วย Phase 11B (Track 2: Inline recomp::Dispatch fast path ใน lifted.h + Inline x87::run::ConstValue ใน x87.h + Full Gameplay-Only PGO Pass 1/2 รอบเดียวจบพร้อมอัปเดต r36h_hot_tus.cmake / r36h_hot_order.txt) บน R36H (640x480 native, Pure Optimization, Online-Ready 100%)

เป้าหมายคือดัน DotA AI v6.90G ให้แตะ >= 24–28 FPS (median <= 42 ms) และ (4)LostTemple.w3x >= 36–42 FPS (median <= 28 ms) โดยไม่ต้องหยุดถามระหว่างทาง (รันจนจบ Phase 11A → 11B พร้อมตรวจ screenshot, คืน playfe/governors, export patches, อัปเดต R36H_KNOWLEDGE.md + CHANGELOG.md และ commit locally บน branch r36h ครับ)
```
