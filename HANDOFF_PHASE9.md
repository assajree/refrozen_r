# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ Phase 9 (Lock 60 FPS Menu + Boost Gameplay/DotA)

อัปเดตล่าสุด: 2026-12-26 (จบ Phase 8A + 8B และยืนยันบน R36H จริงครบถ้วนแล้ว)

---

## 1. สถานะปัจจุบัน (VERIFIED — จบ Phase 8)

- **Git State:**
  - Root repo (`/mnt/d/r36h/wc3/refrozen`): branch **`r36h`**, HEAD **`a9002f0`** (clean working tree; local commit ยังไม่ได้ push)
  - `tools/x86recomp`: branch **`refrozen`**, HEAD **`7f88561`** (clean working tree)
  - ล่าสุดส่งออกเป็น patch แล้ว 2 ไฟล์:
    - `patches/x86recomp/0042-runtime-r36h-async-gles-thread-compact-ubo.patch` (Phase 8A)
    - `patches/x86recomp/0043-runtime-r36h-fast-dispatch-importscope-neon-tex.patch` (Phase 8B)
- **สิ่งที่เสร็จแล้วใน Phase 8:**
  - **Phase 8A (`gles_device.cpp`):**
    - Pipelined Async GLES Render Thread แบบ double-buffered (`kStagingSlots = 2`, uninitialized `PodVec<T>`, logical `TextureId`/`SamplerKey`, zero GL calls บน Main Thread, safe Render-Thread teardown)
    - Compact UBO แยก 3 ชุด: `Fast1VsUnlitUniforms` (368 B), `Fast1VsLitUniforms` (1,504 B), `Fast1FsModUniforms` (48 B) บน Mali-G31 `ubo_align == 16`
    - GLES 3.2 `FvfVao` (`glVertexAttribFormat`/`glBindVertexBuffer`), `RenderStateSnap` `memcmp` fast-skip, `active_tex_unit_` cache
    - Env toggles: `REFROZEN_GLES_SYNC=1`, `REFROZEN_GLES_AFFINITY=1` (ค่าเริ่มต้น `aff=0` ไม่ pin เพื่อเลี่ยง Core 0 IRQ jitter), `REFROZEN_GLES_LEGACY_VAO=1`
  - **Phase 8B (`librecomp_runtime` / `librecomp_opengl` / `librecomp_gfx` / `src/replaced.cpp`):**
    - `dispatch.cpp`: flat `g_primary` (`game.dll`) fast path + thunk fast path + cold `DispatchSlow`
    - `hle.cpp` & `stall.h`: bypass `ImportScope` และ `graphics_mu` เมื่อ `!stall::g_on && !s->graphics` พร้อม `__builtin_expect(g_on, 0)`
    - `gl/context.h` & `gl/context.cpp`: uninitialized `RawPodBuf<T>` + ARM64 NEON `ToArgb` (16 px/iter) + 256-entry LUT
    - `gles_device.cpp`: ARM64 NEON `PackPixelsInto` (ARGB→RGBA 16 px/iter, RGBA4/RGB5_A1/RGB565 8 px/iter)
    - `src/replaced.cpp` + `config/game.manifest`: แทนที่ 3 pure-integer Online-safe hotspots (`f_6F4C85E0`, `f_6F5318F0`, `f_6F78AA10`) และผ่าน shadow-verify (`REFROZEN_VERIFY_REPLACED=1`) 0 diff ทุกฟังก์ชัน
- **ผลวัดจริงบน R36H (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%):**
  - **Intro 3D Icecrown:** `17.2–18.0 ms` (**`55.6–58.1 FPS`**; เพิ่มจาก `32.6 FPS` ใน Phase 7)
  - **Steady Main Menu (3D + 6 UI buttons):** `19.3–20.8 ms` (**median `~50.2 FPS`**; เพิ่มจาก `25.2 FPS` ใน Phase 7, `err=0x0`, 0 pageflip errors, 0 crashes)
  - **Sync breakdown (แยกงบเวลา 2 คอร์ชัดเจน):**
    - **Core 0 (Game CPU + `gl::Context` + `Draw` staging):** `~19.1 ms` (รวม `st = 2.5 ms` จาก double copy `mapped_vertices_ → sl.verts`)
    - **Core 1 (GLES Render Thread `ExecuteSlot` + `eglSwapBuffers`):** `~18.3–19.4 ms` (`FlushPass gl = 8.4–9.1 ms` สำหรับ `54 batches` ≈ `165 µs/batch`, `swap = 9.6–9.7 ms`)
  - **Startup texture CPU upload (`tex`):** `72.9 ms → 29.3 ms` (`-60%`), boot `frame 3 gap = 3,525 ms`
  - **Memory:** `VmRSS = 282.9 MB`, `VmHWM = 282.9 MB`, `VmSwap = 0 KB`
  - **สถานะเครื่อง R36H (`ark@playos.local` / `172.20.10.4`):** deploy Phase 8 ครบแล้วใน `/roms/ports/refrozen/`, `playfe.service` ทำงานปกติ, governors คืนค่า `conservative dmc_ondemand simple_ondemand` แล้ว

