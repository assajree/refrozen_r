# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ Phase 12 (Map Loading Screen Optimization + Weighted PGO)

อัปเดตล่าสุด: 2026-12-26 (จบ Phase 11A + 11B ครบถ้วน และยืนยันผลบน R36H จริงแล้ว)

---

## 1. สถานะปัจจุบัน (VERIFIED — จบ Phase 11)

- **Git State:**
  - Root repo (`/mnt/d/r36h/wc3/refrozen`): branch **`r36h`**, HEAD **`02fb0b8`** (clean working tree; local commits `ac71bec` + `02fb0b8` ยังไม่ได้ push)
  - `tools/x86recomp`: branch **`refrozen`**, HEAD **`f525485`** (clean working tree)
  - Patches ล่าสุดที่ export แล้ว:
    - `patches/x86recomp/0047-runtime-r36h-gl-light-dirty-flat-lights.patch` (`gl::Context` dirty-light/material/matrix early-outs, direct `memcpy` `ReadFv`, flat 8-light `GlesDevice` table + skip `sqrt`/`cos` on point/non-spot lights)
    - `patches/x86recomp/0048-runtime-r36h-inline-dispatch-x87-const.patch` (inline `recomp::Dispatch` primary `game.dll` fast path ใน `lifted.h` + inline `x87::run::ConstValue` ใน `x87.h`)
- **สิ่งที่เสร็จแล้วใน Phase 11:**
  - **Phase 11A (`src/replaced.cpp`, `config/game.manifest`, `0047`):**
    - แทนที่ Top **13 `game.dll` hotspots** (~22.3% ของ block weight รวมใน `game.dll`; **9 Pure-Integer/Exact-Comparison Online-Safe** + **4 `REFROZEN_FAST_FP=1`**) — ผ่าน `REFROZEN_VERIFY_REPLACED=1` **`0 MISMATCH`** (`64/64 PASS` ครบทุกตัวที่ทำงานใน gameplay)
    - ปรับ `gl::Context` + `hle::opengl32 ReadFv` + flat 8-light `GlesDevice`
  - **Phase 11B (`0048`, `game/pgo/r36h_gameplay_p11.profdata`):**
    - Inline `recomp::Dispatch` (ตัด ~95% ของ `23.5M` PLT calls) และ inline `x87::run::ConstValue` (ตัด `12.8M` PLT calls เหลือ 0)
    - เก็บ 10 `.profraw` แบบ Gameplay ล้วน (LostTemple 60 วิ + DotA AI 75 วิ) → `game/pgo/r36h_gameplay_p11.profdata` (`7,513` active lifted functions; dump ที่ `game/pgo/p11b_all_funcs.txt`)
    - อัปเดต `config/r36h_hot_tus.cmake` เป็น **Top 68 Gameplay TUs (`96.91%` weight)** และ `config/r36h_hot_order.txt` เป็น **Top 450 Gameplay Symbols**
    - Rebuild Pass 2 (`build/r36h-arm64`) ด้วย `RECOMP_FAST_FP_INLINE=ON` ตรงกัน (`0` `hash mismatch` บน `src/replaced.cpp` และ hot runtime paths) + deploy ทั้ง `refrozen` และ 4 runtime DSOs ลง R36H ครบแล้ว
- **ผลวัดจริงบน R36H (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, screenshots verified):**
  - **Intro 3D Icecrown:** **`16.8–17.3 ms` (`57.8–59.5 FPS` — ล็อก ~60 FPS!)**, `st = 0.9–1.0 ms`, `rt = 16.7–17.2 ms`
  - **Steady Main Menu:** **`18.9–20.3 ms` (`49.3–52.9 FPS`)**, `st = 1.6–1.7 ms`, `VmRSS = 292 MB`, `VmSwap = 0`
  - **Live `(4)LostTemple.w3x`:** **`30.7–34.9 ms` (median `33.5 ms` / `29.9 FPS`, peak `32.6 FPS`)**, `st = 4.3 ms`, Core 1 `rt = 15.1–16.0 ms`, `VmRSS = 525 MB`, `VmSwap = 0` (เวลาโหลด ~55–66 วิ)
  - **Live `DotA AI v6.90G`:** **`42.2–47.4 ms` steady early-game (median `45.7 ms` / `21.9 FPS`, peak `23.7 FPS`) / `42.7–53.0 ms` with hero-pick overlay (`median 46.9 ms / 21.3 FPS`)**, `st = 5.8–6.5 ms`, Core 1 `rt = 23.0–24.6 ms`, `VmRSS = 580 MB`, `VmSwap = 0` (เวลาโหลด ~164 วิ) — **เร็วขึ้น ~2.0× (`-43.3 ms`) เทียบ Phase 9C (`11.2 FPS`)**
