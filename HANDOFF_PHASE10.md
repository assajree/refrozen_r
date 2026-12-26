# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ Phase 10 (Core 0 Gameplay / DotA CPU Optimization)

อัปเดตล่าสุด: 2026-12-26 (จบ Phase 9A + 9B + 9C และยืนยันบน R36H จริงครบถ้วนแล้ว)

---

## 1. สถานะปัจจุบัน (VERIFIED — จบ Phase 9)

- **Git State:**
  - Root repo (`/mnt/d/r36h/wc3/refrozen`): branch **`r36h`**, HEAD **`fb03b06`** (clean working tree; local commits ยังไม่ได้ push)
  - `tools/x86recomp`: branch **`refrozen`**, HEAD **`7387711`** (clean working tree)
  - ล่าสุดส่งออกเป็น patch แล้ว 2 ไฟล์:
    - `patches/x86recomp/0044-runtime-r36h-mtex-ui-batch-hw-color.patch` (Phase 9A)
    - `patches/x86recomp/0045-runtime-r36h-zerocopy-mapdraw-compact-fastpath.patch` (Phase 9B)
- **สิ่งที่เสร็จแล้วใน Phase 9:**
  - **Phase 9A (`gles_device.cpp`):**
    - เปลี่ยน `a_diff` / `a_spec` ใน `kUberVs`, `kFast1LitVs`, `kFast1UnlitVs`, `FvfVao` และ `SetupVertexAttribs` จาก `GL_UNSIGNED_INT` bit-unpack เป็น hardware `GL_UNSIGNED_BYTE` normalized + `.zyxw`
    - เพิ่ม 28-byte `MtexVert` (`pos3f + diff4ub_norm + uv2f + tex_slot_u32`), `mtex_vao_`, `kFast1UnlitMtexVs` และ tiered `1 / 4 / 8`-slot fragment shaders (`BuildMtexFragSource`, เลือกตาม `cmd.tex_count` ใน `ExecuteDrawPassGl` เพื่อหลีกเลี่ยง Mali-G31 8-sampler register spill)
    - Exact no-discard alpha (`GREATER 0` / `GEQUAL 1` เมื่อ `dw=0, st=0, SRC_ALPHA/INV_SRC_ALPHA`), exact range-fog unity promotion (`vx^2 + vy^2 + vz^2 <= fog_start^2`), canonical `Fast1VsUnlitUniforms` + `mod_anf` FS UBO, CPU `const_emissive` + `tex0` UV baking, env toggle `REFROZEN_NO_MTEX_BATCH=1`
  - **Phase 9B (`gles_device.cpp` + `gl/context.cpp`):**
    - Zero-Copy `MapDraw()` จองพื้นที่ตรงใน `CurSlot().verts` / `CurSlot().indices` (aligned ตาม `stride`, มี `DiscardUncommittedMap()` guard, in-place vertex baking & adjacent merge, clean rollback เมื่อเข้า `use_mtex`)
    - `Compact<uint16_t>` fast-paths สำหรับ UI quad-6 / repeated quad-list (`4*k + {0,1,2,0,2,3}` และ `{0,1,2,2,1,3}`) + sequential `0..count-1` และ 32-bit `rgba8->argb` swizzle ใน `DrawVertices`
    - Profile Live Skirmish `(4)LostTemple.w3x` ด้วย `gdb` (`set auto-solib-add off`) ยืนยันว่า Core 1 GPU/GLES ไม่เป็นคอขวดอีกต่อไป
  - **Phase 9C (Fresh Runtime PGO Pass 1 / Pass 2):**
    - เก็บ 8 ไฟล์ `.profraw` จาก Intro 3D + Main Menu + Live `(4)LostTemple.w3x` Gameplay บน R36H → merge เป็น `game/pgo/r36h_runtime.profdata` (`1,793` ฟังก์ชัน)
    - Rebuild 4 runtime DSOs (`recomp_gfx`, `recomp_opengl`, `recomp_runtime`, `recomp_x87`) ใน `build/r36h-arm64-rt-pgo` ด้วย **0 `hash mismatch` warnings** (คง 242-TU `war3_lifted` ใน `build/r36h-arm64` ไว้ไม่ให้โดน rebuild) และ deploy ลง R36H ครบแล้ว