### ทำไม Main Menu ยังติดที่ ~50 FPS (`19.3–20.8 ms`)?
เป้าหมาย 60 FPS คือ **`≤ 16.67 ms`** ทั้งบน Core 0 **และ** Core 1 พร้อมกัน ตอนนี้ทั้งสองฝั่งเกินงบอยู่ฝั่งละ **`~2.5–2.7 ms`**:
1. **Core 1 (`18.3–19.4 ms`):** `FlushPass` ยังมี `54 batches` (ส่วนใหญ่คือ UI buttons/fonts ที่ใช้คนละ texture ~15–20 ใบ ทำให้ batch แตก แม้ AABB จะไม่ทับกัน) และ VS ยังแกะสี `a_diff`/`a_spec` ด้วย bitwise shift/mask + `/ 255.0`
2. **Core 0 (`~19.1 ms`):** เกิด double copy vertex buffer (`gl::Context::DrawVertices` → `mapped_vertices_` → `GlesDevice::Draw` → `sl.verts`), `Compact<uint16_t>` ทำงานทุก draw call แม้ดัชนีจะเป็นลำดับตรงหรือ UI quad-6, และหลังจบ Phase 8 ฟังก์ชันร้อนใน runtime เปลี่ยน CFG จน PGO profile จาก Phase 7 ถูก Clang ทิ้ง (hash mismatch)

---

## 2. แผนงาน Phase 9 (แบ่ง 3 เฟสย่อยเรียงตาม ROI)

> **กฎเหล็ก (ห้ามละเมิด):** Pure Native `640×480`, Online-Ready 100% (ห้ามใส่ `-ffast-math` ใน `war3_lifted`, ฟังก์ชัน FP ที่ไม่ bit-exact ต้อง gate หลัง `REFROZEN_FAST_FP=1`), ห้ามใช้ UI caching / half-rate / resolution downscale เป็นค่าเริ่มต้น, และไม่ใช้ triple buffering (`kStagingSlots = 3`) เป็นค่าเริ่มต้นเพราะเพิ่ม input latency +1 เฟรมโดยไม่เพิ่ม avg FPS