- **สถานะเครื่อง R36H (`ark@playos.local` / `172.20.10.4`):** deploy Pass 2 ล่าสุดครบใน `/roms/ports/refrozen/` + `/roms/ports/Refrozen.sh`, `playfe.service` = `active`, governors คืนค่า `conservative dmc_ondemand simple_ondemand` แล้ว, ลบโฟลเดอร์ชั่วคราว `/roms/ports/refrozen_pgo_*` แล้ว
- **แมป DotA AI บน R36H:** `/roms/ports/openwarcraft3/gamedata/Maps/Downloads/DotA AI v6.90G ENG v4.3e.w3x` (`7.8 MB`)

---

## 2. แผนงาน Phase 12 — Map Loading Screen Optimization + Weighted PGO

> **กฎเหล็ก (ห้ามละเมิด):** Pure Native `640×480`, **Online-Ready 100%** (ห้ามใส่ `-ffast-math` ใน `war3_lifted`; ฟังก์ชัน pure-integer/standard-lib ต้อง **100% bit-exact** และผ่าน `REFROZEN_VERIFY_REPLACED=1` `0 diff`; ฟังก์ชัน FP ที่ไม่ bit-exact ต้อง gate หลัง `REFROZEN_FAST_FP=1` พร้อม fallback `*_lifted`), ห้ามลด Gameplay FPS ลงจากฐาน Phase 11B (`LostTemple <= 33.5 ms` med, `DotA AI <= 45.7–46.9 ms` med), และคง `REFROZEN_WATCHDOG_SECS=0` + governor restore + `playfe=active` เสมอ
>
> **เป้าหมายเวลาโหลด (Stop Condition):**
> - **`DotA AI v6.90G`:** ลดจาก **~164s → `<= 90–110s`** (วัดตั้งแต่ launch จนเฟรมแรกของ gameplay `draws >= 300` ปรากฏ)
> - **`(4)LostTemple.w3x`:** ลดจาก **~55–66s → `<= 40–45s`**
> - **Gameplay FPS & Visuals:** ไม่ลดลงจาก Phase 11B (`LostTemple ~30 FPS` med, `DotA AI ~21–24 FPS`), `err=0x0`, `VmSwap = 0`, ตรวจ screenshots + Shadow-Verify 100%

### Phase 12A — Profile ช่วงโหลดจริงบน R36H (Single-Session `gdb`)

ก่อนเขียนโค้ดใดๆ ให้วัด breakdown จริงช่วง loading screen ของทั้ง **`DotA AI v6.90G`** (ช่วง 10s–150s) และ **`(4)LostTemple.w3x`** (ช่วง 5s–50s) ด้วย single-session `gdb` (`set auto-solib-add off`, `attach`/`detach` 150–200 samples ใน session เดียว, เซฟ `/proc/$RPID/maps` เพื่อ symbolize DSOs ออฟไลน์):
1. แยกสัดส่วนเวลาโหลดจริงออกเป็นกลุ่มชัดเจน:
   - **`game.dll` JASS lexer/parser/compiler & SLK/object-data loader**
   - **`Storm.dll` MPQ decompression** (zlib inflate / PKWARE / SMemAlloc / SStr* / hash lookup)
   - **`ijl15.dll` JPEG/BLP1 decode** (IDCT / YCbCr→RGB / Huffman)
   - **`msvcr80.dll` C runtime** (`memcpy`, `memmove`, `memset`, `strlen`, `strcmp`, `_stricmp`, `strchr`, `memcmp`, `malloc`/`free`, `sprintf`/`strtod`)
   - **`librecomp_runtime` / `librecomp_opengl` / `librecomp_gfx`** (texture upload / `PackPixelsInto` / HLE file I/O)