- **ผลวัดจริงบน R36H (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, `VmSwap=0`):**
  - **Intro 3D Icecrown:** `48→25` batches (`-26%`) · `st = 1.0–1.2 ms` (`-40%`) · **`rt = 16.5–16.8 ms`** · **`gap = 16.7–17.0 ms` (`58.8–59.9 FPS`)**
  - **Steady Main Menu:** `144→51` batches (`-49%`) · `st = 1.9–2.0 ms` (`-24%`) · `rt = 19.0–19.5 ms` (`~50–52 FPS`) · `VmRSS = 277.7 MB` (`-5.2 MB`)
  - **Live Gameplay `(4)LostTemple.w3x`:** **`319→74` batches (`-77%`)** · **`rt = 15.8–16.5 ms`** (ต่ำกว่างบ 60 FPS `16.67 ms` แล้ว!) · `st = 4.4–4.6 ms` · **`gap = 37.0–39.7 ms` (`25.2–27.0 FPS`)** · `VmRSS = 523.3 MB` (`VmHWM = 531.8 MB`)
- **สถานะเครื่อง R36H (`ark@playos.local` / `172.20.10.4`):** deploy Pass 2 `.so` ล่าสุดครบใน `/roms/ports/refrozen/`, `playfe.service` = `active`, governors คืนค่า `conservative dmc_ondemand simple_ondemand` แล้ว

### คอขวดที่เหลืออยู่ใน Phase 10 (เปลี่ยนจาก GPU → Core 0 CPU 100%)
ใน Live Gameplay `(4)LostTemple.w3x`:
- **Core 1 (GLES/GPU Render Thread):** `rt = 15.8–16.5 ms` → **เหลือเฟือ (เกิน 60 FPS budget แล้ว)**
- **Core 0 (Main Thread `war3_lifted` + `gl::Context` + HLE):** `~37–40 ms` → **เป็นคอขวด 100% ของ Gameplay/DotA** (ตอนนี้ `war3_lifted` 242 TUs ยังใช้ PGO profile เก่าจาก Phase 7 ที่เก็บจากหน้า Main Menu เป็นหลัก ยังไม่เคยเก็บ Gameplay/DotA profile ให้ `war3_lifted` + `config/r36h_hot_tus.cmake` + `config/r36h_hot_order.txt` เลย!)

---

## 2. แผนงาน Phase 10 (แบ่ง 3 เฟสย่อยเรียงตาม ROI)

> **กฎเหล็ก (ห้ามละเมิด):** Pure Native `640×480`, Online-Ready 100% (ห้ามใส่ `-ffast-math` ใน `war3_lifted`, ฟังก์ชัน FP ที่ไม่ bit-exact ต้อง gate หลัง `REFROZEN_FAST_FP=1`), ห้ามใช้ UI caching / half-rate / resolution downscale เป็นค่าเริ่มต้น, และไม่ใช้ triple buffering (`kStagingSlots = 3`) เป็นค่าเริ่มต้น

### Phase 10A — Full-Frame Gameplay/DotA CPU Profiling (หาสัดส่วน Core 0 จริง)
- **เป้าหมาย:** แยกงบเวลา `37–40 ms` บน Core 0 ของ `(4)LostTemple.w3x` (และ DotA map ถ้ามีใน `/roms/ports/refrozen/Maps/`) ออกเป็นสัดส่วนชัดเจน:
  1. `game.dll` simulation / animation / skinning / culling / UI update (`war3_lifted`)
  2. `gl::Context` (`DrawElements`, `DrawVertices`, `TexSubImage2D` / minimap / fog-of-war updates, state calls)
  3. `recomp::Dispatch` / `hle::CallThunk` / `recomp_x87` / Win32 HLE (`QueryPerformanceCounter`, `EnterCriticalSection`, `timeGetTime`, audio/Miles)
- **แนวทางวัดบน R36H:**
  - ใช้ `perf` (ถ้ามีใน kernel/playOS) หรือ lightweight `SIGPROF` / `gdb` sampling (`set auto-solib-add off`, 100–200 samples ระหว่างเกมเพลย์) + lightweight timing counters ชั่วคราวใน `gl::Context` / `GlesDevice` (`st` vs `gl` vs `game` per-frame)
  - ตรวจว่ามี DotA map (`*.w3x`) บนเครื่อง R36H หรือใน `../DOTA/` ที่สามารถใช้ทดสอบโหลดฉากหนัก (unit/hero/ability/UI เต็ม) ได้หรือไม่