### Phase 9A — Core 1: Multi-Texture UI Batching + HW Normalized Color (`gles_device.cpp`)
- **เป้าหมาย:** ลด `batches` จาก `54 → ~20–25`, กด `FlushPass gl` จาก `8.9 ms → ~5.0–5.5 ms`, ทำให้ **Core 1 (`rt`) ลงจาก `19.4 ms → ~14.5–15.5 ms` (ต่ำกว่างบ 60 FPS อย่างชัดเจน)**
- **ขอบเขตงาน (rebuild เฉพาะ `recomp_gfx` ใช้เวลา ~3 วิ!):**
  1. **Multi-Texture 4–8 Slot Batching ใน `kFast1UnlitVs` + `kFast1Mod*` fragment shaders (`gles_device.cpp:672–1190`):**
     - Mali-G31 รองรับ 16 texture units แต่ปัจจุบัน UI path ผูกแค่ `u_tex0` ทีละใบทำให้ 15–20 UI textures แตกเป็นหลายสิบ draw calls
     - ขยาย `fast1_unlit` (กลุ่ม UI / HUD / fonts ที่ใช้ `kFast1UnlitVs` + `kFast1Mod*`) ให้รองรับ 4 หรือ 8 sampler slots (`u_tex[0..3]` หรือ `u_tex[0..7]` — เลือกจำนวน slot ที่ไม่ทำให้ Mali-G31 fragment register spill และ `glUniform1iv` ต้นทุนต่ำ; แนะนำเริ่มที่ 4 หรือ 8 แล้ววัด A/B จริง)
     - ส่ง `tex_slot` ต่อ vertex แบบ zero-stride-bloat (เช่น pack ใน attribute/unused channel หรือ uint8 attribute ใหม่เฉพาะ batched vertex layout) แล้วใน fragment shader ใช้ branchless / small `if-else` ladder เลือก `texture(u_texN, v_uv0)` (ห้ามใช้ dynamic indexing บน `sampler2D[]` เพราะ GLSL ES 3.20 ไม่อนุญาต non-constant sampler array indexing!)
     - ขยาย cross-draw UI batcher ให้สามารถ merge draw calls ที่มี `RenderStateSnap` ตรงกันแต่ใช้คนละ `TextureId` เข้าใน batch เดียวกันได้ตราบใดที่จำนวน texture ไม่เกิน `kMaxBatchTex` และไม่ละเมิด Z-order (ตรวจ AABB overlap เมื่อสลับลำดับ หรือ merge ตามลำดับตรงแบบ order-preserving ซึ่งแทบไม่ต้อง reorder เลยเพราะทุก draw ใช้ shader/state เดียวกันแค่คนละ `tex_slot`!)
     - **จุดสำคัญมาก:** ถ้าทำแบบ **order-preserving multi-texture batching** (merge draw ติดกันที่ใช้คนละ texture เข้า batch เดียวโดยคงลำดับเดิม 100%) จะ **ไม่มีความเสี่ยงเรื่อง Z-order / alpha blending ผิดลำดับเลย** และรวม UI draws ติดกันได้ทันที!
     - เพิ่ม env fallback `REFROZEN_NO_MTEX_BATCH=1` สำหรับวัด A/B บน R36H
  2. **Hardware Normalized Color Attributes (`a_diff` / `a_spec`):**
     - ปัจจุบัน `kFast1LitVs` (`line 509`), `kFast1UnlitVs` (`line 695`), และ uber VS (`line 98`) รับ `layout(location = 4) in uint a_diff` แล้วเรียก `Color(a_diff)` ทำ bitwise shift/mask/divide-by-255 ใน shader ทุก vertex
     - เปลี่ยน `FvfVao` (`glVertexAttribFormat`) ให้ binding `a_diff` / `a_spec` เป็น `GL_UNSIGNED_BYTE` ขนาด 4 components, **`normalized = GL_TRUE`** (`in vec4 a_diff;`) ให้ฮาร์ดแวร์ vertex fetch ของ Mali-G31 แปลงเป็น `vec4 [0..1]` ให้ฟรี
     - **ข้อควรระวัง:** ตรวจ byte order ของสีใน `Mapped` / D3D-style packed color (`0xAARRGGBB` little-endian = bytes `[B, G, R, A]` vs `RGBA`) และ swizzle `.bgra` ใน shader ให้ตรงกับ `Color(uint)` เดิม 100% (เทียบ screenshot pixel-by-pixel กับ `phase8_main_menu.png`)
  3. **Verification & Export Patch:**
     - ทดสอบบน R36H พร้อม `REFROZEN_GLES_PROFILE=1` (เทียบ `REFROZEN_NO_MTEX_BATCH=1` vs default) + จับ screenshot ตรวจสี/ฟอนต์/transparency
     - Commit ใน `tools/x86recomp` แล้ว export `patches/x86recomp/0044-runtime-r36h-mtex-ui-batch-hw-color.patch`

---

