# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ M2

อัปเดตล่าสุด: 2026-12-24 (จบ M0 และ M1 พร้อมหลักฐานยืนยันบน R36H จริงแล้ว)

## 1. สถานะปัจจุบัน (VERIFIED)
- **M0 (เตรียมระบบ & Lift):** **DONE**
  - `tools/x86recomp` cloned และ apply patches (`4bc3de9`) + แก้สำหรับ `RECOMP_GFX_GLES_ONLY`
  - Staging dir (read-only symlinks, git-ignored): `game/native-install/` ชี้ไป `/mnt/d/Game/Warcraft III` (ห้ามแก้ไขโฟลเดอร์ต้นฉบับ!)
  - แก้ case-sensitivity symlinks: `war3.exe`, `game.dll`, `War3xLocal.mpq`
  - `msvcr80.dll`: symlink จาก `/mnt/d/Game/Need for Speed ProStreet/msvcr80.dll` (ยืนยัน 7/7 addresses ตรง byte-level กับ `config/unreachable.tsv` และ `config/symbols/msvcr80/functions.tsv`; SHA-1 ต่างเพราะมี Authenticode signature 5,384 B ท้ายไฟล์ที่ `0x99000`)
  - Lift output (`game/generated/war3/`, `242` files, `346 MB`):
    - `94,560` functions, `2,827,564` instructions, `1,056` jump tables (`14` recovered, `11` completed)
    - `validate_lift.py`: **`unimplemented sites: 0 reachable`**, `744` ใน 10 documented-unreachable functions
- **M1 (Cross-compile `aarch64` & Live Boot Probe บน R36H):** **DONE**
  - Docker image ที่เก็บไว้: **`refrozen-r36h-cross:latest`** (`debian:trixie` multiarch `amd64`+`arm64`, zero QEMU, `GLIBC 2.41` ตรงรุ่นกับ R36H, Clang `19.1.7`, cross-compiled **`SDL 3.2.30`** `KMSDRM`/`EGL`/`GLESv2`/`ALSA` `-mcpu=cortex-a35 -O2`, FFmpeg `libavformat 61.7` / `libavcodec 61.19` / `libavutil 59.39` / `libswscale 8.3`)
  - ลบ `refrozen-lifter:latest`, `ubuntu:26.04`, และ `immich:v2` เก่าออกแล้ว → `/` ว่าง `7.0 GB` (`/mnt/d` ว่าง `172 GB`)
  - Build tree: `build/r36h-arm64/` (on `/mnt/d` — **ห้ามย้าย Docker data-root ไป `/mnt/d` ที่เป็น NTFS**)
  - Bundle: `build/r36h-arm64/bundle/` (`123 MB`: `refrozen` `119 MB` [`.text` `110.7 MiB`, `.data` `1.45 MiB`, `.bss` `1.9 KiB`], `librecomp_*.so`, `libSDL3.so.0`, `libmali_gbm_shim.so`)
  - Binary checks:
    - Max `GLIBC` symbol: **`GLIBC_2.38`** (≤ `playOS` `2.41`)
    - ARMv8.0-A Cortex-A35 safe: LSE 3 จุดเป็น outline atomics (`cbz w16` เช็ค `__aarch64_have_lse_atomics` ก่อนเสมอ)
  - Live R36H (`ark@playos.local`, pass `ark`, Debian `13.7` `trixie`, Kernel `4.4.189`, RAM `895 MiB` / avail `751 MiB` / swap `511 MiB`, `vm.overcommit_memory=0`, `/roms`เป็น **`exfat`** ว่าง `5.8 GB`):
    - Deployed ลง `/roms/ports/refrozen/` (รวม `libSDL3.so.0` เป็นไฟล์จริงเพราะ `exfat` ไม่รองรับ symlink + `libmali_gbm_shim.so` + `msvcr80.dll`)
    - **Game data บน R36H:** `/roms/ports/openwarcraft3/gamedata/` มีไฟล์ WC3 1.26a ครบอยู่แล้ว (`exfat` case-insensitive) — **ห้ามทิ้งไฟล์แปลกปลอมไว้ในนั้น**
    - **ผลรันจริง (`/roms/ports/refrozen/m1_probe.log`):**
      ```text
      gles: GL_VENDOR=ARM
      gles: GL_RENDERER=Mali-G31
      gles: GL_VERSION=OpenGL ES 3.2 v1.r13p0-01rel0.8747d14aec16ec21ac2b2da252c4ec5f
      gles: GL_SHADING_LANGUAGE_VERSION=OpenGL ES GLSL ES 3.20
      ERROR: Could not queue pageflip: -22
      warning: winmm: wave output 44100 Hz, 2 ch, 16 bit on SDL driver 'alsa'
      FATAL: SIGSEGV: host fault at 0x8 (recomp::gl::Context::DrawVertices)
      ```
    - สาเหตุ `SIGSEGV at 0x8`: M1 skeleton `gles_device.cpp` คืน `{nullptr, nullptr}` จาก `MapDraw()`