### Phase 10B — Full Gameplay-Driven PGO + Hot TU / Symbol Order Refresh สำหรับ `war3_lifted`
- **เป้าหมาย:** กด Gameplay Core 0 จาก `37–40 ms` ลงอย่างมีนัยสำคัญ (`+15–30%` FPS ในฉากเล่นจริง) ด้วยการ optimize `war3_lifted` (242 TUs) โดยตรงจาก profile เกมเพลย์จริง — **ไม่ต้องเดา และ Online-Ready 100%**
- **ขอบเขตงาน:**
  1. สร้าง Pass 1 build ที่ instrument ทั้ง `war3_lifted` และ runtime (ใช้ build dir แยกเช่น `build/r36h-arm64-pgo-full-gen` เพื่อไม่ทับ `build/r36h-arm64`) โดยใส่ mechanism flush profile ที่สะอาด (เช่น `REFROZEN_PGO_FLUSH_FILE` หรือ frame-count flush + `std::_Exit(0)` ไม่ให้โดน `kill -INT` ตัดก่อน write)
  2. เก็บ `.profraw` บน R36H ให้ครอบคลุมทั้ง:
     - Intro 3D + Main Menu
     - Live Skirmish `(4)LostTemple.w3x` (idle + unit movement + combat + minimap/fog-of-war)
     - DotA 6.83 (ถ้าพร้อมทดสอบ)
  3. Merge เป็น `game/pgo/r36h_gameplay.profdata` แล้วตรวจ `llvm-profdata-19 show --topn=100`:
     - อัปเดต `config/r36h_hot_tus.cmake` (ย้าย TUs ที่ร้อนจริงใน Gameplay มาเข้า Targeted ThinLTO + `-O3` เพื่อลด i-cache thrashing บน Cortex-A35 32 KB L1I)
     - อัปเดต `config/r36h_hot_order.txt` (symbol ordering สำหรับ linker `--symbol-ordering-file` ให้ฟังก์ชัน Gameplay ที่เรียกติดกันอยู่หน้า memory เดียวกัน)
  4. Rebuild Pass 2 (`build/r36h-arm64`) ด้วย `game/pgo/r36h_gameplay.profdata` + deploy + วัด A/B เปรียบเทียบกับ Phase 9C

### Phase 10C — Targeted Hotspots (`src/replaced.cpp` + Runtime / `gl::Context` / `x87`)
- **เป้าหมาย:** เก็บตก top hotspots ที่โผล่ชัดจาก `llvm-profdata-19 show --topn=100` และ profiler ใน Phase 10A–10B
- **ตัวเลือกที่คุ้มค่า (ทำเฉพาะที่ตัวเลขพิสูจน์ว่าเกิน 1–2% ของเฟรม):**
  - **1–3 `game.dll` pure-integer / bit-exact hotspots** ใน `src/replaced.cpp` + `config/game.manifest` (ใช้ temp lift dir + copy เฉพาะ `gen_*.cpp` ที่เปลี่ยน + ผ่าน `REFROZEN_VERIFY_REPLACED=1` 0 diff)
  - **`gl::Context` Gameplay overhead:** เช่น dynamic vertex/index buffer updates, `TexSubImage2D` (minimap / fog-of-war texture uploads ทุกเฟรม), matrix stack (`glMultMatrixf` / `glLoadMatrixf` ด้วย NEON), หรือ redundant GL state calls
  - **`recomp_x87` / `recomp_runtime`:** หาก gameplay profile ชี้ว่า x87 emulation หรือ HLE sync calls กินสัดส่วนสูง
  - **Main Menu bonus:** หากมีโอกาสกด `rt` ของ Steady Main Menu (`19.0–19.5 ms`, `51` batches) ลงต่ำกว่า `16.67 ms` โดยไม่กระทบ gameplay ก็สามารถทำควบคู่ได้
- **ปิดท้าย Phase 10:** วัดผลบน R36H ครบทุกฉาก + ตรวจ screenshot + `VmRSS`/`VmHWM`/`VmSwap` + อัปเดต `R36H_KNOWLEDGE.md` และ `CHANGELOG.md` + export patch หากแก้ `tools/x86recomp`

---

## 3. คำสั่ง Build, Deploy & Verification Guardrails

### 3.1 Build Directories ปัจจุบัน (git-ignored)
- `build/r36h-arm64` — main build (`refrozen` + 242-TU `war3_lifted`, อย่าสั่ง clean หรือทับ `game/generated/war3/` โดยไม่จำเป็น)
- `build/r36h-arm64-pgo-gen` — Pass 1 runtime-only PGO gen
- `build/r36h-arm64-rt-pgo` — Pass 2 runtime DSOs (ใช้ `game/pgo/r36h_runtime.profdata` — ล่าสุดที่ deploy อยู่บน R36H)
- **หมายเหตุ CMake Configure:** เมื่อ configure build dir ใหม่ใน Docker ต้องส่ง `-DSDL3_DIR=/opt/r36h-sdl3/lib/cmake/SDL3` เสมอ (ดูค่าอ้างอิงจาก `build/r36h-arm64/CMakeCache.txt`)