### Phase 9B — Core 0: Zero-Copy `MapDraw` + `Compact` Fast-Paths + Gameplay/DotA Hotspots
- **เป้าหมาย:** กด **Core 0** บน Main Menu ลงจาก `~19.1 ms → ~14.5–15.5 ms` (ปลดล็อก **60 FPS** จริงเมื่อรวมกับ Phase 9A) และเร่ง **Gameplay / Campaign / DotA** บน R36H
- **ขอบเขตงาน:**
  1. **Zero-Copy `MapDraw` / Staging Fusion (`gles_device.cpp:3157` + `gl/context.cpp:2049`):**
     - ปัจจุบัน `gl::Context::DrawVertices` ขอ buffer จาก `MapDraw()` → เขียนลง `mapped_vertices_` → เรียก `DrawMapped()` → `Draw()` ทำ `memcpy` รอบสองจาก `mapped_vertices_` เข้า `StagingSlot::verts` (`st = 2.5 ms`)
     - ปรับ `MapDraw()` ให้จองพื้นที่ใน `StagingSlot` ปัจจุบันโดยตรง (คืน pointer ตรงเข้า `sl.verts` และ `sl.indices`) แล้ว `DrawMapped()` commit metadata (`DrawOp`) โดย **ไม่ต้อง `memcpy` vertex/index ซ้ำ** (fallback เฉพาะกรณีต้อง expand/convert topology เช่น triangle fan/quads ที่เปลี่ยนขนาด buffer)
     - ตรวจสอบกรณี batching / UV-or-pos transform bake ให้ทำ in-place หรือเขียนตรงเข้า staging slot เพื่อลด memory bandwidth บน DDR3L 1 GB
  2. **`Compact<uint16_t>` Fast-Paths (`gl/context.cpp:284–330, 1945–1970`):**
     - วิเคราะห์ pattern ของ `indices` ที่ WC3 ส่งเข้า `glDrawElements` (ผ่าน counter ชั่วคราว):
       - **Sequential fast-path:** เมื่อดัชนีเป็น `0, 1, 2, ..., nv-1` (หรือ contiguous range `[base, base+nv)`) ข้าม `remap_` table lookup และ `draw_seq_` build ทั้งหมด
       - **UI Quad-6 fast-path:** เมื่อ `count == 6` และ pattern เป็น `{0,1,2,0,2,3}` หรือ `{0,1,2,2,1,3}` (UI panels/glyphs) หรือ repeated quad-strip (`4*k + {0,1,2,0,2,3}`) — ใช้ fast-path แบบไม่ต้องแตะ `remap_` hash/epoch array
       - พิจารณา ARM64 NEON vertex gather ใน `DrawVertices` สำหรับ layout ที่พบบ่อยที่สุดของ WC3 (pos3f + norm3f + uv2f / pos3f + color + uv2f)
  3. **Live Gameplay / Campaign / DotA Profiling & `game.dll` Hotspot Replacements (`src/replaced.cpp`):**
     - ตอนนี้ profile ใน Phase 7–8 มาจากหน้า Main Menu เป็นหลัก ยังไม่ได้ profile ฉาก **Gameplay จริง (Campaign `Human01.w3m`, Skirmish, หรือ DotA 6.83)** ซึ่งมี unit skinning/animation, pathfinding, fog-of-war, minimap, และ particle effects หนักกว่า Main Menu
     - รัน Gameplay จริงบน R36H พร้อม `REFROZEN_GLES_PROFILE=1` และเก็บ CPU hotspots ของ Main Thread (ระวัง: ใช้ `gdb` sampling เฉพาะ Main Thread หรือ `REFROZEN_STALL` / lightweight PC sampler อย่าหยุด Render Thread นาน)
     - แกะ top 2–4 per-frame `game.dll` hotspots ด้วย Ghidra / `game/generated/war3/gen_*.cpp` แล้วแทนที่ใน `src/replaced.cpp` + `config/game.manifest`
     - **กฎสำคัญสำหรับ `src/replaced.cpp`:**
       - Pure integer / rendering-only / bit-exact math → เปิดเป็นค่าเริ่มต้นได้ (Online-Ready 100%)
       - Floating-point simulation ที่อาจต่าง 1 ULP → ต้อง gate หลัง `REFROZEN_FAST_FP=1` เท่านั้น
       - ทุกฟังก์ชันที่แทนที่ต้องมี shadow-verify (`REFROZEN_VERIFY_REPLACED=1`) ผ่าน 0 diff ก่อนเปิดใช้งาน
       - **ห้ามรัน `scripts/lift.sh` ทับ `game/generated/war3/` โดยตรง** (จะทำลาย incremental build 242 TUs!) → ให้ lift ลง temp dir แล้ว copy เฉพาะไฟล์ `gen_*.cpp` ที่ byte-different (ดูขั้นตอนใน `AGENTS_R36H.md` §5)
  4. **Verification & Export Patch:**
     - ทดสอบบน R36H ทั้ง Main Menu และ Gameplay/DotA + `REFROZEN_VERIFY_REPLACED=1`
     - Export `patches/x86recomp/0045-runtime-r36h-zerocopy-mapdraw-compact-fastpath.patch`