## 2. ไฟล์สำคัญที่แก้ไข/สร้างไว้
- `docker/Dockerfile.r36h-cross` — Docker cross-compile image (`refrozen-r36h-cross:latest`)
- `src/r36h_gbm_shim.c` — Single-plane GBM shim (5 ฟังก์ชันที่ `libMali.so` ไม่มี: `gbm_bo_get_plane_count`, `gbm_bo_get_offset`, `gbm_bo_get_modifier`, `gbm_bo_get_handle_for_plane`, `gbm_bo_get_stride_for_plane`)
- `tools/x86recomp/CMakeLists.txt` — เพิ่ม `RECOMP_GFX_GLES_ONLY`, ข้าม `lifter`/`hlslc`/`tests` เมื่อ `CMAKE_CROSSCOMPILING`, make `recomp_dbghelp` optional
- `tools/x86recomp/src/runtime/gfx/device.h` & `device.cpp` — เพิ่ม `Backend::Gles` / `CreateGlesDevice`
- `tools/x86recomp/src/runtime/hle/present.cpp` — เพิ่ม `Backend::Gles` (`SDL_WINDOW_OPENGL`, default เมื่อ `RECOMP_GFX_GLES_ONLY`)
- `tools/x86recomp/src/runtime/gfx/gles_device.cpp` — M1 skeleton (พร้อมขยายเป็น Full GLES 3.20 backend ใน M2)

## 3. แผนงาน M2 (เริ่มทำได้ทันที!)
**ข้อดี:** แก้ `tools/x86recomp/src/runtime/gfx/gles_device.cpp` แล้ว rebuild เฉพาะ **`librecomp_gfx.so`** ใช้เวลาแค่ **~3 วินาที** (ไม่ต้อง recompile `war3_lifted`!)

### รายการงาน M2
1. อ่าน `tools/x86recomp/src/runtime/gfx/gpu_device.cpp` และ `tools/x86recomp/src/runtime/gfx/shaders/ff.vert` (252 บรรทัด) + `ff.frag` (150 บรรทัด) เพื่อเทียบ uniform struct layout (`VsUniforms` / `FsUniforms`) และ semantics ให้ตรง 100%
2. Implement **`gles_device.cpp`** เต็มรูปแบบบน `#version 320 es` (GLSL ES 3.20):
   - Vertex uber-shader (`std140` UBO + `std430` SSBO, แปลง Z range `[0,1]` → `[-1,1]` หรือใช้ clip transform, handle `gl_ClipDistance[8]` fallback ด้วย `v_clip[8]` varying หาก Mali-G31 ไม่มี `GL_EXT_clip_cull_distance`)
   - Fragment uber-shader (8-stage `texenv` cascade, alpha test, vertex/table/range fog, flat shading, specular add)
   - Texture management (`CreateTexture`/`UpdateTexture`/`DestroyTexture`/`CreateCubeTexture`/`UpdateCubeTexture`/`FillTexture`) + **env flag `REFROZEN_GLES_TEX16=1`** สำหรับ re-pack texture 16-bit (`GL_RGBA4`/`GL_RGB5_A1`/`GL_RGB565`) ลด RAM บน DDR3L 1 GB
   - Dynamic draw buffer (`MapDraw` / `DrawMapped` / `Draw`) — แก้ `SIGSEGV at 0x8`!
   - Render states (blend, depth, stencil, cull, scissor, color write mask, polygon offset)
   - `Clear`, `Blit`, `BlitBlend`, `ReadBack` / `StartReadBack` / `FinishReadBack`, `Present` (`FitRect` ลง `640×480` fullscreen เพื่อแก้ `ERROR: Could not queue pageflip: -22`)
3. Rebuild เฉพาะ `recomp_gfx` และ deploy เฉพาะ `librecomp_gfx.so` ลง `/roms/ports/refrozen/` แบบ atomic replace (`.new` → `chmod 755` → `mv -f`)
4. รันทดสอบบน R36H (`stop playfe` → run → `trap` `start playfe`, เก็บ **`VmRSS`/`VmPeak` ของ `./refrozen` โดยตรง** ไม่ใช่ `timeout`, และตรวจ FPS/ภาพเมนู WC3 1.26a)

## 4. คำสั่ง Rebuild & Deploy ด่วน (M2)
```sh
# Rebuild only librecomp_gfx.so (~3s)
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -e PKG_CONFIG_LIBDIR="/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
  -v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen \
  -v "/mnt/d/Game:/mnt/d/Game:ro" \
  -w /mnt/d/r36h/wc3/refrozen \
  refrozen-r36h-cross:latest \
  ninja -C build/r36h-arm64 recomp_gfx
```
Deploy: `scp build/r36h-arm64/x86recomp/librecomp_gfx.so ark@playos.local:/roms/ports/refrozen/librecomp_gfx.so.new` → `chmod 755` → `mv -f`.

## 5. ข้อควรจำสำหรับ session ใหม่
- สื่อสารเป็น **ภาษาไทยเสมอ** (โค้ด, comments, commit, `.sh` ใช้ภาษาอังกฤษ)
- ห้ามแก้ `/mnt/d/Game/Warcraft III` และห้าม commit ไฟล์เกม/generated code/binaries
- ห้ามรัน `find` แบบไม่จำกัดขอบเขตบน `/mnt/d/r36h/`
- บน R36H: ใช้ `stop playfe` → run → `trap` `start playfe` (ห้าม restart `playfe` จากใน menu-launched `.sh`!)
- Gamepad M3 (ถัดจาก M2): ต้องเขียน SDL3 Gamepad → Virtual Mouse/Keyboard bridge ใน `recomp_runtime` และ **ห้ามผูกปุ่มสำคัญกับ `b15` (`rightstick` / `Vol+`)**