2. จัดลำดับ Top 15–20 loading hotspots พร้อม % self-PC และ % inclusive call-chain เพื่อคัดเฉพาะตัวที่มี ROI สูงสุดเข้า Phase 12B

### Phase 12B — Native Bit-Exact Replacements สำหรับ Loading Hotspots (`src/replaced.cpp` + Manifests)

ทำเฉพาะกลุ่มที่ Phase 12A พิสูจน์ว่ากินเวลาโหลดจริง โดย **re-lift ลง temp dir แล้วคัดลอกเฉพาะ `gen_*.cpp` ที่เปลี่ยน** (incremental build, ไม่ rebuild 242 TUs) และติด `set_property(SOURCE src/replaced.cpp TARGET_DIRECTORY war3_lifted ...)` สำหรับ include/define ของ lib ภายนอก:

1. **`msvcr80.dll` Pure-Integer String/Memory Primitives (`config/msvcr80.manifest`, 100% bit-exact Online-safe):**
   - `memcpy`, `memmove`, `memset`, `memcmp`, `strlen`, `strcmp`, `strncmp`, `_stricmp`, `_strnicmp`, `strchr`, `strrchr`, `strcpy`, `strncpy` — แทนด้วย native glibc ARM64 NEON (`std::memcpy`/`memmove`/`memset`/`memcmp`/`strlen`/`strcmp` ฯลฯ)
   - *(ระวัง: ตรวจ calling convention `__cdecl` vs `__stdcall` และ return value `eax` ของแต่ละตัวใน `gen_msvcr80_*.cpp` ให้เป๊ะ + Shadow-Verify `64/64 PASS` `0 diff` ทุกตัว)*
2. **`Storm.dll` MPQ / Compression / String Hotspots (`config/storm.manifest`, 100% bit-exact Online-safe):**
   - หาก `zlib` `inflate` / `inflate_fast` ใน `Storm.dll` ติด Top loading hotspots: ตรวจ SONAME `libz.so.1` บน `playOS` vs Docker cross-container แล้วแทนด้วย native `zlib` (`inflateInit` / `inflate` / `inflateEnd` หรือ `uncompress`)
   - แทนที่ `Storm` string/memory/hash hotspots (`SStrCopy`, `SStrCmpI`, `SStrHash` ฯลฯ) หากติด Top 15 จากผล `gdb`