---

### Phase 9C — Fresh PGO Pass 1 / Pass 2 Re-Capture (`game/pgo/r36h.profdata`)
- **เป้าหมาย:** กู้คืน PGO layout & hot/cold function splitting ที่ Clang ทิ้งไปเพราะ CFG hash mismatch หลัง Phase 8–9 (`recomp::Dispatch`, `hle::CallThunk`, `gl::Context::DrawElements`/`DrawVertices`, `GlesDevice::Draw`/`ExecuteSlot`) + เพิ่ม coverage ของ Gameplay/DotA (`+1.5–2.5 ms` ทั้ง Core 0 และ Core 1)
- **ขั้นตอน (ดูข้อควรระวัง PGO Hygiene ใน `AGENTS_R36H.md` §6 และ `r36h-gles-perf` skill):**
  1. **Pass 1 Build (`REFROZEN_PGO_GENERATE=ON`):**
     - ตรวจสอบใน `CMakeLists.txt` (`lines 66–99`) ว่าใช้ `-DREFROZEN_PGO_GENERATE=ON` กับทั้ง `refrozen` และ `librecomp_*` (ถ้าแยก build dir ชั่วคราวเช่น `build/r36h-arm64-pgo-gen` จะไม่ไปทับ `build/r36h-arm64`!)
     - ตรวจว่ามี `__llvm_profile_write_file()` hooks ครบ (shutdown + frame counter) และ **ห้าม flush ซ้ำลง `%m` เดิมโดยไม่ `__llvm_profile_reset_counters()`**
  2. **Capture บน R36H:**
     - ตั้ง `LLVM_PROFILE_FILE=/tmp/refrozen_%m.profraw` (หรือ path บน `/roms/ports/refrozen/pgo/` ที่มีพื้นที่ว่าง)
     - เล่นจริงให้ครบทั้ง **Intro 3D + Main Menu + Campaign/Skirmish/DotA gameplay (combat + spell effects + minimap + HUD)** อย่างน้อย ~2–3 นาที เพื่อให้ profile แม่นยำทั้งเมนูและตอนเล่นจริง
     - ดึง `.profraw` กลับมาเครื่อง host แล้ว merge ด้วย `llvm-profdata-19 merge -output=game/pgo/r36h.profdata *.profraw` ใน Docker `refrozen-r36h-cross:latest`
  3. **Refresh Hot TU List & Pass 2 Build:**
     - อัปเดต `config/r36h_hot_tus.cmake` และ `config/r36h_hot_order.txt` จาก `game/pgo/r36h.profdata` ใหม่ (ตรวจ `llvm-profdata-19 show --topn=50`)
     - Rebuild Pass 2 (`-DREFROZEN_PGO_GENERATE=OFF -DREFROZEN_PGO_PROFILE=/mnt/d/r36h/wc3/refrozen/game/pgo/r36h.profdata`)
     - ยืนยันว่า **ไม่มี** warning `function control flow change detected (hash mismatch)` บน `Dispatch`, `CallThunk`, `DrawElements`, `DrawVertices`, `GlesDevice::Draw`, `ExecuteSlot`
  4. **Final Benchmark & Docs:**
     - วัดผลเปรียบเทียบ Phase 8 vs Phase 9A vs 9B vs 9C บน R36H (Main Menu + Intro 3D + Gameplay/DotA + `VmRSS`/`VmHWM`)
     - อัปเดต `R36H_KNOWLEDGE.md` และ `CHANGELOG.md` แล้ว commit locally บน branch `r36h`

---

## 3. คำสั่ง Build, Deploy & Verification Guardrails

### 3.1 Docker Cross-Compile (ต้อง mount exact host path เสมอ!)
```sh
# Rebuild เฉพาะ runtime/GLES (~3–8s, ไม่แตะ war3_lifted 242 TUs)
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -e PKG_CONFIG_LIBDIR="/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
  -v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen \
  -v "/mnt/d/Game:/mnt/d/Game:ro" \
  -w /mnt/d/r36h/wc3/refrozen \
  refrozen-r36h-cross:latest \
  ninja -C build/r36h-arm64 recomp_gfx recomp_opengl recomp_runtime

# Rebuild refrozen binary (เมื่อแก้ src/replaced.cpp หรือ PGO)
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -e PKG_CONFIG_LIBDIR="/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
  -v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen \
  -v "/mnt/d/Game:/mnt/d/Game:ro" \
  -w /mnt/d/r36h/wc3/refrozen \
  refrozen-r36h-cross:latest \
  ninja -C build/r36h-arm64 refrozen
```