### 3.2 Docker Cross-Compile (ต้อง mount exact host path เสมอ!)
```sh
# Rebuild เฉพาะ runtime/GLES (~3–8s)
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -e PKG_CONFIG_LIBDIR="/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
  -v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen \
  -v "/mnt/d/Game:/mnt/d/Game:ro" \
  -w /mnt/d/r36h/wc3/refrozen \
  refrozen-r36h-cross:latest \
  ninja -C build/r36h-arm64-rt-pgo recomp_gfx recomp_opengl recomp_runtime recomp_x87

# Rebuild refrozen binary (เมื่อแก้ src/replaced.cpp หรือทำ full PGO)
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -e PKG_CONFIG_LIBDIR="/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
  -v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen \
  -v "/mnt/d/Game:/mnt/d/Game:ro" \
  -w /mnt/d/r36h/wc3/refrozen \
  refrozen-r36h-cross:latest \
  ninja -C build/r36h-arm64 refrozen
```

### 3.3 Atomic Deploy & SSH Runner Hygiene บน R36H
- Host: `ark@playos.local` (หรือ IP ล่าสุด `172.20.10.4`), pass: `ark`, path: `/roms/ports/refrozen/` (`exfat`)
- ใช้ `.new` → `chmod 755` → `mv -f` เสมอ
- เขียนสคริปต์รันเป็นไฟล์ `.sh` (Unix LF) แล้ว `scp` ไป `/tmp/run_test.sh` เพื่อรันผ่าน SSH — ห้ามส่ง complex quoting ผ่าน `ssh "bash -c '...'"`
- ใช้ `trap cleanup EXIT` คืน governor (`conservative`, `dmc_ondemand`, `simple_ondemand`) และ `systemctl start playfe.service` ทุกครั้ง
- **Tips จาก Phase 9:**
  - โหลด Live Skirmish ตรงๆ ได้ด้วย `-loadfile 'Maps\FrozenThrone\(4)LostTemple.w3x'` (ใช้เวลาโหลด ~63 วินาทีบน R36H; รอจน log ขึ้น `draws=[1-9][0-9]{2,}->`)
  - เมื่อ sample ด้วย `gdb` บน binary 119 MB ให้ส่ง `-ex "set auto-solib-add off"` เพื่อ attach เร็ว (~0.15s) ไม่ให้ค้าง
  - PGO Pass 1 ต้อง flush profile จาก Main Thread (`recomp_flush_pgo_profiles(); std::_Exit(0);`) ก่อนจบโปรเซส เพราะ `kill -INT` จะข้าม profile write

### 3.4 กฎ Git & Security
- Commit ทีละ logical change (Conventional Commits, single-line, ไม่มี co-author trailer), **commit locally เท่านั้น ห้าม push/amend โดยไม่ได้รับอนุญาต**
- ใช้ `-c user.name="assajree" -c user.email="39676282+assajree@users.noreply.github.com"` หาก git แจ้ง author identity
- ห้าม commit `game/`, `tools/`, `build/`, `*.w3x`, `*.w3m`, `*.profraw`, `*.profdata`, หรือไฟล์เกมใดๆ

---

## 4. Starter Prompt สำหรับเปิด Session ใหม่ (Copy-Paste ได้ทันที)

```text
อ่าน AGENTS_R36H.md, R36H_KNOWLEDGE.md (ช่วง Phase 8–9), HANDOFF_PHASE10.md และใช้ skill r36h-gles-perf แล้วเริ่มวางแผนและลงมือทำ Phase 10A (Core 0 Live Gameplay/DotA CPU Profiling บน R36H เพื่อแยกงบเวลา 37–40 ms) ตามด้วย Phase 10B (Full Gameplay-Driven PGO + อัปเดต r36h_hot_tus.cmake / r36h_hot_order.txt สำหรับ war3_lifted) และ Phase 10C (Targeted hotspots ใน src/replaced.cpp หรือ runtime/gl::Context) บน R36H (640x480 native, Pure Optimization, Online-Ready 100%)

ก่อนแก้ไขโค้ดให้ตรวจสอบสถานะ PGO config ปัจจุบัน (CMakeLists.txt, config/r36h_hot_tus.cmake, config/r36h_hot_order.txt) และเสนอแผน Phase 10A สั้นๆ ให้ยืนยันก่อนลงมือครับ
```