3. **`ijl15.dll` BLP1/JPEG Decode (`config/ijl15.manifest`):**
   - หาก `ijlRead` / IDCT / Huffman ใน `ijl15.dll` กินเวลาโหลดสูง (>5%): ตรวจ SONAME `libjpeg.so.62` (libjpeg-turbo NEON) บน `playOS` vs Docker cross-container แล้วแทน `ijlRead` ด้วย `libjpeg-turbo` (พร้อม fallback `*_lifted` สำหรับโหมดพิเศษ/non-standard header และ Shadow-Verify output buffer + `IJLERR`)
   - *(หมายเหตุ: `gen_ijl15_003.cpp` ยังติด #2 ใน `p11b_all_funcs.txt` ช่วง gameplay ด้วย หากเป็น BLP texture decode ที่รันทั้งตอนโหลดและตอนเล่น จะได้กำไร 2 ต่อ!)*
4. **`game.dll` JASS Parser / SLK / Object Loader Hotspots (`config/game.manifest`):**
   - แทนที่ Top 3–5 pure-integer leaf/loop hotspots ของ JASS lexer/hash table/SLK parser ที่โผล่ใน Phase 12A profile (เช่น hash lookup, token scanner, string interning) พร้อม Shadow-Verify 100%
5. **วัด A/B กลางทางหลังจบ Phase 12B** บน R36H (Shadow-Verify 0 MISMATCH + วัดเวลาโหลด LostTemple & DotA AI + วัด Gameplay FPS ยืนยันไม่ตก)

### Phase 12C — Weighted PGO (`10× Gameplay + 1× Loading`) + Pass 2 + Final Verification

1. **เก็บ Loading `.profraw` เพิ่มเติม (ไม่ต้องทิ้ง Gameplay `.profraw` เดิม!):**
   - หากไม่ได้แก้ `lifted.h`/`x87.h` (แก้แค่ `src/replaced.cpp` + manifests): rebuild Pass 1 แบบ incremental ใน `build/r36h-arm64-pgo-gen` (~5–8 นาที!)
   - Stage บน `/roms/ports/refrozen_pgo_gen/` (ตั้ง `LD_LIBRARY_PATH="$PGO_DIR:$PORT_DIR:/usr/lib/aarch64-linux-gnu"` เพื่อไม่พลาด `libSDL3.so.0`)
   - เก็บ 2 ชุดแยกกันลง `/roms/ports/refrozen_pgo_raw/`:
     - **Loading-only `.profraw`:** รัน LostTemple และ DotA AI จนเข้าหน้า gameplay (`draws >= 200` / `>= 300`) แล้ว `touch /tmp/pgo_flush` ทันที (ไม่ต้อง reset) → ได้ profile ช่วงโหลดล้วน 100%
     - **Gameplay-only `.profraw`:** รีเซ็ต counter หลังเข้า gameplay (`REFROZEN_PGO_RESET_FILE`) แล้วเก็บ 60 วิ (LostTemple) + 75 วิ (DotA AI) → `touch /tmp/pgo_flush`
2. **Weighted Merge ด้วย `llvm-profdata-19`:**
   - Merge แยกเป็น `game/pgo/p12_gameplay.profdata` และ `game/pgo/p12_loading.profdata`
   - รวมแบบถ่วงน้ำหนัก **`10× Gameplay + 1× Loading`**:
     ```sh
     llvm-profdata-19 merge \
       --weighted-input=10,game/pgo/p12_gameplay.profdata \
       --weighted-input=1,game/pgo/p12_loading.profdata \
       -output=game/pgo/r36h_weighted_p12.profdata
     ```
   - **กฎสำคัญสำหรับ ThinLTO & L1I Cache:** สร้าง `config/r36h_hot_tus.cmake` (Top 68 TUs) และ `config/r36h_hot_order.txt` (Top 450 Symbols) จาก **`p12_gameplay.profdata` ล้วน** (ไม่ใช่จาก weighted profile!) เพื่อป้องกันไม่ให้ TU ช่วงโหลดไปแย่งพื้นที่ L1I cache และ ThinLTO ของเกมเพลย์ ขณะที่โค้ดช่วงโหลดทุก TU ยังได้ branch prediction + `-fsplit-machine-functions` + ExtTSP จาก `r36h_weighted_p12.profdata` เต็มๆ!
3. **Rebuild Pass 2 (`build/r36h-arm64`), Deploy Atomic & Final A/B Verification:**
   - ตรวจ `CMakeCache.txt` parity (`RECOMP_FAST_FP_INLINE=ON` ตรงกัน), ตรวจ 0 `hash mismatch` บน `src/replaced.cpp` และ hot runtime paths
   - วัดเวลาโหลดจริง (launch → first gameplay frame) + Gameplay FPS + `VmRSS`/`VmSwap` + `err=0x0` + screenshots ทั้ง **Main Menu**, **`(4)LostTemple.w3x`**, และ **`DotA AI v6.90G`**
   - ตรวจ `PLAYFE=active`, governors คืนค่า `conservative dmc_ondemand simple_ondemand`, ลบ `/roms/ports/refrozen_pgo_*`
4. **ปิดท้าย Phase 12:**
   - Export patches ของ `tools/x86recomp` (ถ้ามี) และ commit บน `tools/x86recomp` branch `refrozen`
   - อัปเดต `R36H_KNOWLEDGE.md` และ `CHANGELOG.md`
   - Commit locally บน root branch `r36h` (Conventional Commits, single-line, ไม่มี co-author trailer, ห้าม push โดยไม่ได้รับอนุญาต)

---

## 3. คำสั่ง Build, Deploy & Verification Guardrails (Verified จาก Phase 10–11)

- **Docker Cross-Compile (`refrozen-r36h-cross:latest`, mount exact host path เสมอ!):**
  ```sh
  docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
    -e PKG_CONFIG_LIBDIR="/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
    -v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen \
    -v "/mnt/d/Game:/mnt/d/Game:ro" \
    -w /mnt/d/r36h/wc3/refrozen \
    refrozen-r36h-cross:latest \
    ninja -C build/r36h-arm64 refrozen
  ```
- **Selective Re-Lift (ห้าม re-lift ทับทั้ง 242 TUs ตรงๆ):**
  ```sh
  rm -rf /tmp/p12_lift && PYTHON=python3 REFROZEN_LLVM_BIN=/usr/bin scripts/lift.sh game/native-install /tmp/p12_lift
  # คัดลอกเฉพาะไฟล์ที่ byte-different เข้า game/generated/war3/ แล้ว rm -rf /tmp/p12_lift
  ```
- **R36H SSH & Headless `-loadfile` Guardrails:**
  - Host: resolve `playos.local` ด้วย Python `socket.gethostbyname` (IP ล่าสุด `172.20.10.4`), user `ark`, pass `ark`, ใช้ Python stdlib `pty` + `ssh`
  - **ห้ามใส่ `--` หน้า `-loadfile`:** รัน `./refrozen --game "$GAME_VIEW" -loadfile 'Maps\...'` ตรงๆ
  - **`REFROZEN_TEST_INPUT`:** ใช้รูปแบบ `<seconds> <action>` (เช่น `145 key Space`, `235 shot p12_dota`) พร้อม `REFROZEN_TEST_FOCUS=follow`
  - **`timeout` PID trap:** อ่าน `VmRSS` จาก `RPID=$(pidof refrozen | awk '{print $1}')` เสมอ (ห้ามใช้ `$!` ของ `timeout`)
  - **Pass 1 `/roms` staging:** ตั้ง `LD_LIBRARY_PATH="$PGO_DIR:$PORT_DIR:/usr/lib/aarch64-linux-gnu"` (ให้ `$PGO_DIR` มาก่อน) และห้ามวาง Pass 1 binary / `.profraw` ใน `/tmp` `tmpfs`
  - **POSIX `sh`:** ใช้ `CNT=$(grep -cE ... || true)` (ห้าม `|| echo 0`) และใส่ `trap cleanup EXIT INT TERM HUP` คืน governors + `systemctl start playfe.service` ทุกครั้ง

---

## 4. Starter Prompt สำหรับเปิด Session ใหม่ (Copy-Paste ได้ทันที)

```text
อ่าน AGENTS_R36H.md, R36H_KNOWLEDGE.md (ช่วง Phase 10–11), HANDOFF_PHASE12.md และใช้ skill r36h-gles-perf แล้วเริ่มลุยยาวอัตโนมัติทำ Phase 12: Map Loading Screen Optimization บน R36H (640x480 native, Pure Optimization, Online-Ready 100%) ต่อเนื่องครบทั้ง 3 ช่วง:
1) Phase 12A: Profile ช่วงโหลด DotA AI v6.90G และ (4)LostTemple.w3x บน R36H ด้วย single-session gdb เพื่อแยกสัดส่วนจริง (JASS/SLK vs Storm.dll MPQ vs ijl15.dll JPEG vs msvcr80.dll)
2) Phase 12B: แทนที่ pure-integer / standard-lib loading hotspots ที่กินเวลาสูงสุด (เช่น msvcr80.dll memcpy/memmove/memset/strlen/strcmp/_stricmp/strchr, Storm.dll zlib inflate ด้วย native libz, ijl15.dll JPEG decode ด้วย native libjpeg-turbo หาก SONAME ตรง playOS, และ JASS/SLK hotspots) ใน src/replaced.cpp + manifests (selective re-lift เฉพาะ TU ที่เปลี่ยน) พร้อม Shadow-Verify 100% (0 MISMATCH) และวัด A/B กลางทาง
3) Phase 12C: เก็บ Gameplay-only + Loading-only PGO บน /roms, merge แบบ Weighted PGO (10x Gameplay + 1x Loading) โดยยังคง config/r36h_hot_tus.cmake และ config/r36h_hot_order.txt จาก Gameplay-only เพื่อไม่ให้แย่ง L1I/ThinLTO ของเกมเพลย์, rebuild Pass 2, deploy atomic ลง R36H และวัดผลจริงครบทุกฉาก

เป้าหมายคือลดเวลาโหลด DotA AI จาก ~164s เหลือ <= 90–110s และ LostTemple จาก ~55–66s เหลือ <= 40–45s โดยไม่ลด Gameplay FPS จาก Phase 11B (LostTemple ~30 FPS med, DotA AI ~21–24 FPS) โดยไม่ต้องหยุดถามระหว่างทาง (รันจนจบพร้อมตรวจ screenshot, คืน playfe/governors, ลบไฟล์ชั่วคราวบน /roms, export patches ถ้ามี, อัปเดต R36H_KNOWLEDGE.md + CHANGELOG.md และ commit locally บน branch r36h ครับ)
```

---

## 5. Roadmap ถัดไป (Phase 13 — Core 0 Gameplay FPS Push)

> เก็บไว้ต่อจาก Phase 12 เมื่อลดเวลาโหลดเรียบร้อยแล้ว — เป้าหมายดัน Gameplay FPS ต่อให้ใกล้เพดาน GPU Core 1 มากที่สุด (**DotA AI `>= 28–32+ FPS`**, **`(4)LostTemple.w3x >= 38–45+ FPS`**, Pure Native `640×480`, Online-Ready 100%)

อ้างอิงข้อมูลจริงจาก `game/pgo/p11b_all_funcs.txt` หลังจบ Phase 11B (GPU Core 1 เหลือ headroom อีก ~17–22 ms):

1. **Dead-Flag Elimination ในตัว Lifter (`recomp_lift`, ROI สูงสุดระยะยาว +20–35% Core 0):**
   - เพิ่ม **intra-basic-block EFLAGS liveness analysis** ใน `tools/x86recomp` เพื่อข้ามการคำนวณ `cf`/`of`/`af`/`zf`/`sf`/`pf` (`SetSZP`/`Parity`) ที่ถูกเขียนทับก่อนถูกอ่าน
   - Re-lift ทั้ง 242 TUs รอบเดียว (100% bit-exact Online-safe) + Weighted PGO Pass 1+2 → ลดขนาด `.text` ~25–35% ช่วย **32 KB L1 I-cache** ของ Cortex-A35 และเร่งทั้งเกมเพลย์ + ช่วงโหลดพร้อมกัน
2. **`gl::Context` & `GlesDevice` 3D Lit Fast-Path (`~25%` ของ block weight รวม, ลดได้ ~2–4 ms/เฟรม):**
   - `gl::Context::DrawElements`: เพิ่ม fast-path ส่งช่วง index `[min_idx..max_idx]` ตรงๆ เมื่อ vertex density สูง (ข้าม `Compact<uint16_t>` remapping บน 3D meshes)
   - `gl::Context::DrawVertices`: ทำ ARM64 NEON vertex gather สำหรับ 3D lit meshes (`248–295` draws/เฟรม) และรีด CPU staging ใน `GlesDevice::DrawImpl`
3. **Top `game.dll` Hotspots รอบ 2 (`src/replaced.cpp`, ลดได้ ~3–5 ms บน DotA / ~2–3 ms บน LostTemple):**
   - `f_6F356240` (`2.85%` game, `10.8M` calls — #1 ที่เหลืออยู่ใน `game.dll`)
   - `f_6F512D40` (`2.68%` game, `x87=525` — bone/model transform)
   - `f_6F7B5F20_lifted` cache-miss path (`2.09%` game, `1.37M` misses — native light attenuation + heap insert)
   - `f_6F4A8240` (`1.18%` game, 21 blocks — spatial grid visitor pure-integer 100%)
   - `f_6F4D4100` (`1.65%`), `f_6F00C910` (`1.48%`), `f_6F47DB20` (`1.41%`), `f_6F5083C0` (`1.30%`), `f_6F719ED0` (`1.11%`)
4. **Miles Audio (`Mss32.dll`) + Inline Thunk Dispatch (`~7.5%` รวม):**
   - `Mss32.dll` (`f_2113D205` / `f_21120FC0` / `f_2113A432` / `f_2113D047` = `~5.3%` block weight รวม): แทนที่หรือเร่ง software mixer/resampler ด้วย NEON ลดการแย่ง DDR3L bandwidth
   - Inline thunk lookup (`target - kThunkBase < kThunkRegionSize`) ใน `lifted.h` เพื่อตัด PLT call ของ `DispatchFallback` (`11.3M` calls) + `hle::CallThunk` (`12.5M` calls)