### 3.2 Atomic Deploy ลง R36H (`exfat` บน `/roms/ports/refrozen/`)
- Host: `ark@playos.local` (หรือ IP ล่าสุดเช่น `172.20.10.4`), pass: `ark`
- ใช้ pattern `.new` → `chmod 755` → `mv -f` เสมอ (ห้ามเขียนทับไฟล์ที่อาจเปิดค้างอยู่)
- ไฟล์ที่ deploy:
  - `build/r36h-arm64/x86recomp/librecomp_gfx.so`
  - `build/r36h-arm64/x86recomp/librecomp_opengl.so`
  - `build/r36h-arm64/x86recomp/librecomp_runtime.so`
  - `build/r36h-arm64/refrozen` (เฉพาะเมื่อแก้ `src/` หรือ rebuild Pass 2)

### 3.3 SSH Runner Hygiene (สำคัญมาก!)
- **อย่าส่ง complex bash quoting ผ่าน `ssh "bash -c '...'"` หรือ `subprocess.list2cmdline`** — ให้เขียนไฟล์ `.sh` (Unix LF) แล้ว `scp` ไป `/tmp/run_test.sh` แล้วรัน `ssh ark@playos.local "bash /tmp/run_test.sh"`
- **Outer `trap cleanup EXIT` ต้องคืนค่าทุกอย่างเสมอ** (แม้โดน `timeout` หรือ `gdb` ขัดกลางคัน):
  1. `systemctl stop playfe.service` ก่อนรัน
  2. รัน `./refrozen` (พร้อม `REFROZEN_GLES_PROFILE=1` / `REFROZEN_VERIFY_REPLACED=1` ตามเคส)
  3. ใน `cleanup`: คืน governor (`conservative` สำหรับ CPU, `dmc_ondemand` สำหรับ DMC, `simple_ondemand` สำหรับ `ff400000.gpu`) + `systemctl start playfe.service` + ตรวจยืนยัน `GOVS` และ `PLAYFE=active`
- วัด `VmRSS`/`VmHWM`/`VmSwap` จาก `/proc/<pid>/status` ของ `./refrozen` โดยตรง (ไม่ใช่ของ `timeout`)

### 3.4 กฎ Git & Security
- Commit ทีละ logical change (Conventional Commits, single-line, ไม่มี co-author trailer), **commit locally เท่านั้น ห้าม push/amend โดยไม่ได้รับอนุญาต**
- หากเครื่องแจ้ง `Author identity unknown` ให้ส่ง `-c user.name="assajree" -c user.email="39676282+assajree@users.noreply.github.com"`
- ห้าม commit `game/`, `tools/`, `build/`, `*.w3x`, `*.w3m`, `*.profraw`, `*.profdata`, หรือไฟล์เกมใดๆ

---

## 4. Starter Prompt สำหรับเปิด Session ใหม่ (Copy-Paste ได้ทันที)

```text
อ่าน AGENTS_R36H.md, R36H_KNOWLEDGE.md (ช่วง Phase 7–8), HANDOFF_PHASE9.md และใช้ skill r36h-gles-perf แล้วเริ่มวางแผนและลงมือทำ Phase 9A (Multi-Texture UI Batching + Hardware Normalized Color Attributes ใน gles_device.cpp) เพื่อกด Core 1 FlushPass จาก 19.4 ms ลงต่ำกว่า 16.67 ms แล้วต่อไป Phase 9B (Zero-Copy MapDraw + Compact fast-paths + Gameplay/DotA profiling & replaced.cpp) และ Phase 9C (Fresh PGO Pass 1/2 re-capture) ตามลำดับบน R36H (640x480 native, Pure Optimization, Online-Ready 100%)

ก่อนแก้ไขโค้ดให้ตรวจสอบ gles_device.cpp ช่วง kFast1UnlitVs / kFast1Mod* / FvfVao / UI batcher แล้วเสนอรายละเอียดดีไซน์สั้นๆ ของ Phase 9A ให้ยืนยันก่อนลงมือแก้ครับ
```
