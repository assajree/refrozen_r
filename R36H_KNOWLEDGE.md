# R36H_KNOWLEDGE.md — Consolidated R36H Platform Knowledge for `reFrozen`

Verified hardware, OS, binary, gamepad, TUI, and comparative benchmark facts gathered from `/mnt/d/r36h/sims1`, `/mnt/d/r36h/nfsu2`, `/mnt/d/r36h/tools`, `/mnt/d/r36h/wc3/open-realm`, and live testing on **R36H (`playos.local`)**.

---

## 1. Target Hardware & OS Baseline (Verified Live on `playos.local`)

| Component | Verified Value |
| :--- | :--- |
| **Model** | R36H (`HL-R36H-V20`) / R36S |
| **SoC** | Rockchip RK3326 (Quad-Core ARM Cortex-A35 @ 1.3 GHz, `aarch64`) |
| **GPU / Driver** | ARM **Mali-G31 MP2** — **`OpenGL ES 3.2 v1.r13p0-01rel0`**, **GLSL ES 3.20**, **NO Vulkan** |
| **RAM** | **1 GB DDR3L** (~700–800 MB usable after OS; keep resident game RSS `< 550 MB`) |
| **Display** | 3.5" IPS, **`640×480`** (exact 4:3, 60 Hz KMSDRM native mode) |
| **OS / Kernel** | **playOS** (Debian 13.7 Trixie `arm64`, **GLIBC `2.41`**, Linux Kernel `4.4.189`) |
| **Storage (`/roms`)** | **`exfat`** (no symlinks; case-insensitive filename lookups; ~5.8 GB free) |
| **SDL2 on Device** | **`SDL 2.32.10`**, video driver **`"KMSDRM"`**, audio driver **`"alsa"`** (avoids PulseAudio symlink errors) |
| **Frontend** | `playfe` (`/roms/ports/<Stem>.sh` + `/roms/ports/images/<Stem>-thumb.png` `512×512`) |
| **SSH / mDNS** | `ark@playos.local` (fallback dArkOS: `ark@svvv.local`), port `22`, pass `ark`, `sudo` |

> **Critical Graphics Constraint for `reFrozen`:**
> `reFrozen` Linux alpha (`reference/LINUX.md`) uses **`SDL_GPU` on Vulkan** (software `lavapipe` on Ubuntu 26.04 x86-64 VM; `arm64 Linux` untested). Because **Mali-G31 on R36H has NO Vulkan**, Phase 0 must evaluate whether `Game.dll`'s native OpenGL path (`recomp_opengl` / `-opengl`) can target **GLES 3.2** directly instead of implementing a full `SDL_GPU → GLES3` layer.

---

## 2. Inspected Warcraft III Source Data (`/mnt/d/Game/Warcraft III`, Read-Only)

* **Version**: *Warcraft III: The Frozen Throne* **Patch 1.26a** (`Warcraft3TFT_126a_English.exe` present; exact version targeted by `reFrozen`).
* **Total Size**: **`1,125.03 MiB`** (`13` `.mpq` files = `1,013.72 MiB`).
* **Case-Sensitivity Note**: Base archive is lowercase **`war3.mpq`** (while `War3x.mpq`, `War3xlocal.mpq`, `War3Patch.mpq` are capitalized).
* **Core PE32 Binaries**:

| File | Size | `.text` | ImageBase | SHA-256 (prefix) | Imports / Notes |
| :--- | ---: | ---: | :--- | :--- | :--- |
| `War3.exe` | `471,040 B` | `0.33 MiB` | `0x00400000` | `28173101fcbeb4cd...` | Launcher / entry (`0x00003606`) |
| `Game.dll` | `12,042,240 B` | **`8.42 MiB`** | `0x6f000000` | `6d21bd9a0f9fbc84...` | Core engine (`~3.5×` larger `.text` than `Sims.exe`'s `2.39 MiB`); imports **`OPENGL32.dll`**, loads `d3d8.dll` dynamically |
| `Storm.dll` | `339,968 B` | `0.25 MiB` | `0x15000000` | `eecc42b05a91413d...` | MPQ / utility |
| `Mss32.dll` | `347,648 B` | `0.22 MiB` | `0x21100000` | `1f9a83f42de0e789...` | Miles Sound System |
| `ijl15.dll` | `372,736 B` | `0.30 MiB` | `0x60000000` | `334aa12f7dee453d...` | Intel JPEG Library |

### RAM Budget Comparison vs `sims1` (Static Recomp Reference)
* **`sims1` (`Sims.exe`, `.text = 2.39 MiB`)**: Lifted `wasm2c` `.so` = `42 MiB` (`mmap` demand-paged), live R36H RSS = `220 – 275 MiB`, up to `44–58 FPS` live play (`14–26 FPS` dense pan).
* **`refrozen` (`Game.dll`, `.text = 8.42 MiB`) [VERIFIED M1]**: Built `aarch64` Cortex-A35 Release exe = `119 MB` (`.text` **`110.7 MiB`** demand-paged by Linux, `.data` `1.45 MiB`, `.bss` `1.9 KiB`), total bundle incl. `libSDL3.so.0` + `librecomp_*.so` = `123 MB`, max symbol `GLIBC_2.38`.

---

## 3. Gamepad & Input Findings (`GO-Super Gamepad`, `484b:1100`)

### Observed `/proc/bus/input/devices`
```text
Vendor=0000 Product=0000  Name="rk8xx_pwrkey"                  Handlers=kbd event0 dmcfreq
Vendor=0000 Product=0000  Name="rockchip,rk817-codec Headphones" Handlers=event1
Vendor=484b Product=1100  Name="GO-Super Gamepad"              Handlers=js0 event2 dmcfreq
Vendor=0001 Product=0001  Name="odroidgo3-keys"                Handlers=kbd event3 dmcfreq
```

### Verified SDL2 Mapping String for `playOS`
```text
1900bb3e4b4800000011000000010000,GO-Super Gamepad,a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,dpup:b8,dpdown:b9,dpleft:b10,dpright:b11,back:b12,start:b13,leftstick:b14,rightstick:b15,leftx:a0,lefty:a1,rightx:a2,righty:a3,platform:Linux,
```
* **Important:** SDL2's default mapping on `playOS` **omits `back`, `start`, `leftstick`, and `rightstick`**. Without exporting `SDL_GAMECONTROLLERCONFIG`, `Select + Start` quit will not work.
* **Verified Hardware Quirk:** On this R36H unit, pressing **Volume Up (`Vol+`)** fires **`b15`** (`rightstick`).
* **Controller UX expectation on R36H (`sims1`, `open-realm-r`)**: Left Stick = smooth mouse cursor (even during gameplay/cutscenes), Right Stick = camera pan, `B`/`A` = Left/Right Click (respecting `playfe.cfg` `swap_ab`), `Select + Start` = clean exit.

---

## 4. R36H TUI Config Tool Standards (`tools/`, `NFSU2_Settings.sh`, `Sims_Config.sh`, `WC3_Config.sh`)
* **Engine**: Native Linux `dialog` on `/dev/tty1` + `gptokeyb` (do **not** use deprecated `fb0_mirror`).
* **Cleanup**: Always run `pkill -9 -f "gptokeyb"` + `killall -9 gptokeyb` before start and inside `trap cleanup EXIT INT TERM HUP`.
* **Dynamic A/B**: Read `/home/ark/.config/playfe/playfe.cfg` (`swap_ab`) first, then ArkOS/ES (`InvertButtons` / `/var/cache/Switch_AB`).
* **Menus**: Use `dialog --menu --default-item` (never `--radiolist`). Main Menu = 2 buttons (`<Select>`, `<Exit>`), Sub-menu = 3 buttons (`<Select>`, `<Back>`, `<Exit>`). Pure ASCII English + Unix LF.
* **No Frontend Restart**: Never run `systemctl restart playfe.service` from inside a menu-launched `.sh` script.

---

## 5. Reference Baseline: `corepunch/open-realm` (`open-realm-r`) on R36H (2026-12-24)

Tested with the exact same `/mnt/d/Game/Warcraft III` (1.26a) on `playos.local` (`640×480@60`, `Mali-G31 GLES 3.2`):
* **Main Menu**: `41.6 – 52.4 FPS` (`107 – 116 MiB` RAM)
* **Skirmish (normal map)**: `21.3 – 23.6 FPS` (`prep=0.3 ms`, `render=40.0 ms`, `~527.5 MiB` RAM)
* **Campaign `Human01.w3m` (`default` gfx)**: `15.0 – 16.4 FPS` (`render=42–44 ms`, `~438.9 MiB` RAM)
* **Campaign `Prologue01.w3m`**: `5.4 → 9.3 FPS` (`+72%` after optimizing `G_UpdateClientSelections` `16×` and distant static-prop fast-skip; `~453 MiB` RAM)
* **Why `reFrozen` is being evaluated**: `open-realm` (Alpha rewrite) showed blank cinematic subtitle bars (`ui_state=2`, `uiflags=0xfffffffb`) and Hero/soldier pathfinding collisions in both `Prologue01.w3m` and `Human01.w3m` on Patch 1.26a.

---

## 6. Reusable Assets Already Built in Companion Repos
* **512×512 Cover Art**: `/mnt/d/r36h/wc3/open-realm/ports/images/wc3-thumb.png` and `WC3_Config-thumb.png`
* **Thai Fonts**: `/mnt/d/r36h/wc3/open-realm/ports/fonts/NotoLoopedThai-{Regular,Bold}.ttf`
* **TUI Reference**: `/mnt/d/r36h/wc3/open-realm/ports/WC3_Config.sh`, `/mnt/d/r36h/sims1/ports/Sims_Config.sh`
* **SSH Test Runner Pattern**: `/mnt/d/r36h/wc3/open-realm/scripts/r36h_run_map.py` (`stop playfe` → `run` → `trap` `start playfe`)
* **Host PC Tooling**: Linux Mint `x86_64`, Docker available (`sims1-r36h-aarch64-build:latest`, `open-realm-r36h-aarch64-build:latest`, `ubuntu:22.04`); `sshpass` is **not** installed (use Python `pty` + `ssh`).

---

## 7. Verified M0–M1 Cross-Compile, SDL3 & Mali-G31 Quirks (2026-12-24)

* **GLIBC Mismatch:** `ubuntu:26.04` ships `GLIBC 2.43`, which is newer than `playOS` Debian 13.7 (`GLIBC 2.41`). Build host `recomp_lift` on `ubuntu:26.04` + LLVM 22 if re-lifting, but **always cross-compile `aarch64` targets using `debian:trixie` multiarch** (`refrozen-r36h-cross:latest`, zero QEMU).
* **SDL3 Cross-Compile (`3.2.30`):** `SDL 3.2.10` fails to link (`undefined reference to SDL_VIRTUAL_JoystickDriver`) when `SDL_VIRTUAL_JOYSTICK=OFF`. Use **`SDL 3.2.30`** with `-DSDL_UNIX_CONSOLE_BUILD=ON -DSDL_RENDER_GPU=OFF -DSDL_VIRTUAL_JOYSTICK=ON -DSDL_KMSDRM_SHARED=OFF -DSDL_ALSA_SHARED=OFF` and `PKG_CONFIG_LIBDIR=/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig`.
* **Mali-G31 GBM Shim (`src/r36h_gbm_shim.c`):** On `playOS`, `libgbm.so.1 -> libMali.so` (`libmali-bifrost-g31-rxp0-gbm.so`) lacks 5 multi-plane query symbols SDL3 KMSDRM imports (`gbm_bo_get_plane_count`, `gbm_bo_get_offset`, `gbm_bo_get_modifier`, `gbm_bo_get_handle_for_plane`, `gbm_bo_get_stride_for_plane`). Preload `/roms/ports/refrozen/libmali_gbm_shim.so` via `LD_PRELOAD`.
* **`/roms` (`exfat`) Rules:** Symlinks are rejected (`Operation not permitted`) — copy `libSDL3.so.0.2.30` as a regular file named `libSDL3.so.0`. Filename lookups are case-insensitive (`war3.exe`/`game.dll` resolve automatically).
* **CMake Cross-Compile Flags:** Pass `--target=aarch64-linux-gnu` and `-fuse-ld=lld` explicitly in `CMAKE_{C,CXX}_FLAGS` and `CMAKE_{EXE,SHARED}_LINKER_FLAGS`, and pass `PKG_CONFIG_LIBDIR` as a container env var (ensures `FFmpeg` `libavformat`/`libavcodec` are found).
* **ARMv8.0-A LSE Verification:** `-mcpu=cortex-a35` emits 3 runtime-dispatched outline atomic helpers (`__aarch64_cas4/cas8/swp4_acq_rel`) guarded by `cbz w16` — always inspect `-B1 -A1` context lines before flagging `casal`/`swpal`/`ldaddal` as unsafe.
* **`msvcr80.dll` Reuse:** `/mnt/d/Game/Need for Speed ProStreet/msvcr80.dll` differs in SHA-1 (`26cde11e...`) only due to its trailing Authenticode signature (`0x99000`, 5,384 B); all 7/7 checked VAs (`_inp`/`_inpw`/`_inpd`/`_outp`/`_outpw`/`_outpd`, `startup` `0x7813AC0A`) match byte-for-byte.
* **Host Disk Hygiene:** Keep build trees (`build/r36h-arm64`) on `/mnt/d` (`172 GB` free), and **never** move Docker `data-root` (`/var/lib/docker`) directly onto NTFS `/mnt/d`.

---

## 8. Verified M2–M3 Mali-G31 GLES 3.2, Clocks & Runtime Findings (2026-12-24)

* **Mali-G31 `v1.r13p0` GLES 3.2 Caps (Verified Live):**
  * `max_vs_ssbo=0` (**cannot use SSBO in vertex shader** — use VAO `GL_ARRAY_BUFFER` attributes; 14 slots fit within GLES 3.2's guaranteed `>= 16`).
  * `clip_ext=0` (no `GL_EXT_clip_cull_distance` — use `o_clip[8]` varying + fragment `discard` fallback).
  * `s3tc=0 dxt1=0` (no hardware BC1/BC2/BC3 — use software DXT1/3/5 decoder).
  * `aniso=0` (gate `GL_TEXTURE_MAX_ANISOTROPY_EXT` behind extension check).
  * `max_tex=8192`.
* **GLSL ES 3.20 Precision Syntax:** `mediump vec4(...)` / `mediump float(...)` constructor syntax fails to compile on Mali-G31 `r13p0`; declare `precision mediump float;` and use plain `vec4(...)` / `float(...)`.
* **TBDR Streaming & Early-Z Wins:**
  * Per-draw `glBufferSubData` / `glBufferData` stalled Mali-G31 (`~15 ms/draw`, `2,021 ms` for 135 draws). Switching to ring-buffered UBOs/VBOs with `GL_MAP_UNSYNCHRONIZED_BIT` dropped draw submission **~56×** (`2,021 → 36 ms`).
  * Splitting out a `discard`-free 1-stage fragment shader (`fast1_opaque_prog_`) preserves Mali-G31 Early-Z / Forward Pixel Kill (`swap` dropped `198 ms → 47 ms` at `640×480`, `29–37 ms` at max clocks).
  * `REFROZEN_GLES_TEX16=1` (`GL_RGBA4`/`GL_RGB5_A1`/`GL_RGB565`) reduced peak menu `VmRSS` by ~13 MB (`299 → 286 MB` @ `800×600`, `273.5 MB` @ `640×480`).
* **R36H Default vs. Performance Clocks (`playos.local`):**
  * Default: `cpu=conservative (1.296 GHz)`, `dmc=dmc_ondemand (528/786 MHz)`, `ff400000.gpu=simple_ondemand (400/520 MHz)`.
  * Locked `performance` (`1.296 GHz / 786 MHz / 520 MHz`): menu FPS rose `5.7–6.7 → 6.9–8.2 FPS` (`draw 34.6 → 26.0 ms`, `swap 45.6 → 37.2 ms`).
  * Note: `perf` is not installed on `playos.local`.
* **`reFrozen` Runtime Details:**
  * CLI uses `--game <install dir>` (not positional argument).
  * On `exfat` (`/roms`), create a `tmpfs` symlink view (`/tmp/refrozen-game`) with lowercase symlinks (`war3.exe`, `game.dll`, `War3xLocal.mpq`) + `msvcr80.dll` so `/roms/ports/openwarcraft3/gamedata/` stays untouched.
  * `DisplayModeSizes()` in `user32_window.cpp` clamps minimum desktop size to `1024×768` unless guarded by `#ifdef RECOMP_GFX_GLES_ONLY`, which otherwise forces WC3 into `800×600` instead of native `640×480`.
  * Current remaining bottleneck at `640×480` max clocks (`gap=138.6 ms`): **CPU (`game.dll` + `librecomp_opengl.so`) `~74.7 ms` (54%)**, GPU `swap` `37.2 ms` (27%), GLES `draw` `26.7 ms` (19%).

---

## 9. Verified GL/GLES Optimization & CPU Ceiling Findings on R36H (2026-12-24)

* **SDL3 KMSDRM `pageflip: -22` (`-EINVAL`)**: On RK3326 Linux Kernel `4.4.189`, `SDL_GL_SetSwapInterval(0)` requests `DRM_MODE_PAGE_FLIP_ASYNC`, which the kernel rejects every frame with `ERROR: Could not queue pageflip: -22`. Furthermore, `SDL_GetCurrentVideoDriver()` returns lowercase **`"kmsdrm"`** (must compare with `SDL_strcasecmp`). Keeping swap interval `1` on KMSDRM eliminates the error 100%.
* **Mali-G31 `v1.r13p0` `glBufferSubData` Re-confirmation**: A/B testing `REFROZEN_GLES_SUBDATA=1` confirmed `glBufferSubData` on `GL_STREAM_DRAW` drops performance ~100× (`7 FPS → 0.7 FPS`, `vb = 934 ms`); keep `glMapBufferRange(GL_MAP_WRITE_BIT | GL_MAP_UNSYNCHRONIZED_BIT)`.
* **On-Device Profiling Tools**: `perf` is not installed on `playOS`; **`gdb`** and **`strace`** are available (`/usr/bin/gdb`). Use `sudo -n gdb -n -batch -ex "set pagination off" -ex "bt 8" -p $RPID` for low-overhead CPU hotspot sampling.
* **`reFrozen` Post-Tuning Main Menu & CPU Ceiling (`performance` governor, `1.296/786/520 MHz`, `err=0x0`, 0 pageflip errors)**:
  * Native `640×480` (`REFROZEN_GLES_TEX16=1`): **`7.0–7.6 FPS`** (`gap=130–151 ms`, `gl_tot=29.0 ms`, `gles draw=23.4 ms`, `swap=36.5 ms`, `Peak VmRSS=273.5 MB`).
  * `REFROZEN_RENDER_SCALE=0.75` (`480×360` FBO → `640×480` upscale): **`7.6–8.0 FPS`** (`gap=123.8 ms`, `gl_tot=30.8 ms`, `swap=25.7 ms`, `Peak VmRSS=271.4 MB`).
  * **Lifted `game.dll` CPU alone** (outside `librecomp_opengl`, `gles_device`, and `swap`) takes **`~63.6–76.3 ms/frame`** (hard ceiling `~14–15 FPS` regardless of GL/GLES tuning). Primary hotspots sampled via `gdb`: `f_6F4F2CB0` (`game.dll` x87 FPU math via `x87::run`), `f_6F533BB0` (`game.dll` OpenGL submit/vertex prep), `recomp::sse::Arith` (`librecomp_x87.so` from `msvcr80.dll` `f_7818E63E`), and `Mss32.dll` audio thread (`25.4%` CPU).
