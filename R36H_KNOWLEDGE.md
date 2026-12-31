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
* **Verified R3 vs. Volume Up Separation (2026-12-29, Live `evdev` + `SDL3` + `reFrozen`):** Earlier `open-realm` notes suspected `Vol+` triggered `b15` (`rightstick`), but synchronized raw `evdev` + `libSDL3.so.0` + in-game testing on this R36H unit (`playOS`) proved they are **100% separate**: `Vol+` / `Vol-` fire only `event3: odroidgo3-keys` (`KEY_VOLUMEUP=115` / `KEY_VOLUMEDOWN=114`, **0 SDL3 events**), while `R3` fires only `event2: GO-Super Gamepad` (`BTN_TRIGGER_HAPPY4=707` → SDL3 `b15` / `rightstick`) and `L3` fires `BTN_TRIGGER_HAPPY3=706` (`b14` / `leftstick`). Standalone `R3` is safe to bind (`rts.cfg`: `box_select_all`, `moba.cfg`: `key:H`).
* **FPS OSD Toggle Convention:** **`Select + R3`** chord (edge-triggered) and **`F12`** keyboard fallback (unused by Warcraft III).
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

---

## 10. Verified R36H OSD, Config, Cross-Build & Deploy Notes (2026-12-25)

* **FPS/Draw-Call OSD & Config Convention:**
  * User preference: **`Select + R3`** chord (edge-triggered) and **`F12`** keyboard fallback toggle the top-left GLES 5×7 bitmap OSD (`<fps> FPS  <draws>-><batches>`).
  * Port config lives at `/roms/ports/refrozen/refrozen.cfg` (template: `ports/refrozen.cfg`, default `fps_osd=1`). `ports/Refrozen.sh` reads `fps_osd` into `REFROZEN_FPS_OSD`; in-game toggles are **session-only** and do not overwrite `refrozen.cfg`.
* **Docker Cross-Build Mount Path:** `build/r36h-arm64/CMakeFiles/VerifyGlobs.cmake` embeds absolute host paths. Always mount the repo at its exact host path (`-v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen -w /mnt/d/r36h/wc3/refrozen`), not `/src`, when running `ninja` inside `refrozen-r36h-cross:latest`.
* **`tools/x86recomp` Patch Export:** `tools/` is git-ignored in the root repo. Export any runtime/gfx changes inside `tools/x86recomp` to `patches/x86recomp/00XX-*.patch` before committing on branch `r36h` (e.g. `0032-runtime-gles-fps-osd.patch`).
* **SSH mDNS Cache Quirk:** `ssh ark@playos.local` may attempt a stale cached IP (e.g., `192.168.1.47`) and time out when the R36H switches networks/hotspots. Resolve `playos.local` via Python `socket.gethostbyname` first and connect directly by IP (e.g., `ark@172.20.10.4`).

---

## 11. Verified WC3 1.26a UI Tree, D-Pad Menu Snap & Virtual Cursor Notes (2026-12-25)

* **`CGlueMgr` & `CGameUI` Live-Verified Offsets (`game.dll` 1.26a):**
  * `g_glueMgr` = `*(0x6FACCC44)` (confirmed via `CGlueMgr.cpp` alloc string).
  * `g_glueMgr + 0x180` = active screen ID (`0x2` = `MainMenuFrame`, `0x11` = none/in-game). **Gotcha:** static `0x6FA8B100` holds screen count (`0x11`), not current ID; `g_glueMgr + 0x1A8` is `0` on Main Menu.
  * `g_glueMgr + 0x184` = `m_curScreenFrame` (active `CFrame*`, e.g. `MainMenuFrame`).
  * In-game F10 Pause Menu & `ConfirmQuitPanel` (verified live on R36H via `/proc/mem`): `g_gameUI` (`*(0x6FAB4F80)`) → `+0x228` (`CEscMenu*`) → `+0x18` (`CEscMenuMainPanel`), `+0x1C` (`CEscMenuOptionsPanel`), `+0x20` (`CEscMenuSaveGamePanel`). **`CEscMenu +0x108` is `0` when `ConfirmQuitPanel` is open** (`vis=0, hf=0x0`), while the active panel (`+0x18`) has **`vis=1, (+0xB0 & 3)==0`** (`hf=0x2c`) and hidden sibling panels have `(+0xB0 & 3)!=0` (`hf=0x2d`). Check `CEscMenu +0x108 != 0` first, and fall back to checking panels `+0x18/+0x1C/+0x20` with `vis == 1 && (+0xB0 & 3) == 0`. Inside `CEscMenuMainPanel`, `ConfirmQuitQuitButton` is at `+0x1F0` (`(213.6,216.8)-(316.8,244.8)`) and `ConfirmQuitCancelButton` is at `+0x1F4` (`(321.6,216.8)-(424.8,244.8)`), both `CGlueTextButtonWar3` (`0x6F95A00C`).
* **Button Vtables, Rect & Hidden-Button Filter:**
  * Button vtables: `0x6F95C92C` (`CGlueButtonWar3`), `0x6F95A00C` (`CGlueTextButtonWar3`), `0x6F96F6FC` (`CButtonFrame`), `0x6F96F114` (`CTextButtonFrame`).
  * `CLayoutFrame` (`+0xB4`) cached screen bounds in `[0..0.8] × [0..0.6]` (bottom-left origin): `+0xF8` (`bottom`), `+0xFC` (`left`), `+0x100` (`top`), `+0x104` (`right`), `+0x108` (`m_visible`).
  * `CControl` enabled flags: `(*(va + 0x1D4) | *(va + 0x1D8)) & 1`.
  * **Hidden/unrendered button filter:** Hidden `MainMenuFrame` buttons (`+0x240`, `+0x244`) still report `vis=1` and `enabled=1`, but keep **`+0x134 = 0.0f` and `+0x138 = 0.0f`** (never passed viewport `(0.6f, 0.8f)`). Require both `> 0.0f` to exclude them cleanly without hardcoded button lists.
* **`user32_window.cpp` Virtual Cursor Single Source of Truth:**
  * Under fullscreen (`ExclusiveSize`), `HandleSdlEvent(SDL_EVENT_MOUSE_MOTION)` ignores absolute `e.motion.x/y` and adds `xrel/yrel` to `g_mouse_x/g_mouse_y`. Programmatic cursor snaps (e.g. D-Pad snap) must read `g_mouse_x - ox, g_mouse_y - oy`, write `g_mouse_x = ox + tx; g_mouse_y = oy + ty;` directly, sync `cur_x/cur_y`, and post `WM_MOUSEMOVE` to prevent drift against `SetCursorPos` and edge clamping.
* **2D Spatial Menu Snap Rules:**
  * Compute `cross_gap` edge-to-edge (0 when intervals overlap), not center-to-center.
  * On `Up/Down`, use only a light tie-breaker (`-1.0f * ov_ratio - 0.05f * cand_w`) so `SinglePlayer ↔ Battle.net` beats narrow side buttons (`Realm`) without skipping a row.
  * On `Left/Right`, reject off-row diagonal jumps with `cross_gap > 6.0f && cross_gap > primary * 0.35f`.
* **`gdb` Scripting Gotcha on ARM64 (`playOS`):**
  * `$sp` is a reserved register name in `gdb` on `aarch64`; never use it as a convenience variable (e.g. use `$bsp`).
  * Pass multi-line `while` loops via `-x /tmp/script.gdb` instead of repeated `-ex` flags.
* **Menu Back (`Escape`) & OS `swap_ab` (playOS + dArkOS):**
  * `ports/Refrozen.sh` resolves `SWAP_AB` in order: `/home/ark/.config/playfe/playfe.cfg` (`swap_ab = 1|true|yes|TRUE|YES`) → `/var/cache/Switch_AB` → `/home/ark/.emulationstation/es_settings.cfg` (`InvertButtons` = `"true"` or `"1"`).
  * In any menu (`menu_root != 0`, including Main Menu & F10 Pause Menu), the Back button (`swap_ab=0` → `EAST`/A, `swap_ab=1` → `SOUTH`/B) sends `SDL_SCANCODE_ESCAPE`; in gameplay it sends `SDL_BUTTON_RIGHT`. Track `prev_back_was_key` so release matches press across menu transitions.
* **Initial Auto-Snap Preference:**
  * Run auto-snap **only once on initial launch** at Main Menu (`glue_screen_id == 0x02`, via `did_initial_auto_snap`); do not auto-snap on submenus or when returning to Main Menu.
* **`patches/x86recomp/` Export Gotcha:**
  * Before running `git -C tools/x86recomp diff` to create a new patch (`00XX-*.patch`), check that earlier patches (e.g. `0032`) are already committed on the `refrozen` branch; otherwise their uncommitted hunks in shared files (like `user32_window.cpp`) get folded into the new patch.

---

## 12. Verified Phase 1 Mali-G31 TBDR & GLES 3.2 Optimization Results (2026-12-25)

* **Patch `0036-runtime-gles-direct-bb-deferred-pass-mod-shaders.patch` (`gles_device.cpp`):**
  * **Direct-to-Backbuffer (`FBO 0`) + `glInvalidateFramebuffer(GL_DEPTH, GL_STENCIL)`**: Renders directly to default framebuffer on native `640×480` (`scale=1.00`, Y-flip via `VsUniforms.mode5.y`, inverted culling winding, Y-flipped viewport/scissor/readback), eliminating offscreen FBO color writeback + `ShowTex` fullscreen quad blit + depth/stencil DDR3L writeback. Toggleable via `REFROZEN_GLES_NO_DIRECT_BB=1`.
  * **Deferred Per-Pass Single-Upload + `glDrawElementsBaseVertex`**: Accumulates an entire pass's vertices/indices/VS-UBOs/FS-UBOs in CPU staging vectors and issues only 4 `RingUpload` calls per pass (replacing ~400–500 per-draw `glMapBufferRange`/`glUnmapBuffer` calls), with cached VAO attribute binding (`SetupVertexAttribsCached`), O(1) `tex_fast_` and cached sampler table, fast 3×3 cofactor `NormalMatrix`, and `REFROZEN_GL_PROFILE`-gated per-draw `SDL_GetTicksNS()`.
  * **Zero-Branch FP16 Specialized `fast1` Modulate Shaders (`134/143` menu draws)**: Added dedicated shaders for `tex.rgba*diff.rgba` and `vec4(tex.rgb*diff.rgb, diff.a)` across opaque/alpha-test (`GREATER`/`GREATEREQUAL` via `u.fog.w` threshold) and no-fog/vertex-fog/linear-fog paths (WC3 OpenGL uses **Vertex Fog `mode[2]==1`**, and RGB/DXT1 opaque textures use `alpha = SELECTARG1(diff)`).
* **Live R36H A/B Benchmark (`640×480` native, `performance` governor `1.296/786/520 MHz`, `err=0x0`, 0 pageflip errors, visual screenshot verified):**
  * **GPU `swap`**: **`28.0 ms → 11.2 ms`** (`-60%`, now well below 60 FPS `16.67 ms` GPU budget!).
  * **`gles draw`**: **`23.5 ms → 10.7 ms`** (`-54%`; `vb` `1.9→0.5 ms`, `ubo` `1.4→0.1 ms`, `gl` `16.2→10.1 ms`).
  * **`gl_tot` (`librecomp_opengl`)**: **`29.1 ms → 6.6 ms`** (`-77%`, `gl_cpu=4.2 ms`).
  * **Steady Main Menu FPS**: **`10.67 FPS` (`93.7 ms`) → `17.0–18.1 FPS` (`55.4–58.9 ms`, `+59%`)**; Intro 3D (`49 draws`): **`25.2 FPS` (`39.7 ms`)**.
  * **Remaining bottleneck (`~58.9 ms`)**: Lifted `game_cpu` **`~33–36 ms` (58%)**, `gles draw` `10.7 ms` (18%), `swap` `11.2 ms` (19%), `gl_cpu` `4.2 ms` (7%).
* **Phase 2 NEON 3D Math & Skinning Replacements (`src/replaced.cpp`, `config/game.manifest`):**
  * Replaced 11 pure x87 3D math functions (`f_6F4B6B30` `Mat3x4*Mat3x4` #1 self hotspot, `f_6F508EA0` `MatStack::Translate`, `f_6F4B15E0` `Quat::ToMat3x3`, `f_6F521950` `Quat*Quat`, `f_6F4B6D50`/`6E10`/`6EF0`/`6F70`/`68E0`/`67F0`/`70D0`) and upgraded `f_6F533BB0`/`f_6F533A50` to ARM64 NEON (`vfmaq_n_f32` + bone-matrix cache), all shadow-verified (`10/12` at `max_err=0`) and gated by `REFROZEN_FAST_FP=1`.
  * Median steady menu frame time dropped **`58.9 ms → 54.5 ms`** (**`18.3–18.5 FPS`**, intro **`26.4 FPS`**). Remaining `game_cpu` (`~28.5 ms`) is a flat profile across ~50–100 lifted functions spread over `110.7 MiB` `.text` (Cortex-A35 32 KB L1 I-cache bound → high ROI for PGO + ThinLTO).
* **Phase 3 Compiler & I-Cache Code Layout (`0037-runtime-r36h-o3-fastmath.patch`, `CMakeLists.txt`, `config/r36h_hot_order.txt`):**
  * Upgraded R36H GLES-only runtime libraries from forced `-O2` to `-O3` (+ `-ffast-math -fno-finite-math-only -fno-math-errno` on Online-safe `recomp_gfx`, `recomp_opengl`, `recomp_audio`), enabled `-O3 -ffunction-sections` on the top 21 Main-Thread hot TUs + `src/replaced.cpp` (`-ffp-contract=fast`), and linked with `lld --symbol-ordering-file=config/r36h_hot_order.txt` (packing 127 hot functions into `~196 KB` at the front of `.text`).
  * Steady `640×480` Main Menu reached **`18.0–19.0 FPS`** (`52.7–55.6 ms`, `gl_tot=6.3 ms`, `swap=11.0–11.2 ms`).
  * **Key Finding for 30+ FPS:** Before the 6-button UI panel appears (`f=11`), full 3D Icecrown + snow + aura runs at **`26.4 FPS` (`37.9 ms`, `49→42` draws, `16.4k` verts)**. Adding the 6 UI buttons adds only `~650` triangles (`1.4k` verts) yet triggers **+95 draw calls** (`144→125` batches) and **+10 ms `game_cpu`** (`CGxDeviceOpenGl` `f_6F532FB0` state/light flush: `f_6F532430` `x87=765` + `f_6F5320F0` `x87=243` + `f_6F533480` `x87=145` + `f_6F5FD650` `x87=452`) plus **+5 ms `gles draw`/`swap`**.
* **Phase 4 Strip/Fan Batching, `CGxDeviceOpenGl` + `msvcr80.dll` Native Replacements (`0038-runtime-r36h-strip-batch-ubo-gen-gl-gather.patch`, `src/replaced.cpp`, `config/game.manifest`, `config/msvcr80.manifest`, `CMakeLists.txt`):**
  * **GLES UI Strip Coalescing & UBO Generation Counter (`gles_device.cpp`)**: WC3 draws each UI button's 9-slice border as 8 consecutive `GL_TRIANGLE_STRIP` (`prim=5`, `nv=4`) draws with identical state. Expanding `TRIANGLE_STRIP`/`TRIANGLE_FAN` to indexed `GL_TRIANGLES` collapsed steady menu batches from **`142→125` down to `142→75` (`-40%`)** (`draw` `10.8→9.3 ms`, `swap` `11.0→10.5 ms`). Adding `vs_gen_`/`fs_gen_` skipped 143×/frame 2 KB `VsUniforms` stack copies + `memcmp` (`st` `2.3→1.7 ms`).
  * **Branchless Vertex Gather (`gl/context.cpp`)**: Specialized the 3 dominant WC3 vertex layouts (`lit+nrm+const_col+tc0`, `unlit+rgba8+tc0`, `lit+const_nrm+rgba8+tc0`) out of the 16,400-vert/frame inner loop.
  * **`msvcr80.dll` Math Transcendentals (`8.6%` CPU / `recomp::sse::Arith`)**: Live `gdb` sampling showed VC8's SSE2 Taylor-series math in `gen_msvcr80_009..010.cpp` made heavy out-of-line PLT calls to `recomp::sse::Arith`. Replacing 15 imported CRT math functions (`_CIcos`/`_CIsin`/`_CItan`/`_CIacos`/`_CIasin`/`_CIatan`/`_CIatan2`/`_CIexp`/`_CIlog`/`_CIlog10`/`_CIpow`/`_CIsqrt`/`_CIfmod`/`floor`/`ceil`) under `REFROZEN_FAST_FP=1` (with `*_lifted` fallback for Online / non-default CW / non-finite values) eliminated that overhead cleanly.
  * **`CGxDeviceOpenGl` & NEON Matrix Replacements**: Replaced `f_6F533480` (`LoadModelViewNegZ`), `f_6F5320F0` (`SyncFog`), `f_6F532430` (`SyncLights`, skipping 8-light x87 loop when unchanged), `f_6F4B7150` (`Mat3x4::RotateByQuat`), and `f_6F5138B0` (`MatStack::MulBasis`). Upgraded `gen_mp3dec_000.cpp` + `gen_msvcr80_009..010.cpp` to `-O3`. (Note: WC3 Miles `Mss32.dll` outputs via `winmm_wave.cpp` at 44100 Hz, not `recomp_audio`'s `Mixer`.)
  * **Live R36H Verified Result (`640×480` native, `performance` governor, 23/23 shadow-verified at `max_err=0`..`2.6e-6`, `err=0x0`, 0 pageflip errors, screenshot verified):**
    * **Intro 3D Icecrown**: **`33.2–33.8 ms` (`30.1 FPS`!)**
    * **Steady Main Menu (full 3D + 6 UI buttons)**: **`43.6–45.5 ms` (`22.0–22.9 FPS`)** — **`+2.15×`** over the `10.67 FPS` (`93.7 ms`) Phase 0 baseline (`-9.5 ms` gained in Phase 4 alone; remaining `~45.6 ms` = `game_cpu+gl_cpu ~23.8 ms`, `gles draw 9.6 ms`, `st 1.7 ms`, `swap 10.5 ms`).
* **Phase 5 Full Native `f_6F533BB0`, `x87.h` GOT-Load Elimination & Single-Pass GL `Compact` (`0039-runtime-r36h-x87-hints-gl-compact16.patch`, `src/replaced.cpp`, `config/game.manifest`):**
  * **Full native `f_6F533BB0`**: Replaced both `mode==0` and `mode==1` plus inlined `f_6F5338E0`/`f_6F533B30` (BGRA→RGBA color swizzle) and `f_6F533900` (texcoord units 0/1) with zero calls to `f_6F533BB0_lifted` (also fixing a latent gameplay bug where skinned+colored meshes previously skipped color swizzling).
  * **Additional Math/GL Replacements**: Replaced `f_6F4B71E0` (`Mat3x4::FromAxisAngle`, `1,559 lines`, `x87=485`; shadow-verified `20/20 PASS`, `max_err=0`; note `[esp+4]=angle, [esp+8]=is_unit`) and `f_6F5336F0` (`CGxDeviceOpenGl::LoadProjectionMatrix`, `795 lines`, `x87=231`, render-only).
  * **Runtime (`0039`)**: Dropped per-`x87::run` GOT loads of `g_enabled`/`g_doubles` under `RECOMP_FAST_FP_INLINE` in `x87.h`, and replaced two-pass `Compact<uint16_t>` in `gl/context.cpp` with a single-pass direct-indexed `remap_[65536]` + `{0,1,2,3}` UI quad fast path.
  * **Verified Result & Key Architectural Finding (`640×480` native, `err=0x0`, 0 pageflip errors, screenshot verified):**
    * Steady Main Menu reached **`43.2–45.0 ms` (`22.2–23.1 FPS`)**, Intro 3D **`33.2 ms` (`30.1 FPS`)**, `gles draw` `9.3–9.5 ms` (`gl=8.7–8.9 ms`), `swap` `10.4–10.8 ms`.
    * **LLVM Short-Circuit Gotcha (VERIFIED via `aarch64-linux-gnu-objdump`)**: Writing `__builtin_expect(A && B && C, 1)` inside `x87::run::Guard()` still lets Clang emit short-circuit branches before `llvm.expect`, leaving dead x87 fallback blocks inline at fallthrough (`b.eq +0x418` to the fast path). Fixing block layout globally requires bitwise `&` (no short-circuit) or `[[likely]]` in `recomp_lift`, plus **LLVM PGO (`-fprofile-instr-generate` / `-fprofile-instr-use`)** to split cold blocks across the flat ~100-function `game_cpu` tail (`~21.5 ms`).
* **Phase 6 Track 1 (Cross-Draw UI Batching, `0040-runtime-r36h-cross-draw-ui-batching.patch`) & Track 2 (Native `libavcodec` MP3 Decode, `config/mp3dec_asi.manifest`, `src/replaced.cpp`, `CMakeLists.txt`):**
  * **WC3 UI Emissive Lighting Discovery (VERIFIED)**: WC3 draws 2D ortho UI buttons with `GL_LIGHTING` left enabled and 5 3D Icecrown point lights (`nlights=5`) re-transformed per button (`lights[0..4].position.y` shifts with each button's `MODELVIEW`), yet sets `mat_diffuse=(0,0,0,1)` and `ambient=(0,0,0)` (pure emissive UI color). Algebraically detecting zero light contribution (`md.rgb==0`, `ms.rgb==0` or `specular==0`, `ma.rgb==0` or all `l.ambient==0`) and forcing `mode4[3]=0` skips the 5-light Mali-G31 vertex loop AND allows all 6 buttons to share a single baked VS UBO!
  * **Track 1 (`gles_device.cpp`, toggle `REFROZEN_NO_UI_BATCH=1`)**: Added CPU view-space pre-transform for small affine draws (`nv<=512`), zero-copy 16-slot VS UBO dedup + 8-slot FS UBO dedup, fast diagonal-ortho screen-pixel AABB (`0.5px` margin), strict non-overlapping backwards scan (`<=32` draws, stopping immediately on any overlap or missing AABB to preserve painter's order 100%), and `SubDraw` linked-list direct packing into mapped GPU VBO/IBO (zero `memmove`). Live R36H A/B: batches **`77→53` (-31%)**, `gles draw` **`9.4→8.3 ms`** (`gl` **`8.8→7.8 ms`**), GPU `swap` **`10.8→9.9–10.4 ms`**, pixel-verified screenshot (`phase6_t1_frame90.png`).
  * **Track 2 (`Mp3dec.asi`, `REFROZEN_FAST_FP=1`, opt-out `REFROZEN_FAST_MP3=0`, Online-Safe)**: Replaced `ASI_stream_open`/`close`/`process`/`seek` (`0x26F01C90`, `0x26F01DA0`, `0x26F01DD0`, `0x26F01EC0`) with ARM64 NEON `libavcodec` (`AV_CODEC_ID_MP3`, dynamically linked against system `libavcodec.so.61` + `libavutil.so.59` which match `playOS` verbatim). Keeps `f_26F01C90_lifted` for header/attribute parsing, calls guest `fetch_CB` (`__stdcall`) into `[stream+0x2070]` scratch, updates `[stream+0x18]` offset, and zero-pads tail bytes on EOF identically to `Mp3dec.asi`. Live R36H A/B (`top -H` + `REFROZEN_VERIFY_MP3=1`): audio thread CPU dropped **`15.9% → 5.5%`** (`TIME+ 1.06s → 0.44s`, `-65%`), verified 44.1 kHz stereo PCM (`bytes=1050368`, `rms=2650.4`, `peak=14771`), eliminated periodic audio-decode frame spikes, steady Main Menu **`43.2–45.0 ms` (`22.2–23.15 FPS`)** with `err=0x0` and 0 pageflip errors.
  * **CMake Incremental Build Tip**: Never attach `-DREFROZEN_HAVE_FFMPEG=1` to `war3_lifted` target-wide (would recompile all 242 `gen_*.cpp` ~22 min); attach `COMPILE_DEFINITIONS` and `INCLUDE_DIRECTORIES` ONLY to `src/replaced.cpp` via `set_property(SOURCE src/replaced.cpp TARGET_DIRECTORY war3_lifted ...)` so builds touch only 2 files!
* **Phase 7 LLVM IR PGO + Machine Function Splitting + ExtTSP + Targeted ThinLTO + Bitwise `x87::run::Guard` (`0041-runtime-r36h-pgo-bitwise-guard-window-placement.patch`, `CMakeLists.txt`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`, `docker/Dockerfile.r36h-cross`):**
  * **LLVM IR PGO (`-fprofile-generate` / `-fprofile-use`) on R36H**: Debian Trixie provides `llvm-19` (`llvm-profdata-19`) and `libclang-rt-19-dev:arm64` (`libclang_rt.profile-aarch64.a`). Because `ExitProcess` uses `std::_Exit()`, Pass 1 (`REFROZEN_PGO_GENERATE=ON`) must explicitly invoke `__llvm_profile_write_file()` across `refrozen` + each instrumented DSO (`recomp_runtime`/`gfx`/`opengl`/`x87`) before `_Exit`. **Gotcha**: Never call `__llvm_profile_write_file()` repeatedly in the same process with `%m` online-merge mode without resetting counters (`__llvm_profile_reset_counters()`), or counters double `2^K` per flush and exceed `llvm-profdata`'s `2^56` sanity check!
  * **Shutdown Crash Fix (`user32.dll!GetWindowPlacement`)**: WC3 calls `GetWindowPlacement` (`sizeof(WINDOWPLACEMENT) = 44`) on clean quit; implementing it in `user32_window.cpp` eliminates the shutdown `FatalF` crash.
  * **Bitwise `x87::run::Guard` & Single-Check `ToD` (`x87.h`)**: Replaced 3 short-circuit `&&` branches in `Guard()` with `(((s.cw & 0x3Fu) ^ 0x3Fu) | (e & Rotl8(valid, t)) | (~e & m)) == 0u` so `llvm.expect` produces a single hot fallthrough branch.
  * **Live Profile Coverage**: 6-minute interactive R36H capture (Main Menu + Gameplay) exercised **`27,749` functions** (`26,881` lifted functions across 231 TUs); Top 48 TUs (`config/r36h_hot_tus.cmake`) cover **`97.76%`** of total lifted execution weight (including `gen_storm_006`, `gen_ijl15_003`, `gen_mss32_006`, `gen_game_117/170/108/118/134/116/114/178/172/175`).
  * **Live R36H Verified Result (`640×480` native, `performance` governor, `VmRSS = 268 MB`, `VmSwap = 0`, `err=0x0`, 0 pageflip errors, screenshot verified):**
    * **Intro 3D Icecrown**: **`30.7–30.9 ms` (`32.6 FPS`!)** (`-3.6 ms` vs Phase 6)
    * **Steady Main Menu (full 3D + 6 UI buttons)**: **`38.2–40.9 ms` (`24.5–26.2 FPS`, median `25.2 FPS`)** — **`-4.5 to -5.0 ms` (`-23%` CPU)** in Phase 7 alone, and **`+2.46×`** over the `10.67 FPS` (`93.7 ms`) Phase 0 baseline! Remaining `~39.5 ms` = `game_cpu+gl_cpu ~18.0 ms`, `gles draw 8.5 ms + st 2.4 ms`, `swap 10.5 ms`.
* **Phase 8A Pipelined GLES Render Thread + Compact `Fast1` UBOs + GLES 3.2 `FvfVao` (`0042-runtime-r36h-async-gles-thread-compact-ubo.patch`) & Phase 8B Fast `Dispatch`/`CallThunk`, `RawPodBuf`, NEON Pixel Paths & Pure-Integer Hotspots (`0043-runtime-r36h-fast-dispatch-importscope-neon-tex.patch`, `src/replaced.cpp`, `config/game.manifest`):**
  * **Full Async Frame + Texture Queue (`gles_device.cpp`)**: Moves `SDL_GLContext` permanently onto a dedicated Render Thread with double-buffered staging slots (`kStagingSlots=2`, max 1 frame in-flight) using uninitialized `PodVec<T>` (eliminating `std::vector::_M_default_append` zero-fill), logical `TextureId`/`SamplerKey` handles (zero GL calls on Main Thread), and sync barriers only on `ReadBack`/`ResetSwapChain`/`DestroyDepth`/teardown (`~GlesDevice` destroys GL resources + context on Render Thread without detaching newer contexts). Toggleable via `REFROZEN_GLES_SYNC=1`, `REFROZEN_GLES_LEGACY_VAO=1`, `REFROZEN_GLES_AFFINITY=1`.
  * **RK3326 Kernel 4.4 CPU Affinity Finding (VERIFIED)**: Pinning the Main Thread to Core 0 caused `26–37 ms` jitter spikes due to DRM/Mali/ALSA IRQ contention on Core 0; leaving Linux CFS unpinned (`aff=0`, default) yielded steady `19.3–20.8 ms` frame pacing (`REFROZEN_GLES_AFFINITY=1` pins Cores 2/3 if desired).
  * **Compact `Fast1` UBOs & `FlushPass` Tightening**: Verified `GL_UNIFORM_BUFFER_OFFSET_ALIGNMENT == 16` on Mali-G31 `r13p0`. Split `Fast1` VS into `Fast1VsUnlitUniforms` (**`368 B`**, used by `127/145` menu draws, `-85%` vs `2,448 B`) and `Fast1VsLitUniforms` (**`1,504 B`**), plus `Fast1FsModUniforms` (**`48 B`**, `-89%` vs `448 B`), paired with per-`(fvf, stride)` GLES 3.2 VAOs (`glVertexAttribFormat`/`glBindVertexBuffer`), `RenderStateSnap` `memcmp` fast-skip, and `active_tex_unit_` caching (`ubo = 0.0–0.1 ms`).
  * **Phase 8B Runtime, OpenGL & Pure-Integer Hotspots (`0043`, `src/replaced.cpp`)**:
    * `recomp::Dispatch` (#1 in `r36h.profdata`): flat `g_primary` (`game.dll`) check first + thunk check + cold `DispatchSlow` with `break`.
    * `hle::CallThunk` + `stall.h`: bypass `ImportScope` and `graphics_mu` lock in the hot `!stall::g_on && !s->graphics` path; `__builtin_expect(g_on, 0)` avoids TLS `t_main` reads.
    * `gl::Context`: replaced `draw_verts_`/`draw_seq_` with uninitialized `RawPodBuf<T>`, added reusable `tex_argb_scratch_`, NEON 16 px/iter `ToArgb` (plus 256-entry quantization LUTs), and NEON `PackPixelsInto` (ARGB→RGBA 16 px/iter, RGBA4/RGB5_A1/RGB565 8 px/iter) in `gles_device.cpp` — cutting startup texture upload CPU time by **-60%** (`72.9 ms → 29.3 ms`).
    * Replaced 3 pure-integer Online-safe hotspots in `src/replaced.cpp` (`f_6F4C85E0` NEON line splitter, `f_6F5318F0` NEON texture swizzle/4444 expand, `f_6F78AA10` BLP1 palette+alpha unpacker) — all shadow-verified at **0 diff** (`64/64`, `32/32`, `32/32` PASS under `REFROZEN_VERIFY_REPLACED=1`).
  * **Live R36H Verified Result (`640×480` native, `performance` governor, `VmRSS = 282.9 MB`, `VmSwap = 0`, `err=0x0`, 0 pageflip errors, screenshot verified):**
    * **Intro 3D Icecrown**: **`17.2–18.0 ms` (`55.6–58.1 FPS`!)** (vs `30.8 ms / 32.6 FPS` in Phase 7)
    * **Steady Main Menu (full 3D + 6 UI buttons)**: **`19.3–20.8 ms` (`48.1–51.8 FPS`, median `~50.2 FPS`**, occasional `23–25 ms` 60 Hz VSync-quantized frames) — **`~2.0×`** over Phase 7 (`25.2 FPS`) and **`~4.7×`** over the `10.67 FPS` Phase 0 baseline! (Sync breakdown: `Core 0 = 19.1 ms`, `Core 1 = 18.3–19.4 ms`, well balanced.)
* **Phase 9A Tiered `1/4/8`-Slot Multi-Texture UI Batching + HW Normalized Color (`0044`), Phase 9B Zero-Copy `MapDraw` + `Compact<uint16_t>` Quad/Seq Fast-Paths (`0045`), & Phase 9C Fresh Runtime PGO Pass 1/2 (`game/pgo/r36h_runtime.profdata`):**
  * **Tiered `1/4/8`-Slot Mtex + HW Normalized Color (`0044`, toggle `REFROZEN_NO_MTEX_BATCH=1`)**: Switched `a_diff`/`a_spec` in `kUberVs`, `kFast1LitVs`, `kFast1UnlitVs`, and `FvfVao` from `GL_UNSIGNED_INT` + shader bit-unpack to hardware `GL_UNSIGNED_BYTE` normalized + `.zyxw`. Added fixed 28-byte `MtexVert` (`mtex_vao_`) and tiered `1/4/8`-sampler `kFast1Mod*Mtex` shaders selected per batch `tex_count` in `ExecuteDrawPassGl` — **key Mali-G31 finding (VERIFIED)**: running `tex_count == 1` draws through an 8-sampler shader caused `+4–5 ms` GPU `swap` regression from fragment register pressure, whereas tiering `1 / 4 / 8` slots eliminated the regression completely (`swap = 8.4–9.9 ms`).
  * **Zero-Copy `MapDraw` + `Compact<uint16_t>` Fast-Paths (`0045`)**: `GlesDevice::MapDraw()` allocates directly inside `CurSlot().verts` and `CurSlot().indices` (eliminating the second ~600 KB/frame vertex copy and ~100 KB/frame index loop on non-Mtex 3D draws; in-place vertex baking & adjacent merge). Added UI quad-6 / repeated quad-list (`4*k + {0,1,2,0,2,3}` / `{0,1,2,2,1,3}`) and sequential `0..n-1` fast-paths in `gl::Context::Compact<uint16_t>` plus 32-bit `rgba8->argb` byte-swapping.
  * **Fresh Runtime PGO (`r36h_runtime.profdata`, `1,793` functions)**: Captured Pass 1 across both Intro 3D + Main Menu and Live `(4)LostTemple.w3x` Gameplay on R36H, rebuilding all 4 shared runtime DSOs (`recomp_gfx`, `recomp_opengl`, `recomp_runtime`, `recomp_x87`) with **0 `hash mismatch` warnings** on all hot paths (`GlesDevice::DrawImpl`, `Context::DrawElements`/`DrawVertices`, `recomp::Dispatch`, `hle::CallThunk`).
  * **Live R36H Verified Final Result (`640×480` native, `performance` governor, `err=0x0`, 0 pageflip errors, screenshots verified):**
    * **Intro 3D Icecrown**: `48 → 25` batches (`-26%`), `st = 1.0–1.2 ms` (`-40%`), **`rt = 16.5–16.8 ms`**, **`gap = 16.7–17.0 ms` (`58.8–59.9 FPS` — locking 60 FPS!)**
    * **Steady Main Menu**: `144 → 51` batches, `st = 1.9–2.0 ms` (`-24%`), `rt = 19.0–19.5 ms` (`~50–52 FPS`), `VmRSS = 277.7 MB`, `VmSwap = 0`
    * **Live Skirmish Gameplay `(4)LostTemple.w3x`**: **`319 → 74` batches (`-77%`)**, **`rt = 15.8–16.5 ms`** (under 16.67 ms 60 FPS GPU budget, ~2.5× faster than `open-realm`!), `st = 4.4–4.6 ms`, **`gap = 37.0–39.7 ms` (`25.2–27.0 FPS`)**, `VmRSS = 523.3 MB`, `VmSwap = 0`. (100% Core 0 CPU-bound on flat lifted `game.dll` gameplay logic.)
* **Phase 10A/10B/10C Core 0 Live Gameplay & DotA AI Profiling, 5 Native Leaf Replacements & Gameplay-Only Full PGO (`0046`, `src/replaced.cpp`, `config/game.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`, `ports/Refrozen.sh`):**
  * **Phase 10A Core 0 Breakdown (VERIFIED Live via `REFROZEN_GL_PROFILE=1` + single-session `gdb` `attach/detach`):**
    * `(4)LostTemple.w3x`: `gap = 40.3 ms` (with profiler; ~38 ms without), `gl_tot = 8.2 ms` (`gl_cpu 3.2 + dev 4.9`), **`game.dll` + runtime = ~32.1 ms (~80%)**; **23/38 (`60.5%`)** top gameplay functions were `COLD` (`-O2`, no ThinLTO) in the Phase 7 `r36h_hot_tus.cmake`.
    * `DotA AI v6.90G ENG v4.3e.w3x` (`7.8 MB`): loads in `164s` (`VmRSS = 571 MB`, `VmHWM = 594 MB`, `VmSwap = 0`; custom loading screen waits for `Space`/`Return`). Baseline `gap = 89.0 ms` med (`11.2 FPS`, range `73.6–125.5 ms`), Core 1 `rt = 25.3 ms`, `gl_tot = 13.0 ms` (`14.6%`), **`game.dll` + runtime = ~76 ms (85%)**; **21/29 (`72.4%`)** top functions were `COLD`. Dominant chain `f_6F0126F0 -> f_6F276AD0 -> f_6F4D2D70 -> f_6F50BFC0 -> f_6F509910` took ~26–30% of the entire DotA frame.
  * **Quick Phase 10C (`src/replaced.cpp`, `config/game.manifest`, all 5/5 shadow-verified `64/64 PASS` at `0 diff` / `max_err=0`):**
    * Replaced 5 gameplay leaf hotspots: `f_6F509910` (3D point-to-segment squared distance, `x87=899`, 10% self-PC on DotA), `f_6F5085F0` (bounding-sphere transform), `f_6F50BFC0` (model bounding-sphere ray pre-reject — **97.8% fast-reject rate**, `111 hits / 4,889 misses`), `f_6F47D8A0` (100% pure-integer bit-exact Online-safe spatial grid visitor with inlined `f_6F47D750` + fast `TSGrowableArray` append at `self+0x0C`), and `f_6F7B5F20` (spatial light cache lookup/apply — **98.9% cache-hit rate**, `4,945 hits / 55 misses`).
    * Cut DotA AI median frame time immediately from **`89.0 ms -> 64.4 ms` (`11.2 -> 15.5–17.9 FPS`, `-24.6 ms` / `+38%`)** before PGO.
  * **Phase 10B Full Gameplay-Only PGO (`0046`, `game/pgo/r36h_gameplay.profdata`, `CMakeLists.txt`, `src/main.cpp`):**
    * Added `#ifdef REFROZEN_PGO_GENERATE`-only `recomp_reset_pgo_profiles()` + `REFROZEN_PGO_RESET_FILE` / `REFROZEN_PGO_FLUSH_FILE` hooks (draining the async Render Thread before counter reset/flush). Captured 10 `.profraw` files across LostTemple (60s) and DotA AI (75s) with counters reset right after map load (`7,891` active lifted functions, `1.96B` gameplay block counts).
    * Refreshed `config/r36h_hot_tus.cmake` to **Top 52 Gameplay TUs (`93.79%` weight)** and `config/r36h_hot_order.txt` to **Top 400 Gameplay Symbols**, then rebuilt Pass 2 (`refrozen` + 4 runtime DSOs) with `RECOMP_FAST_FP_INLINE=ON` matching Pass 1 (`0` hash mismatches on `src/replaced.cpp` and hot runtime paths).
  * **RK3326 Long Map Load Watchdog Finding (VERIFIED):** `watchdog.cpp`'s 5s default fires `SIGUSR2` → async-signal-unsafe `backtrace()` during 160s DotA JASS loads, which can fault `libgcc_s`'s `_Unwind_Backtrace` on AArch64. `ports/Refrozen.sh` now defaults `REFROZEN_WATCHDOG_SECS="${REFROZEN_WATCHDOG_SECS:-0}"`.
  * **Live R36H Verified Final Result (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`):**
    * **Live `(4)LostTemple.w3x`**: **`30.7–36.1 ms` (median `35.7 ms`, `27.7–32.6 FPS`!)**, `st = 4.3 ms`, `rt = 15.6–16.3 ms`, `VmRSS = 540 MB`, `VmSwap = 0` (`-4 to -6 ms` / `+12–21%` FPS vs Phase 9C).
    * **Live `DotA AI v6.90G`**: **`50.7–63.8 ms` (median `56.5 ms`, `17.7–19.7 FPS`!)**, `st = 6.3–6.9 ms`, `rt = 24.2–25.8 ms`, `VmRSS = 586 MB`, `164s` load time (0s load regression!) — **`-32.5 ms` (`+58%` FPS) vs Phase 9C baseline (`11.2 FPS`)**.
    * **Steady Main Menu**: **`19.4–21.0 ms` (`~48–51 FPS`)**, `st = 1.8–2.0 ms`, `VmRSS = 302.8 MB`, `VmSwap = 0`.
* **Phase 11A/11B Top 13 `game.dll` Hotspots + `gl::Context`/`GlesDevice` Light Dirtying + Inline `Dispatch`/`x87::ConstValue` + Full Gameplay-Only PGO (`0047`, `0048`, `src/replaced.cpp`, `config/game.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **Phase 11A (`src/replaced.cpp`, `config/game.manifest`, `0047`):**
    * Added 13 high-ROI `game.dll` replacements (~22.3% of all `game.dll` block weight; **11/11 live-exercised in LostTemple verified `64/64 PASS` at `0 diff` / `max_err=0`**, `VERIFY_NEW_MISMATCH_COUNT=0`):
      * **9 Pure-Integer / Exact-Comparison Online-Safe (always on):** `f_6F719E80` (2D AABB overlap), `f_6F73B230` (MMX `paddusb` 2D rect saturating byte add via ARM64 NEON `vqaddq_u8`/`vqadd_u8`, `19.1M` calls), `f_6F751EE0` (16×16 fog/minimap tile LUT blitter, `8.25M` calls), `f_6F6EEC00` (`__builtin_clz`, `4.1M` calls), `f_6F6EEE20` (deterministic SW float mul, `1.76M` calls), `f_6F6EF000` (deterministic SW float add), `f_6F03FA30` (handle-ID→object lookup, `2.34M` calls), `f_6F49F1E0` (dirty bitmask scanner via `__builtin_ctz`), `f_6F46C9C0` (binary min-heap `Pop()` sift-down).
      * **4 `REFROZEN_FAST_FP=1`-gated (with `*_lifted` fallback):** `f_6F7B7510` (6-plane frustum-sphere cull test, #1 game.dll hotspot), `f_6F73B120` (bounding-box pad/expand, #3), `f_6F4D2D70` (sprite ray hit-test wrapper inlining `ModelRayPreReject_Hit`, #2), `f_6F0116E0` (sprite list picking loop inlining `f_6F26BA80` + `f_6F4D2D70`, #7).
    * **`0047` (`gl::Context` & `GlesDevice`)**: Direct `memcpy` in `hle::opengl32 ReadFv` (`7.7M` calls), value-unchanged early-out + per-light `light_dirty_mask_`/`mat_dirty_flag_`/`last_light_en_` tracking in `gl::Context::Light`/`Material`/`LightModel`/`ApplyState`/`LoadMatrix`/`LoadIdentity`, and flat `std::array<Light, 8>` + bitmask `lights_fast_on_` replacing `std::map`/`std::set` in `GlesDevice` (plus skipping `sqrt`/`cos` on point/non-spot lights in `BakeVs`).
  * **Phase 11B (`0048`, `game/pgo/r36h_gameplay_p11.profdata`):**
    * Inlined `recomp::Dispatch` primary `game.dll` fast path in `lifted.h` (eliminating ~95% of `23.5M` PLT calls into `librecomp_runtime.so`) and inlined `x87::run::ConstValue` in `x87.h` (eliminating `12.8M` PLT calls into `librecomp_x87.so`).
    * Captured fresh 100% Gameplay-Only PGO Pass 1 (LostTemple 60s + DotA AI 75s, staged on `/roms`, `7,513` active lifted functions), expanded `config/r36h_hot_tus.cmake` to **Top 68 Gameplay TUs (`96.91%` lifted weight)** and `config/r36h_hot_order.txt` to **Top 450 Gameplay Symbols**, and rebuilt Pass 2 across all 242 TUs + 4 runtime DSOs (`0` hash mismatches on `src/replaced.cpp` and all hot runtime paths).
  * **Live R36H Verified Final Result (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, screenshots verified):**
    * **Intro 3D Icecrown**: **`16.8–17.3 ms` (`57.8–59.5 FPS` — locking 60 FPS!)**, `st = 0.9–1.0 ms`, `rt = 16.7–17.2 ms`
    * **Steady Main Menu**: **`18.9–20.3 ms` (`49.3–52.9 FPS`)**, `st = 1.6–1.7 ms`, `VmRSS = 292 MB`, `VmSwap = 0`
    * **Live `(4)LostTemple.w3x`**: **`30.7–34.9 ms` (median `33.5 ms` = `29.9 FPS`, peak `32.6 FPS`)**, `st = 4.3 ms`, `rt = 15.1–16.0 ms`, `VmRSS = 525 MB`, `VmSwap = 0` (`-2.2 ms` vs Phase 10B, `-5.0 ms` vs Phase 9C)
    * **Live `DotA AI v6.90G`**: **`42.2–47.4 ms` steady early-game (median `45.7 ms` = `21.9 FPS`, peak `23.7 FPS`) / `42.7–53.0 ms` with hero-pick overlay (`median 46.9 ms / 21.3 FPS`)**, `st = 5.8–6.5 ms`, `rt = 23.0–24.6 ms`, `VmRSS = 580 MB`, `VmSwap = 0` — **`-9.6 to -10.8 ms` (`+20–24%` FPS) vs Phase 10B (`56.5 ms`)** and **`~2.0×` (`-43.3 ms`) vs Phase 9C (`89.0 ms / 11.2 FPS`)**!
* **Phase 12A/12B/12C Map Loading Optimization + Weighted PGO (`10× Gameplay + 1× Loading`) (`src/replaced.cpp`, `config/{msvcr80,storm,ijl15}.manifest`, `CMakeLists.txt`, `docker/Dockerfile.r36h-cross`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **Phase 12A Loading Profile (VERIFIED Live via single-session `gdb` on R36H):**
    * `(4)LostTemple.w3x` (`120` samples): `game.dll` `30.0%`, **`ijl15.dll` (`ijlRead` `f_600333D0`) `16.7%`**, `libc/libm` `14.2%`, `libmali` `12.5%`, **`msvcr80.dll` `9.2%`** (`strtol` `2.5%`, `write_string` `2.5%`), `recomp_runtime` `7.5%`, `Storm.dll` `5.0%`.
    * `DotA AI v6.90G` (`200` samples; note `-loadfile` paths with spaces require literal double quotes `'"Maps\..."'`): `game.dll` `37.5%` (`f_6F7127A0 [clone .cold]` `25.0%` incl. SLK/ObjectData loader, `f_6F464460` `10.0%` incl. JASS compiler), **`msvcr80.dll` `23.0%`** (**`18.5%` inclusive in `_vsnprintf` `f_78178768` -> `_output_l` `f_78141661`**; `5.0%+` in `_strnicmp` `f_781472CB` + `_LocaleUpdate`), **`Storm.dll` `15.0%`** (**`20.5%` incl. `SStrPrintf` `f_15034150` -> `SStrVPrintf` `f_150340F0`**, `4.0%` self `SStrHash` `f_150348A0`, `2.0%` `SStrCmpI` `f_15033CA0`, `2.0%` `SStrCopy` `f_15033CE0`, `1.0%` `SStrChr` `f_15033C00`), **`ijl15.dll` (`ijlRead`) `9.0%`**, `recomp_runtime` `8.0%`.
  * **Phase 12B Native Replacements (`19` functions across `msvcr80`, `Storm`, `ijl15`, selective re-lift of only 6 `gen_*.cpp` TUs):**
    * **18 Pure-Integer / Exact-Semantics Online-Safe (always-on, `0 diff`):** `msvcr80.dll` `_vsnprintf` (`78178768`, native 32-bit x86 `va_list` formatter with exact MSVCRT truncation/return semantics and `*_lifted` fallback for exotic specifiers), `_strnicmp` (`781472CB`) & `_stricmp` (`781457FD`, returning MSVCRT `-1/0/+1` under C locale `[0x781C406C]==0`), `strtol` (`7814D044`), `strlen`, `memset`, `strcmp` (`-1/0/+1`), `strchr`, `strncmp`, `memcpy` (`memmove`), `memmove`, `strrchr`, `strcpy`, `strncpy`; `Storm.dll` `SStrHash` (`150348A0`, inlined Bob Jenkins `lookup2` `f_15034690`), `SStrCmpI` (`15033CA0`, `-1/0/+1`), `SStrCopy` (`15033CE0`), `SStrChr` (`15033C00`).
    * **1 `REFROZEN_FAST_FP=1`-gated (with `*_lifted` fallback):** `ijl15.dll` `ijlRead` (`600333D0`) via system `libjpeg-turbo` NEON (`libjpeg.so.62`, exact SONAME match on `playOS`, `JCS_UNKNOWN` 4-channel raw BGRA, `JDCT_ISLOW`, `32/32 PASS` at `max_px_diff=1`).
    * **Shadow-Verify (`REFROZEN_VERIFY_REPLACED=1`):** **`P12B_VERIFY_MISMATCH_COUNT=0`** (`64/64 PASS` at `0 diff` on all exercised integer/string/format funcs; `32/32 PASS` at `max_px_diff=1` on `ijlRead`). Cut DotA AI load immediately `164s -> 109s` (`-55s`) before PGO.
  * **Phase 12C Weighted PGO (`10× Gameplay + 1× Loading`, `game/pgo/r36h_weighted_p12.profdata`):**
    * Captured separate Loading-only (`10` `.profraw` -> `p12_loading.profdata`) and Gameplay-only (`10` `.profraw` -> `p12_gameplay.profdata`) sets on `/roms`, merged `10× Gameplay + 1× Loading` into `r36h_weighted_p12.profdata` (`96,492` functions).
    * Generated `config/r36h_hot_tus.cmake` (**Top 68 Gameplay TUs, `97.36%` lifted weight across `7,275` active funcs**; `gen_ijl15_003.cpp` dropped completely out of Top 10!) and `config/r36h_hot_order.txt` (**Top 450 Gameplay Symbols**) strictly from `p12_gameplay.profdata` ONLY (never weighted), plus dumped `game/pgo/p12c_all_funcs.txt` (`7,637` active funcs) for Phase 13.
    * Rebuilt Pass 2 (`build/r36h-arm64`) with `RECOMP_FAST_FP_INLINE=ON` parity (**0 `hash mismatch`** on `src/replaced.cpp`, all 242 lifted TUs, and all hot runtime paths) and atomic-deployed `refrozen` + 4 runtime DSOs.
  * **Live R36H Verified Final Result (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, screenshots verified):**
    * **`DotA AI v6.90G` Load Time**: **`~164s -> 102s` (`-62s` / `-37.8%`!)**; Gameplay: **`41.6–48.2 ms` steady early-game (median `43.0 ms` = `23.3 FPS`, peak `24.0 FPS`!) / `43.7–55.2 ms` with hero-pick overlay (`median 46.5 ms / 21.5 FPS`)**, `VmRSS = 580 MB`, `VmSwap = 0` (**faster than Phase 11B!**)
    * **`(4)LostTemple.w3x` Load Time**: **`~55–66s -> 49s` (`-6 to -17s`)**; Gameplay: **`30.3–44.5 ms` (median `33.0 ms` = `30.3 FPS`, peak `33.0 FPS`)**, `VmRSS = 533 MB`, `VmSwap = 0` (**faster than Phase 11B `33.5 ms`!**)
    * **Steady Main Menu**: **`18.9–20.1 ms` (`49.8–52.9 FPS`)**, `VmRSS = 292 MB`, `VmSwap = 0`
    * **Intro 3D Icecrown**: **`16.7–17.1 ms` (`58.5–59.9 FPS`)**
* **Phase 13 Core 0 Gameplay FPS Push — Whole-Function EFLAGS Dead-Flag Elimination + `gl::Context`/`GlesDevice` 3D Fast-Paths + Lean `CallThunk` + `Mss32`/`game.dll` Hotspots + Weighted PGO (`0049`, `0050`, `src/replaced.cpp`, `config/{mss32,game}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **Track 1 (`0049`, `recomp_lift` + `ctx.h`/`lifted.h`):**
    * Implemented conservative, 100% bit-exact whole-function 6-bit backward EFLAGS liveness analysis (`ComputeLiveFlags`) in `emit.cpp` with `uint8_t Live = kFlagAll` template masks across ALU/shift/mul helpers in `lifted.h`, replaced `__builtin_parity` (which lowered to 4-insn GPR→NEON→GPR `fmov/cnt/uaddlv/fmov` on AArch64) with pure-integer nibble-LUT `0x9669u`, and packed `Flags::ac`/`id` into pre-masked `uint32_t misc` (eliminating 8 insns per `LIFT_SPILL`).
    * Verified `lift_semantics_test` (`12,423,240` checks, `0` failures), `lift_atomic_test` (`ok`), `test_lifter_patches.py` (`0002–0006` PASS), and full 11-module re-lift (`94,560` functions, `0` reachable unimplemented sites). Elided/narrowed **51.9%** of all `469,585` flag-writing ops (`33.2%` dead `0x0`, `18.8%` partial), cutting Pass 2 `.text` by **`-4.18 MB` (`116,956,896 → 112,780,436` bytes, `-3.57%`)**.
  * **Track 2 (`0050`, `gl::Context` + `GlesDevice` + `hle::CallThunk`):**
    * Added ARM64 NEON `ToArgb` paths for `ALPHA`/`LUMINANCE`/`LUMINANCE_ALPHA` + hoisted quantized LUT path (`ToArgb` weight dropped `-74%`: `11.42% → 3.62%`), NEON `vminq_u16`/`vmaxq_u16` dense-range `[lo..hi]` fast path in `DrawElements` skipping the 256 KB `remap_` table + sequential `DrawVertices` gather (`gl_draw_test` & `gl_texture_test` `0` failures; `DrawElements` dropped out of Top 15).
    * Skipped CPU `world_view`/`proj` AABB projection (`31.5M` verts) and CPU vertex/normal baking (`16.4M` verts) on 3D perspective lit meshes (`!use_fast1_unlit`, opt-in old behavior via `REFROZEN_BAKE_3D_LIT=1`) + NEON `vaddq_u16` index offset in `GlesDevice::DrawImpl`, shifting 3D lit transform to Mali-G31 VS and cutting Core 0 staging `st` by **`~60%`** (`4.3 → 1.6 ms` LostTemple, `6.2 → 2.6 ms` DotA AI) while keeping Core 1 `rt` well below Core 0 (`wait=0.0 ms`).
    * Split `hle::CallThunk` into a lean ~18-insn fast path when `!g_trace && !stall::g_on && !g_watchdog_enabled && !s->graphics` (skipping `t_wd_hle_*` TLS-init-guard branches and `Rd32(c.esp)`).
  * **Track 3 (`src/replaced.cpp`, `config/{mss32,game}.manifest`):**
    * Replaced `static const bool` guard-variable init in `FastHotspotsEnabled()`/`VerifyReplacedEnabled()` (`29M` calls) with startup-initialized globals (`[[gnu::always_inline]]`).
    * Added 3 100% pure-integer Online-safe always-on replacements: `Mss32.dll` `f_2113D205` (`SS_copy`, ARM64 NEON `vshrq_n_s32`+`vqmovn_s32`, **`64/64 PASS 0 diff`**), `Mss32.dll` `f_2113D047` (`SS_flush/scale`, ARM64 NEON `vmull_n_s32`+`vshrn_n_s64`, **`64/64 PASS 0 diff`**), and `game.dll` `f_6F4A8240` (spatial grid visitor).
  * **Track 4 (Weighted PGO `10× Gameplay + 1× Loading`, `game/pgo/r36h_weighted_p13.profdata`):**
    * Captured separate Loading-only (`10` `.profraw`) + Gameplay-only (`10` `.profraw`, DotA AI dismissed with periodic `key Space` in `REFROZEN_TEST_INPUT`) profiles on `/roms`, merged `10× Gameplay + 1× Loading` (`96,495` funcs), regenerated `config/r36h_hot_tus.cmake` (Top 68 Gameplay TUs, `81.05%` lifted weight across `7,056` active lifted funcs) and `config/r36h_hot_order.txt` (Top 450 Gameplay symbols) strictly from `p13_gameplay.profdata`, and dumped `game/pgo/p13_all_funcs.txt` (`7,418` active funcs; total gameplay block count dropped `-19.1%`: `2.61B → 2.11B`).
    * Rebuilt Pass 2 (`0` hash mismatches on `src/replaced.cpp` and all hot runtime paths) and atomic-deployed `refrozen` + 4 runtime DSOs.
  * **Live R36H Verified Final Result (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, screenshots `intro.bmp`/`lt.bmp`/`dota.bmp` verified):**
    * **`(4)LostTemple.w3x` Gameplay**: **`28.2–29.7 ms` (median `29.0 ms` = `34.5 FPS`, peak `40.7 FPS` at `24.6 ms`!)** (`-4.0 ms` / `+13.8%` FPS vs Phase 12C `33.0 ms`), `st = 1.6 ms`, `rt = 19.2–19.8 ms` (`wait=0.0 ms`), Load `52s`, `VmRSS = 530.5 MB`, `VmSwap = 0`.
    * **`DotA AI v6.90G` Load & Gameplay**: Load **`99s`** (`-3s` vs Phase 12C `102s`, `-65s` vs Phase 11B); Gameplay **`37.8–46.5 ms` (median `40.5–41.0 ms` = `24.4–24.7 FPS`, peak `26.5 FPS` at `37.8 ms`!)** (`-2.5 ms` / `+6.2%` FPS vs Phase 12C `43.0 ms`), `st = 2.6 ms`, `rt = 30.2–32.2 ms` (`wait=0.0 ms`), `VmRSS = 580.7 MB`, `VmSwap = 0`.
    * **Steady Main Menu**: **`20.3–21.7 ms` (`46.1–49.3 FPS`)**, `st = 1.2–1.3 ms`, `rt = 20.4–21.6 ms`, `VmRSS = 302.9 MB`, `VmSwap = 0`.
    * **Intro 3D Icecrown**: **`16.7–17.4 ms` (`57.5–59.9 FPS`)**, `st = 0.6 ms`.
* **Phase 14 Core 0 Final Push toward GPU Core 1 Ceiling (`0051`, `src/replaced.cpp`, `config/{game,mss32}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **Track 1 & 3 Native Replacements (`9` functions across `game.dll` + `Mss32.dll` covering `7.96%` gameplay weight + `RawPcmBuf` eliminating `0.56%` `std::vector<int16_t>::_M_default_append`, selective re-lift of only 16 `gen_*.cpp` TUs):**
    * **5 Pure-Integer Bit-Exact Online-Safe (always-on, `64/64 PASS 0 diff` each):** `f_6F356240` (minimap fog-of-war 256×256 alpha blitter, `1.67%`), `Mss32.dll` `f_2113A432` (16-bit mono PCM resampler + stereo volume mixer, `1.21%`), `f_6F5083C0` (render-batch sort comparator, `0.82%`), `f_6F406B00` (2D fog-of-war visibility bitmask loop via ARM64 NEON 8×`uint16_t`, `0.61%`), `f_6F513690` (48-byte `rep movsd` matrix copy, `0.50%`).
    * **4 `REFROZEN_FAST_FP=1`-gated (with `*_lifted` fallback, `64/64 PASS 0 diff` / `max_diff=0` each):** `f_6F00C910` (3×3→4×3 float matrix copy + zero row 3, `1.03%`), `f_6F719ED0` (6-plane frustum-AABB cull test, `0.78%`), `f_6F4B5050` (4×4 float matrix multiply via ARM64 NEON `vfmaq_laneq_f32`, `0.78%`), `f_6F5268D0` (4×3→4×4 float matrix expand, `0.58%`).
    * Replaced `std::vector<int16_t> pcm` in `FastMp3State` with uninitialized `RawPcmBuf` (eliminating `11.82M` iterations of `_M_default_append`).
  * **Track 2 & 3 Runtime (`0051`, `gl::Context` + `GlesDevice` + `recomp::DispatchFallback`):**
    * Added ARM64 NEON 16-pixel exact quantization in `gl::Context::ToArgb` for `RGBA4`/`RGB4`/`RGB5_A1`/`RGB5` (cutting `ToArgb` `-83.2%`: `76.54M → 12.87M`, `max 37.66M → 2.30M`), unrolled 4-vert contiguous `DrawVertices` 36-byte lit + NEON `vqtbl1q_u8` 24-byte RGBA→ARGB swizzle (`gl_draw_test` & `gl_texture_test` `0 failures` directly on R36H ARM64).
    * Packed `Fast1VsLitUniforms` directly into `sl.vs_ubos` for 3D perspective lit draws (`!bake_verts`), skipping 1,504-byte stack zero-init, `HashBytes` (`35.9M → 17.1M` max iters), `q_vs_cache_` scan, and double `memcpy` (`GlesDevice::DrawImpl` weight `-32.2%`: `174.49M → 118.30M`).
    * Replaced `[[gnu::cold]] DispatchSlow` with a flat contiguous `recomp::FastRange g_sec_ranges[32]` table (sorted descending by code size) inlined into `DispatchFallback`, cutting secondary-module dispatch weight `-40.7%` (`42.81M → 25.38M`, zero `lifted.h` changes).
  * **Track 4 (Weighted PGO `10× Gameplay + 1× Loading`, `game/pgo/r36h_weighted_p14.profdata`):**
    * Captured 20 fresh `.profraw` files (`10` Loading + `10` Gameplay across LostTemple + DotA AI) on `/roms`, merged `10× Gameplay + 1× Loading`, regenerated `config/r36h_hot_tus.cmake` (Top 68 Gameplay TUs, **`97.35%` lifted coverage** across `7,082` active lifted funcs) and `config/r36h_hot_order.txt` (Top 450 Gameplay symbols) strictly from `p14_gameplay.profdata`, and dumped `game/pgo/p14_all_funcs.txt` (total gameplay block count **`2.11B → 1.86B`, `-11.9%`**).
    * Rebuilt Pass 2 (`0` hash mismatches on `src/replaced.cpp` and all hot runtime/lifted paths; `.text = 112.87 MB`) and atomic-deployed `refrozen` + 4 runtime DSOs.
  * **Live R36H Verified Final Result (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, screenshots `intro.bmp`/`dota.bmp` verified):**
    * **`(4)LostTemple.w3x` Gameplay**: **`24.4–26.8 ms` (median `25.7–26.0 ms` = `38.5–38.9 FPS`, peak `41.0 FPS` at `24.4 ms`!)** (`-3.1 to -3.3 ms` / `+12.2%` FPS vs Phase 13 `29.0 ms`), Load **`49s`** (`-3s`), `VmRSS = 517.2 MB`, `VmSwap = 0`.
    * **`DotA AI v6.90G` Gameplay**: steady early-game **`34.9–45.5 ms` (median `38.3–40.4 ms` = `24.8–26.1 FPS`, peak `28.7 FPS` at `34.9 ms`!)** (`-2.2 ms` / `+6.1%` FPS, peak `+2.2 FPS` vs Phase 13 `40.5–41.0 ms`), `VmRSS = 568.1 MB`, `VmSwap = 0`.
    * **Steady Main Menu**: **`20.1–21.1 ms` (`47.4–49.8 FPS`)**, `VmRSS = 290.7 MB`, `VmSwap = 0`.
    * **Intro 3D Icecrown**: **`16.8 ms` (`59.5 FPS` — 60 FPS lock)**.
* **Phase 15 Core 0 GL/GLES + `game.dll` + Audio/NEON Pass 3 (`0052`, `src/replaced.cpp`, `config/game.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **Track 1 (`game.dll` Hotspots, `10` functions covering `7.04%` gameplay weight, selective re-lift of only 7 `gen_*.cpp` TUs):**
    * **6 Pure-Integer / Exact-Semantics Online-Safe (always-on, `64/64 PASS 0 diff` on all exercised):** `f_6F6EEEF0` (deterministic SW float sub sharing `SwFloatAddBits`), `f_6F483E70` (deterministic SW-float clamp/interp inlining `SwFloat*` helpers), `f_6F4D8550` (`fld [ecx+0x94]; ret` direct x87 fast path), `f_6F5272D0` (48-byte `rep movsd` store), `f_6F5086D0` (IEEE-754 exact render-sort comparator), `f_6F50D130` (matrix stack push+copy+`f_6F50D020`+pop).
    * **4 `REFROZEN_FAST_FP=1`-gated (with `*_lifted` fallback, `64/64 PASS err=0 / 0 diff` each):** `f_6F512D40` (#1 remaining `game.dll` hotspot, `2.19%` — bone/node pivot + matrix-stack translation update), `f_6F747450` (terrain tile/cell lookup with exact `double` constants `0x6F8763A8`/`0x6F875120`/`0x6F981A38`), `f_6F50D240` (matrix stack push+scale flag+copy+dispatch+pop), `f_6F50C610` (skeletal bone matrix averaging via ARM64 NEON `3 × float32x4` with `double` `0.5`/`1/3` constants).
  * **Track 2 (`0052`, `GlesDevice::DrawImpl` + `gl::Context::Light`/`DrawVertices`):**
    * Cached `DecodeFvf(fvf, stride)` (`0.32%`), added O(1) `Mtex` VS UBO cache (`proj`/`viewport`/`flip` direct compare, bypassing 368-byte stack zero-init + `HashBytes` + `q_vs_cache_` scan on unchanged UI draws), vectorized `emit_indices_from` with ARM64 NEON `vminq_u16`+`vaddq_u16`, and hoisted common `use_mtex` vertex-copy fast path out of the per-vertex loop.
    * Deferred `stacks_[0].back()` in `gl::Context::Light` (`0.63%`), replaced `memcmp(16)` with two-`uint64_t` XOR, added ARM64 NEON `vfmaq_laneq_f32` for `POSITION`, and added `contig` NEON + fixed-stride non-contiguous fast paths in `gl::Context::DrawVertices` (`gl_draw_test` at `-O2` & `gl_texture_test` `0 failures` on ARM64).
  * **Track 3 (Audio & Replaced Inner-Loop Tuning in `src/replaced.cpp`, all `64/64 PASS 0 diff`):**
    * Vectorized `f_6F356240` (minimap fog-of-war blitter, `1.78% → 1.29%`) with `row_alpha[256]` caching across repeated `map_y` rows + ARM64 NEON `vld4q_u8`/`vst4q_u8` 16-pixel RGBA alpha scatter.
    * Added ARM64 NEON 2× upsample (`frac_step == 0x80000000`, 22050→44100 Hz, 4 src → 8 stereo dst frames/iter) + hoisted `dp` pointer in `Mss32.dll!f_2113A432`.
    * Converted `Storm.dll!f_150348A0` (`SStrHash`) to single-pass 256-byte `kUpperSlash` LUT Jenkins `lookup2` (eliminating 1 KB `norm` buffer).
  * **Track 4 (Weighted PGO `10× Gameplay + 1× Loading`, `game/pgo/r36h_weighted_p15.profdata`):**
    * Captured 20 fresh `.profraw` files (`10` Loading + `10` Gameplay across LostTemple + DotA AI) on `/roms`, merged `10× Gameplay + 1× Loading`, regenerated `config/r36h_hot_tus.cmake` (Top 68 Gameplay TUs, `96.43%` lifted coverage across `7,457` active lifted funcs) and `config/r36h_hot_order.txt` (Top 450 Gameplay symbols) strictly from `p15_gameplay.profdata`, and dumped `game/pgo/p15_all_funcs.txt` (`7,893` active funcs; all 10 replaced `game.dll` funcs + `gl::Context::Light` + `DecodeFvf` + `emit_indices_from` vanished from Top 25).
    * Rebuilt Pass 2 (`0` hash mismatches on `src/replaced.cpp` and all hot runtime paths; `.text = 113.21 MB`) and atomic-deployed `refrozen` + 4 runtime DSOs.
  * **Live R36H Verified Final Result (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, screenshots `intro.bmp`/`lt.bmp`/`dota.bmp` verified):**
    * **`(4)LostTemple.w3x` Gameplay**: **`24.95 ms` median (`40.1 FPS` — broke 40 FPS median!!, peak `43.1–44.1 FPS` at `22.7–23.2 ms`)** (`-0.8 to -1.1 ms` / `+1.2 to +1.6 FPS` vs Phase 14 `25.7–26.0 ms`), `st = 1.3 ms`, Core 1 `rt = 19.7 ms` (`wait = 0.0 ms`, remaining Core 0 headroom `5.25 ms`), Load **`49s`**, `VmRSS = 522.1 MB`, `VmSwap = 0`.
    * **`DotA AI v6.90G` Gameplay**: **`38.50 ms` median clean (`26.0 FPS`, peak `29.1 FPS` at `34.4 ms`) / `37.40 ms` early-game (`26.7 FPS`, peak `31.7 FPS` at `31.5 ms`)**, `st = 3.0 ms`, Core 1 `rt = 32.2 ms` (`range 31.5–34.5 ms`, `wait = 0.0 ms`, remaining Core 0 headroom `5.2–6.3 ms`), Load **`100s`**, `VmRSS = 563.0 MB`, `VmSwap = 0`.
    * **Steady Main Menu**: **`20.55 ms` median (`48.7 FPS`, peak `50.0 FPS`)**, `VmRSS = 291.1 MB`, `VmSwap = 0`.
    * **Intro 3D Icecrown**: **`16.7–17.1 ms` (`58.5–59.9 FPS` — 60 FPS lock)**.
* **Phase 16 Core 0 Static-Link ThinLTO + FastThunk/Inline Thunk Dispatch + Leaf Hotspots + Hybrid 3D-Only Render Scale (`0053`, `CMakeLists.txt`, `src/replaced.cpp`, `config/{game,storm}.manifest`, `ports/{Refrozen.sh,refrozen.cfg}`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **Track 1A (`0053`, `CMakeLists.txt`, `tools/x86recomp`):**
    * Switched all 6 core runtime libraries (`recomp_image`, `recomp_x87`, `recomp_hlsl`, `recomp_gfx`, `recomp_runtime`, `recomp_opengl`) to `STATIC` on `RECOMP_GFX_GLES_ONLY` builds (linking `recomp_runtime` and `recomp_opengl` with CMake `WHOLE_ARCHIVE` so all HLE `Registrar` initializers run; guarded `kernel32.cpp` PGO flush/reset under `#ifndef RECOMP_STATIC_RUNTIME` to prevent `%m` counter doubling) and enabled cross-TU `-flto=thin` across all runtime + top 68 hot lifted TUs + `src/replaced.cpp` in Pass 2 (eliminating all PLT/GOT overhead and runtime `.so` deployments).
    * Added inline thunk range check (`target - 0x7F000000u < 0x00100000u`) in `lifted.h` (cutting `DispatchFallback` `-55%`: `31.74M → 14.14M`) and flat 16-byte `FastThunk` table (`fn` acquire + precomputed `esp_pop` + combined slow-flag branch) in `hle.cpp` (cutting `CallThunk` weight `-49%`: `32.51M → 16.55M`, 1 basic block/call).
  * **Track 1B (`src/replaced.cpp`, `config/{storm,game}.manifest`, selective re-lift of 5 `gen_*.cpp` TUs):**
    * Replaced 5 high-ROI leaf/loop hotspots (4 pure-integer Online-safe always-on: `Storm.dll!f_15001000` CRC32, `game.dll!f_6F4C8520` 4-byte key hash, `f_6F759D60` 2D fog-of-war tile sync, `f_6F47DA10` 2D spatial grid cell visitor; plus `REFROZEN_FAST_FP=1`-gated `f_6F74CAB0` terrain fog/cell lookup) — all live-exercised functions shadow-verified **`64/64 PASS 0 diff`**.
  * **Track 2 (`0053`, `gles_device.cpp`, `ports/{Refrozen.sh,refrozen.cfg}`):**
    * Implemented **Hybrid 3D-Only Render Scale (`hybrid_3d_bb_`)** when `REFROZEN_RENDER_SCALE < 0.999` (e.g. `0.75` = `480×360` 3D; opt-out via `REFROZEN_HYBRID_SCALE=0`): renders 3D perspective draws into scaled `bb_fbo_`, invalidates `bb_fbo_` depth/stencil (`glInvalidateFramebuffer`), blits `bb_tex_` → `FBO 0` via `GL_LINEAR` on the first 2D/UI draw (`lay.pos_kind == 1 || fabs(proj_[15]) > 0.5f`), and renders all 2D UI/HUD/text/minimap/OSD directly onto `FBO 0` at sharp native `640×480` (with zero-overhead `direct_bb_` preserved verbatim at `render_scale = 1.0`). Exposed `render_scale` in `ports/refrozen.cfg` (default `1.0`) and `ports/Refrozen.sh`.
  * **Track 3 (Weighted PGO `10× Gameplay + 1× Loading`, `game/pgo/r36h_weighted_p16.profdata`):**
    * Captured fresh Loading-only + Gameplay-only `.profraw` sets on `/roms`, merged `10× Gameplay + 1× Loading`, regenerated `config/r36h_hot_tus.cmake` (Top 68 Gameplay TUs, `96.51%` lifted coverage across `7,491` active lifted funcs) and `config/r36h_hot_order.txt` (Top 450 Gameplay symbols including statically linked `GlesDevice::DrawImpl`/`gl::Context::DrawVertices`/`hle::CallThunk`), dumped `game/pgo/p16_all_funcs.txt` (`1.86B` total gameplay block count), and rebuilt Pass 2 (`0` hash mismatches on `src/replaced.cpp`, all 242 lifted TUs, and all hot runtime paths; single 122 MB static-runtime binary).
  * **Live R36H Verified Final Result (`performance` governor, Online-Ready 100%, `err=0x0`, `VmSwap = 0`, screenshots `lt_10.bmp` & `lt_075.bmp` visually verified — razor-sharp `640×480` UI on both):**
    * **`DotA AI v6.90G`**: Load **`95s`** (`-5s` vs Phase 15 `100s`!); `1.0` Native: **`35.95 ms` median (`27.8 FPS`!! `+1.8 FPS` / `-2.55 ms` vs Phase 15 `38.50 ms`, peak `31.2 FPS` @ `32.1 ms`)**, `st = 3.1 ms`, Core 1 `rt = 32.4 ms`, `wait = 0.0 ms`, `VmRSS = 577.8 MB`; `0.75` Hybrid 3D-Only: **`37.30 ms` (`26.8 FPS`, peak `33.6 FPS` @ `29.8 ms`)**, Core 1 `rt = 28.2 ms` (**`-4.2 ms` GPU savings**), `wait = 0.0 ms`.
    * **`(4)LostTemple.w3x`**: Load **`48–49s`**; `1.0` Native: **`24.70 ms` median (`40.5 FPS`, peak `43.3–44.6 FPS` @ `22.4–23.1 ms`)**, `st = 1.3 ms`, Core 1 `rt = 19.8 ms`, `wait = 0.0 ms`, `VmRSS = 534.8 MB`; `0.75` Hybrid 3D-Only: **`24.60 ms` median (`40.7 FPS`, peak `45.2 FPS` @ `22.1 ms`)**, `st = 1.4 ms`, Core 1 `rt = 17.3 ms` (**`-2.5 ms` GPU savings**), `wait = 0.0 ms`.
    * **Steady Main Menu**: `1.0` Native: `20.60 ms` (`48.5 FPS`, peak `50.0 FPS`, `VmRSS = 296.2 MB`); `0.75` Hybrid 3D-Only: **`17.10 ms` (`58.5 FPS`, peak `61.0 FPS` @ `16.4 ms` — `+10.0 FPS`!)**, `VmRSS = 295.1 MB`.
    * **Intro 3D Icecrown**: `1.0` Native: `17.0 ms` (`58.8 FPS`); `0.75` Hybrid 3D-Only: **`15.4–16.7 ms` (`~60 FPS` lock)**.
* **Phase 17 Pure Map Loading Screen Optimization + Combined `3:1` Weighted PGO & Loading ThinLTO (`0054`, `src/replaced.cpp`, `config/{game,storm}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **Track 17A Live Loading Profile (`p16_loading.profdata` + `135` live `gdb` wall-clock samples on `DotA AI v6.90G`):**
    * Self-PC breakdown: `game.dll` `52.6%`, `libc/kernel/other` `25.2%`, `Storm.dll` `16.3%`, `msvcr80.dll` `4.4%`, `recomp_runtime` `1.5%`.
    * Three verified wall-clock bottlenecks: (1) `GlesDevice::Present()` → `SubmitCurrentSlot` → `pthread_cond_wait` = **`5.9%` (`~5.6s`)** on 240 loading-bar frames; (2) `GuestMemory::Decommit` (`mmap64` per 4 KB page!) + `Commit` (`mprotect`) = **`5.2%` (`~5.0s`)**; (3) `ReadFile` I/O = **`0/135` samples (`< 0.7%`, `< 1s`)** → Track 17D (`ReadFile` buffering) skipped data-driven!
  * **Track 17B (`0054`, `gles_device.cpp` + `guest_memory.cpp`, 100% Online-Safe):**
    * **Loading-Bar VSync Throttle (`gles_device.cpp`, opt-out via `REFROZEN_NO_LOAD_THROTTLE=1`):** Throttles `SDL_GL_SwapWindow` to `~8.3 Hz` (`120 ms` interval) ONLY on 2D-only loading frames (`0 < draws <= 24 && draws_f1_lit == 0 && draws_uber == 0`), keeping all texture create/upload/destroy ops intact and zero impact on Intro 3D (`l >= 13`), Main Menu (`l >= 14`), or Gameplay (`l >= 100`). Cut loading frames `240 → 150` with `0` VSync stalls.
    * **Coalesced `GuestMemory::Decommit` (`guest_memory.cpp`):** Replaced per-4 KB-page `mmap()` loop + redundant `memset(0)` with a single coalesced `mmap(base_ + s, e - s, PROT_NONE, MAP_FIXED)` on 4 KB Linux hosts (and contiguous run coalescing on 16 KB macOS hosts), eliminating thousands of `mmap` syscalls and TLB shootdowns during Storm `VirtualFree` bursts.
  * **Track 17C (`src/replaced.cpp`, `config/{storm,game}.manifest`, selective re-lift of only 14 `gen_*.cpp` TUs):**
    * Replaced **15 pure-integer bit-exact Online-safe loading hotspots** (all live-exercised shadow-verified **`64/64 PASS 0 diff`, `P17C_MISMATCH=0`**):
      * **`Storm.dll` (5):** `f_150175E0` (MPQ `HashString`, eliminating `f_78152C8F` `toupper` `81.1M` + `31.6M` `DispatchFallback` calls), `f_15033C60` (`SStrCmp` — **verified gotcha:** returns raw `int(a) - int(b)` like `msvcr80!strncmp`, NOT `-1/0/+1`!), `f_15034150` (`SStrPrintf`) + `f_150340F0` (`SStrVPrintf`) calling `FastVsnprintf32` directly (`-5.17M` `DispatchFallback`), `f_15034440` (`SStrHashHT`, `9.7M` calls).
      * **`game.dll` (10):** `f_6F6F3AB0` (type-name matcher, `-16.6M` `SStrCmp` `DispatchFallback`), `f_6F706B40` (`TSHashTable::Ptr` inlining `FastSStrHash` + `AsciiStrnicmp`, cutting `f_150348A0` `-43.8%` & `f_15033CA0` `-79.4%`), `f_6F6FA2A0` (stride-`0x18` linear scan, `95M` iters), `f_6F00B3A0` + `f_6F00B890` (standard big-endian SHA-1), `f_6F4C8820` (SLK string cell getter), `f_6F4C8DC0` + `f_6F4C9340` (SLK `C;Y;X;K` parser inlining `atoi`), `f_6F458790` (JASS lexer `NextChar`, `12.1M` calls), `f_6F4492B0` (`TSGrowableArray::Reserve` via `memcpy`).
    * Cut `DispatchFallback` loading block counts **`-48.4%`** (`283.5M → 146.4M`) and total loading blocks **`-10.2%`** (`4.64B → 4.16B`).
  * **Track 17E (Combined Phase 17 + 18: `3:1` Weighted PGO + Top 15 Loading-only TUs in ThinLTO, `game/pgo/r36h_weighted_p17.profdata`):**
    * Merged `--weighted-input=3,p17_gameplay.profdata --weighted-input=1,p17_loading.profdata` (`p17_gameplay.profdata`, `p17_loading.profdata`, `p17_loading_funcs.txt`, `p17_all_funcs.txt` all archived).
    * Promoted **Top 68 Gameplay TUs (`96.61%` gp)** + **Top 15 Loading-only TUs** (`gen_game_159/098/160/158/133/053/052/069/091/134/060`, `gen_storm_001/002`, `gen_msvcr80_002/003` — lifting loading ThinLTO coverage **`88.32% → 98.81%`**!) while keeping `config/r36h_hot_order.txt` strictly **Top 450 Gameplay-Only symbols** so gameplay L1I layout stays intact. Rebuilt Pass 2 (`0` hash mismatches across all 242 lifted TUs, `src/replaced.cpp`, and hot runtime paths; `122 MB` static binary).
  * **Live R36H Verified Final Result (`640×480` native `render_scale = 1.0`, `performance` governor, Online-Ready 100%, `err=0x0`, `VmSwap = 0`, screenshots `intro.bmp`/`lt.bmp`/`dota.bmp` visually verified):**
    * **`DotA AI v6.90G`**: Load **`95s → 76.00s` (`-19.0s` / `-20.0%`!, `-88s` / `-53.7%` vs Phase 10 `164s`)**; Gameplay **`35.90 ms` median (`27.9 FPS`, peak `31.2 FPS` @ `32.1 ms` — `+0.1 FPS` faster than Phase 16!)**, `VmRSS = 590.9 MB`.
    * **`(4)LostTemple.w3x`**: Load **`48–49s → 42.35s` (`-6.2s` / `-12.8%`)**; Gameplay **`23.60 ms` median (`42.4 FPS`, peak `50.0 FPS` @ `20.0 ms` — `+1.9 FPS` faster than Phase 16!)**, `VmRSS = 535.2 MB`.
    * **Steady Main Menu**: **`20.40 ms` median (`49.0 FPS`, peak `52.4 FPS` — `+0.5 FPS` faster!)**, `VmRSS = 297.6 MB`.
    * **Intro 3D Icecrown**: **`17.50 ms` median (`57.1 FPS`, peak `58.5 FPS`)**.
* **Phase 18 Map Loading Round 2 — Top Unreplaced Loading Hotspots + RK3326 ARMv8 HW `sha1`/`crc32` + NEON/Fast Inner Loops + Fresh `3:1` Weighted PGO (`src/replaced.cpp`, `config/{game,storm}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **RK3326 Hardware Extension Discovery (VERIFIED via `/proc/cpuinfo`):** RK3326 Cortex-A35 exposes `fp asimd evtstrm aes pmull sha1 sha2 crc32` (`HWCAP_SHA1`, `HWCAP_CRC32`), enabling runtime-gated `__attribute__((target("+crypto")))` ARMv8 `sha1` (`vsha1cq_u32`/`vsha1pq_u32`/`vsha1mq_u32`/`vsha1h_u32`/`vsha1su0q_u32`/`vsha1su1q_u32`) and `__attribute__((target("+crc")))` IEEE CRC32 (`__crc32d`/`w`/`h`/`b`) with automatic scalar fallback.
  * **Track 18A (`src/replaced.cpp`, `config/{game,storm}.manifest`, selective re-lift of only 6 `gen_*.cpp` TUs):**
    * Replaced 8 top unreplaced loading hotspots covering `~21%` of Phase 17 loading block counts (all live-exercised shadow-verified **`64/64 PASS 0 diff`** / `f_6F75C550` **`16/16 PASS max_err=0`**, `0` Phase 18 mismatches):
      * **`game.dll` (6):** `#1 f_6F75C550` (`8.56%`, mesh/terrain normal smoother, `REFROZEN_FAST_FP=1`-gated with `*_lifted` fallback — completely vanished from Top 25!), `#8 f_6F45FF30` (`2.73%`, JASS Flex DFA `yylex`, inlining `f_6F458790` `NextChar` when `vtable[0]==0x6F458790` to eliminate `12.1M` `Dispatch` calls), `#14 f_6F4A0E80` (`1.39%`, 2D pathing/grid check), `#15 f_6F4CB3F0` + `#18 f_6F4CB320` (`1.97%`, SLK cell getters inlining `FastAtoiC`), `#21 f_6F7E1059` (`0.79%`, `__security_check_cookie`).
      * **`Storm.dll` (2):** `#4 f_1503F630` (`4.69%`, zlib 1.1.x `inflate_fast`) and `#17 f_1503F4F0` (`0.91%`, zlib `inflate_flush` via `std::memcpy`), both 100% pure-integer bit-exact Online-safe.
  * **Track 18B (`src/replaced.cpp`, all `64/64 PASS 0 diff`):**
    * Upgraded `Sha1TransformNative` (`1.96%` → vanished from Top 25!) to ARMv8 HW `sha1` (`+crypto`) and `Storm.dll!f_15001000` (`0.49%` → vanished!) to ARMv8 HW IEEE `crc32` (`+crc`).
    * Upgraded `f_6F6FA2A0` (`4.55%`, stride-`0x18` scan) to 4× unrolled ARM64 NEON `vceqq_u32` (`-74.4%` block count: `189.5M → 48.5M`), and `f_6F706B40` (`TSHashTable::Ptr`) to boolean `AsciiStricmpEq` (`-15.4%`: `319.8M → 270.5M`).
  * **Track 18C (`3:1` Weighted PGO `game/pgo/r36h_weighted_p18.profdata`):**
    * Captured fresh Loading-only + Gameplay-only `.profraw` sets on `/roms`, merged `3:1` (`--weighted-input=3,p18_gameplay.profdata --weighted-input=1,p18_loading.profdata`), cutting total loading block sum **`-16.4%`** (`4.16B → 3.48B`).
    * Regenerated `config/r36h_hot_tus.cmake` (Top 68 Gameplay TUs `96.64%` gp + Top 15 Loading-only TUs lifting loading ThinLTO coverage `82.02% → 98.19%`) and `config/r36h_hot_order.txt` (strictly Gameplay-only Top 450 symbols), rebuilt Pass 2 (`123 MB` static binary, `0` hash mismatches across all lifted TUs, `src/replaced.cpp`, and hot runtime paths; only the expected 1 mismatch in `GlesDevice::Present` due to `#ifdef REFROZEN_PGO_GENERATE`), and atomic-deployed via `zstd -9 -T0` + `scp -q`.
  * **Live R36H Verified Final Result (`640×480` native `render_scale = 1.0`, `performance` governor, Online-Ready 100%, `err=0x0`, `VmSwap = 0`, screenshots `intro.bmp`/`lt.bmp`/`dota.bmp` visually verified):**
    * **`DotA AI v6.90G`**: Load **`76.00s → 68.94s` (`-7.06s` / `-9.3%`; `-95.1s` / `-58.0%` vs Phase 10 `164s`)**; Gameplay **`36.55 ms` median (`27.4 FPS`, peak `30.5 FPS` @ `32.80 ms`, `-0.5 FPS` vs Phase 17 within guardrail)**, `VmRSS = 591.6 MB`.
    * **`(4)LostTemple.w3x`**: Load **`42.35s → 40.17s` (`-2.18s` / `-5.1%`)**; Gameplay **`24.00 ms` median (`41.7 FPS`, peak `48.5 FPS` @ `20.60 ms`, `-0.7 FPS` vs Phase 17 within guardrail)**, `VmRSS = 536.2 MB`.
    * **Intro 3D Icecrown**: **`17.40 ms` median (`57.5 FPS`, peak `59.2 FPS` — `+0.4 FPS` faster!)**.
    * **Steady Main Menu**: **`23.70 ms` median (`42.2 FPS`, peak `50.5 FPS` @ `19.80 ms`)**, `VmRSS = 299.3 MB`.
* **Phase 19 Wall-Clock Audit, Loading + Gameplay Hotspots, Latent `f_6F7B5F20` Double Fix, Fresh `3:1` Weighted PGO & Default vs Max Settings A/B (`src/replaced.cpp`, `config/{game,storm,msvcr80}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`):**
  * **Track 19A Wall-Clock Audit (VERIFIED via 120-sample single-session `gdb` during live DotA AI load on R36H):**
    * Self-PC breakdown (240 `#0` records): `recomp::gen::*` ~75%, `libc.so.6` 13.3%, `libmali` 8.3%, `libjpeg` 2.5%. Top lifted self-PCs: `f_6F464460` (JASS Bison `yyparse`, 28), `f_6F712430` (16), `f_6F6FDC80` (10), `f_15034150` (8), `f_15025F30` (8), `f_6F4D23E0` (4). Confirms remaining DotA AI load time is spread across Bison JASS parsing, GLES shader/texture compile in `libmali`, and `libc` allocator/memcpy rather than a single unreplaced leaf.
  * **Track 19A & 19B Native Replacements & Inner-Loop Upgrades (selective re-lift of only 7 `gen_*.cpp` TUs; all live-exercised shadow-verified `64/64 PASS 0 diff` / `f_6F7B6DC0` `max_err<=1e-4`, `0` Phase 19 mismatches):**
    * **Loading hotspots (7 new + 2 inner-loop upgrades):** `game.dll` `f_6F74CC90` (`REFROZEN_FAST_FP=1`), `f_6F4D23E0` (INI parser), `f_6F6D98E0` (direct `c.fs_base` TEB `TlsGetValue` + `GetLastError`, eliminating `8.6M` `Dispatch`/`CallThunk` + `12.9M` `CurrentThread()` calls), `f_6F7523C0` (`REFROZEN_FAST_FP=1`); `Storm.dll` `f_1503EEB0` (`huft_build`), `f_1500D240` (MPQ Wave ADPCM 16-bit); `msvcr80.dll` `f_78144ED0` (`strstr`). Accelerated `FastSStrHash` (`f_150348A0` / `f_6F706B40`, `-22.2%` blocks) with page-safe ARM64 NEON 16-byte load + branchless uppercase/slash + NUL detection, and `f_1503F630` (`inflate_fast`, `-26.4%` blocks) with `uint64_t` bit-buffer + 32-bit unaligned refill gated on `n >= 14u` (preserving exact loop-exit parity with `while (m >= 258 && n >= 10)`).
    * **Gameplay hotspots & latent Phase 10 bug fix:** Upgraded `f_6F7B5F20` to **100% native miss path** (eliminating `f_6F7B5F20_lifted` `1.69%` gameplay weight) and fixed a latent Phase 10 bug where `0x6F985BC0` (`1.0/1024.0`) was read as `float` (`0.0f` from low 32 bits) instead of 64-bit `double`, which had forced every spatial light lookup to `bucket=0` cache misses! Also replaced `f_6F7B6DC0` (`REFROZEN_FAST_FP=1`, 6-plane frustum extract + normalize).
  * **Track 19C (`3:1` Weighted PGO `game/pgo/r36h_weighted_p19.profdata`):**
    * Captured fresh Loading-only + Gameplay-only `.profraw` sets on `/roms`, merged `3:1`, cutting total loading block sum `-4.9%` (`3.48B → 3.31B`) and `DispatchFallback` loading `-18.2%`, while `f_6F7B5F20_lifted`/`f_6F7B6DC0` completely vanished from Top 14 gameplay. Regenerated `config/r36h_hot_tus.cmake` (`83` TUs: Top 68 GP `96.56%` + Top 15 Loading-only `83.36% → 97.92%`) and `config/r36h_hot_order.txt` (Gameplay-only Top 450), rebuilt Pass 2 (`123 MB`, `0` hash mismatches in lifted/replaced/hot runtime).
  * **Live R36H Verified Final Results — Default vs Max Settings A/B (`640×480` native `render_scale = 1.0`, `performance` governor, Online-Ready 100%, `err=0x0`, `VmSwap = 0.0 MB`, zero-overhead bash benchmark harness, all 4 screenshots `lt_default`/`dota_default`/`lt_max`/`dota_max` visually verified):**
    * **`(4)LostTemple.w3x` Default:** Load **`40.17s → 39.09s` (`-1.08s`, first time `< 40s`!)**; Gameplay **`23.80 ms` median (`42.0 FPS`, peak `48.3 FPS` @ `20.70 ms`, `+0.3 FPS` vs Phase 18)**, `rt = 8.00 ms`, `VmRSS = 515.3 MB`.
    * **`DotA AI v6.90G` Default:** Load **`68.94s → 68.45s` (`-0.49s`)**; Gameplay **`34.80–35.15 ms` median (`28.4–28.7 FPS`, peak `31.1–31.2 FPS` @ `32.00–32.20 ms` — `+1.0 to +1.3 FPS` faster than Phase 18 `27.4 FPS`!)**, `rt = 10.80–10.90 ms`, `VmRSS = 564.1–565.7 MB`.
    * **`(4)LostTemple.w3x` Max Settings** (High Model/Anim/Texture/Particles/Lights/Spells + Unit Shadows On + Occlusion On): Load **`38.89s`**; Gameplay **`26.80 ms` median (`37.3 FPS`, peak `46.1 FPS` @ `21.70 ms`, `-4.7 FPS` / `+3.00 ms` vs Default)**, `rt = 8.35 ms` (`+0.35 ms` GPU), `VmRSS = 469.9 MB`, `VmSwap = 0.0 MB`, `err=0x0`.
    * **`DotA AI v6.90G` Max Settings:** Load **`68.18s`**; Gameplay **`39.05 ms` median (`25.6 FPS`, peak `29.3 FPS` @ `34.10 ms`, `-2.8 to -3.1 FPS` / `+3.9–4.25 ms` vs Default)**, `rt = 11.60 ms` (`+0.80 ms` GPU), `VmRSS = 548.6 MB`, `VmSwap = 0.0 MB`, `err=0x0`.
    * **Key Takeaway:** Max Settings at native `640×480` adds virtually zero load time and only `+0.35–0.80 ms` GPU `rt` on Mali-G31 (most of the `+3.0–3.9 ms` cost is Core 0 CPU shadow/LOD/particle submission), keeping both maps smoothly playable (`37.3 FPS` / `25.6 FPS`) with crisp unit shadows and zero GL errors.
  * **Unit Shadows A/B (`DotA AI v6.90G`, Native `640×480` `render_scale = 1.0`, Performance/Low baseline, `occlusion = 00000000`, `err=0x0`, `VmSwap = 0 kB`, screenshots visually verified):**
    * **`shadows_off` (`unitshadows = 00000000`):** Load **`69s`**; Gameplay **`37.50 ms` median (`26.67 FPS`, peak `30.86 FPS` @ `32.40 ms`)**, `rt = 10.90 ms`, `draws = 448->250`, `VmRSS = 581.9 MB`.
    * **`shadows_on` (`unitshadows = 01000000`):** Load **`70s`**; Gameplay **`35.60 ms` median (`28.09 FPS`, peak `31.95 FPS` @ `31.30 ms`; no-spike `34.80 ms` / `28.74 FPS`)**, `rt = 10.80 ms` (`-0.10 ms`), `draws = 448->250` (identical frame-by-frame), `VmRSS = 583.1 MB` (`+1.2 MB`).
    * **Visual & Decision Gate:** In the DotA AI tavern selection camera, `dota_shadows_off.bmp` vs `dota_shadows_on.bmp` differ by `0.34%` (`1037/307200` px, zero glitches; mostly baked tavern shadows/wisps, no fighting creeps yet). With zero draw-call overhead and `<= 1.0 FPS` cost (Case A), enabled `unitshadows = 01000000` inside `ports/Refrozen_Config.sh`'s `performance` preset (`Performance (Low + Shadows + 0.75x, DotA)`) so Phantom Assassin Blur Lv.4 shadow remains visible. Deployed and round-trip verified across all 4 presets + `Custom` (R36H restored to `Story High`).
  * **Phase 20 (2026-12-30 — Mid-Game & Fountain Native Replacements + Mid-Game Weighted `3:1` PGO; Native `640×480` `render_scale = 1.0`, `REFROZEN_FPS_CAP = 0`, `err=0x0`, `VmSwap = 0 kB`, 0 pageflip errors, visually verified screenshots):**
    * **Root Cause (Phase 20A `gdb` Profile):** Live mid-game profiling exposed two additive Main-Thread CPU cliffs: (1) Fountain/Spawn 3D Ray-Triangle intersection (`f_6F7B75A0` / `f_6F7B7400` / `f_6F7B7810` = `36.7%` self at Fountain, `18.3%` mid-game), and (2) 3-lane creep-clash Pathfinding/SW-Float + MSVC `eh vector` loops (`f_6F47F1F0`, `f_6F4A6FD0`, `f_6F4A87F0`, `f_6F7E16C5`, `f_6F7E1662`), compounded by early-game PGO leaving mid-game TUs (`gen_game_079`, `gen_game_073`, `gen_game_096`) COLD / `.cold`-split.
    * **Phase 20B Native Replacements (`src/replaced.cpp`, `config/game.manifest`, 4 selectively re-lifted TUs):** Replaced all 8 hotspots (3 `REFROZEN_FAST_FP=1`-gated ray-triangle/ray-mesh functions + 5 bit-exact Online-safe SW-float/pathfinding/MSVC `eh vector` functions), shadow-verified **`64/64 PASS, 0 diff`**.
    * **Phase 20C Mid-Game Weighted PGO (`r36h_weighted_p20.profdata`):** Captured fresh Pass 1 `.profraw` across `DotA v6.83d` (Fountain + 3-lane creep clash, `2×` gameplay weight), `DotA AI v6.90G` (mid-game clash, `1×`), `(4)LostTemple` (`1×`), and Loading (`DotA v6.83d` + `LostTemple`), merged `3× Gameplay + 1× Loading`. Top 68 Gameplay TUs cover **`97.08%`** of lifted gameplay weight (promoting `gen_game_073` #37, `gen_game_079` #39, `gen_game_096` #67 into ThinLTO `-O3`), Top 15 Loading-only TUs boost loading coverage `67.73% → 97.93%`, and `r36h_hot_order.txt` stays strictly Gameplay-only Top 450 symbols (`0` unexpected PGO hash mismatches on `src/replaced.cpp` and hot lifted/runtime paths).
    * **Verified A/B Results (`REFROZEN_FPS_CAP=0`, `render_scale=1.0`, `sha256: 388c1572ed8ca2e4e073a4eed70b1efafa69f909959d08cd5971f2fe88de840e`):**
      * **`DotA v6.83d` Taverns:** `51.2 ms` (`19.5 FPS`) → **`30.0 ms` (`33.33 FPS`, `+70.9%`)**; Load **`68–72s → 67s`**.
      * **`DotA v6.83d` Sentinel Fountain (Pre-Creeps):** `108.9 ms` (`9.18 FPS`) → **`42.2 ms` (`23.70 FPS`, `+158.2%` / `2.58×`)**.
      * **`DotA v6.83d` Mid-Game (Fountain + 3-Lane Creep Clash):** `137.1 ms` (`7.29 FPS`) → **`52.1 ms` (`19.19 FPS` overall; `58.9 ms` / `16.98 FPS` peak clash — `+133–163%` / `2.33–2.63×`)**, `rt = 8.4 ms`, `VmRSS = 541.3 MB`.
      * **`DotA AI v6.90G`:** Load **`75s → 71s`**; Early `59.0 ms` (`17.0 FPS`) → **`46.0 ms` (`21.74 FPS`, `+27.9%`)**; Mid-Game 3-Lane Clash `76.3 ms` (`13.11 FPS`) → **`58.8 ms` (`17.01 FPS` overall; `66.3 ms` / `15.08 FPS` peak clash — `+15.0–29.7%`)**, `rt = 10.5 ms`, `VmRSS = 551.5 MB`.
      * **`(4)LostTemple.w3x`:** Load **`39s`** (`0` regression vs Phase 19 `39.1s`), Gameplay `30.6 ms` (`32.73 FPS`, peak `35.97 FPS` on current active `registry.txt`), `VmRSS = 496.7 MB`. Main Menu: **`54.64 FPS`** (`18.3 ms`), `VmRSS = 279.9 MB`.
  * **Phase 21 (2026-12-30 — Native ARM64 C++ JASS VM Bytecode Interpreter & Core Helpers + Mid-Game Weighted `3:1` PGO; Native `640×480` `render_scale = 1.0`, `REFROZEN_FPS_CAP = 0`, `err=0x0`, `VmSwap = 0 kB`, 0 pageflip errors, visually verified screenshots):**
    * **Root Cause (Phase 21A `gdb` Profile, `game/pgo/p21a_profile.md`):** Fresh post-Phase 20C profiling showed `f_6F45E9D0` (JASS VM bytecode interpreter, `gen_game_099.cpp`) rose to **#1 in `DotA v6.83d` Mid-Game (`5.0%` self / `5.6%` incl, ~2.6 ms/f)** and **#2 at Fountain (`5.0%` self / `6.7%` incl, ~2.1 ms/f)**, with JASS VM & Triggers totaling `8.3%` (`DotA v6.83d`) / `4.7%` (`DotA AI`).
    * **Phase 21B Native Replacements (`src/replaced.cpp`, `config/game.manifest`, 2 selectively re-lifted TUs `gen_game_097.cpp` / `gen_game_099.cpp`):** Replaced 9 always-on, **100% bit-exact Online-Ready** JASS VM functions (`f_6F45E9D0` 42-opcode bytecode interpreter loop, `f_6F45E7A0` `PushVal`, `f_6F45B780` `JassVar::Set`, `f_6F45E600` `PopReg`, `f_6F45E650` `PopVar`, `f_6F45E760` `PushReg`, `f_6F45E570` `GetJumpTarget`, `f_6F44B2C0` `SymTab::GetName`, `f_6F44CBC0` `HashTable::Lookup` with inline `FastSStrHash` and zero-call register writes when `vm_or_0 == 0` — covering ~364M PGO block executions). Shadow-verified under `REFROZEN_VERIFY_REPLACED=1` on BOTH `DotA v6.83d` and `DotA AI v6.90G` (**`64/64 PASS, 0 diff`** across all replaced JASS VM functions).
    * **Phase 21C Mid-Game Weighted PGO (`r36h_weighted_p21.profdata`):** Captured fresh Pass 1 `.profraw` across `DotA v6.83d` (`2×` gameplay), `DotA AI v6.90G` (`1×`), `(4)LostTemple` (`1×`), and Loading (`DotA v6.83d` + `LostTemple`), merged `3× Gameplay + 1× Loading`. Top 68 Gameplay TUs cover **`97.13%`** of lifted gameplay weight, Top 15 Loading-only TUs boost loading coverage `68.82% → 98.27%`, and `r36h_hot_order.txt` stays strictly Gameplay-only Top 450 symbols (`0` PGO hash mismatches on `src/replaced.cpp` and all 242 lifted TUs).
    * **Verified A/B Results (`REFROZEN_FPS_CAP=0`, `render_scale=1.0`, `sha256: 270d08edf91585b151cc14e79b1a30ca42058b2c927099bf4228dcaf3d6df253`):**
      * **`DotA v6.83d`:** Load **`67s`**; Taverns **`30.60 ms` med (`32.68 FPS`) / `32.01 ms` avg (`31.24 FPS`, `+4.45 FPS` avg vs 20C `26.79 FPS`)**; Fountain **`33.75 ms` med (`29.63 FPS`, `-5.10 ms` / `+3.89 FPS` vs 20C `38.85 ms`)**; Mid-Game **`50.25 ms` avg (`19.90 FPS`, `-1.29 ms` vs 20C `51.54 ms`)**; Peak Clash **`54.31 ms` avg (`18.41 FPS`, `-2.75 ms` / `+0.88 FPS` vs 20C `57.06 ms`)**, `rt = 8.50 ms`, `VmRSS = 539.8 MB`, `VmSwap = 0 kB` (`3,750` vs `3,660` frames in 225s). Post-21C `gdb` confirmed `f_6F45E9D0` dropped from `#1 (5.0% self)` to `<0.8%` (out of Top 15!).
      * **`DotA AI v6.90G`:** Load **`70s` (`-1s` vs 20C `71s`)**; Mid-Game **`56.81 ms` avg (`17.60 FPS`, `-1.36 ms` vs 20C `58.17 ms`)**; Peak Clash **`57.80 ms` med (`17.30 FPS`, `-1.00 ms` vs 20C `58.80 ms`) / `61.75 ms` avg**, `rt = 10.60 ms`, `VmRSS = 551.7 MB`, `VmSwap = 0 kB`.
      * **`(4)LostTemple.w3x`:** Load `41s`, Gameplay **`31.30 ms` avg (`31.95 FPS`) / `30.75 ms` med (`32.52 FPS`)**, `rt = 7.90 ms`, `VmRSS = 495.2 MB`, `VmSwap = 0 kB`.
      * **Main Menu:** **`22.25 ms` med (`44.94 FPS`, `-1.00 ms` vs 20C `23.25 ms`)**, `VmRSS = 283.2 MB`, `VmSwap = 0 kB`.
  * **Phase 22 (2026-12-30 — 14 Mid-Game Leaves, Pathing Grid, Model Traversal, Terrain Ray-Pick & 2D Vertex Transform Replacements; Native `640×480` `render_scale = 1.0`, `REFROZEN_FPS_CAP = 0`, `err=0x0`, `VmSwap = 0 kB`, 0 pageflip errors, visually verified screenshots):**
    * **Critical Profiling Bug Fixed (VERIFIED):** Post-21C `gdb` offline symbolization had subtracted `r-xp` file offset (`0x8f7000`) instead of the ELF `00000000` `r--p` mapping base (`lld` aligns `PT_LOAD` segments to `64 KB`, shifting `.text` `p_vaddr - p_offset = +0x10000`). Re-symbolizing with the true ELF base exposed the real remaining mid-game hotspots (`f_6F762310`, `f_6F75E870`, `f_6F73B180`, `f_6F012790`, `f_6F4A73B0`, `f_6F524440`, plus top P21 integer leaves).
    * **Native Replacements (`src/replaced.cpp`, `config/game.manifest`, selective re-lift of 12 `gen_game_*.cpp` TUs, covering `~2.36B` weighted PGO block executions — incremental build against `r36h_weighted_p21.profdata`):**
      * **9 Always-On 100% Bit-Exact Online-Safe:** `f_6F44B960` (intrusive dual-list unlink), `f_6F45A040` (`JassVar::~JassVar` eliminating SEH frame + inline unlink), `f_6F44CB20` (36-byte zero-init), `f_6F4A0D60` (2D pathing grid cell passability check), `f_6F6EED10` (32-bit `isqrt` via ARM64 `fsqrt` + exact correction), `f_6F5281C0` (64-byte matrix copy calling `f_6F5268D0`), `f_6F524440` (iterative model node traversal), `f_6F741F50` (periodic bit-clear loop), `f_6F4A73B0` (pathing wrapper).
      * **5 `REFROZEN_FAST_FP=1`-Gated (with `*_lifted` fallback):** `f_6F73B180` (terrain node bounding sphere), `f_6F75E870` (terrain node raycast with inline sphere pre-reject), `f_6F762310` (terrain ray-pick loop with inline sphere pre-reject), `f_6F012790` (world ray-pick combining terrain + object raycast), `f_6F7B71D0` (2D-to-screen vertex batch transform loop).
      * **Shadow-Verify (`REFROZEN_VERIFY_REPLACED=1`):** All **14/14** functions passed **`64/64 PASS, 0 diff`** across `DotA v6.83d` and `DotA AI v6.90G` (`0` Phase 22 mismatches).
    * **Verified A/B Results (`REFROZEN_FPS_CAP=0`, `render_scale=1.0`, `sha256: 0027a16ddd9dc005a5adf95edc864c8abf527da5dbbb52ec9c8333b8c40d9c42`, before Fresh PGO):**
      * **`DotA v6.83d`:** Load **`67s → 63s` (`-4s`)**; Taverns **`28.95 ms` med (`34.54 FPS`, `+2.13 FPS`) / `29.36 ms` avg (`34.06 FPS`)**; Fountain **`29.50 ms` med (`33.90 FPS`, `-10.80 ms` / `+9.09 FPS`!)**; Mid-Game **`42.30 ms` med / `45.40 ms` avg (`22.02 FPS`, `-4.54 ms` avg / `+2.00 FPS`)**; Peak Clash **`55.90 ms` med / `58.58 ms` avg (`17.07 FPS`, `-2.73 ms` avg)**; `4,140` vs `3,750` frames rendered (`+10.4%`); `rt = 8.60 ms`, `VmRSS = 549.4 MB`, `VmSwap = 0 kB`.
      * **`DotA AI v6.90G`:** Load **`70s → 67s` (`-3s`)**; Early **`44.70 ms` med (`22.37 FPS`, `-2.70 ms`) / `44.92 ms` avg (`-4.25 ms`)**; Mid-Game **`47.05 ms` med / `51.48 ms` avg (`19.42 FPS`, `-2.30 ms` avg)**; `3,390` vs `3,030` frames rendered (`+11.9%`); `rt = 10.60 ms`, `VmRSS = 564.2 MB`, `VmSwap = 0 kB`.
      * **`(4)LostTemple.w3x`:** Load **`41s → 40s` (`-1s`)**; Gameplay **`28.50 ms` med (`35.09 FPS`, `+2.57 FPS`) / `29.23 ms` avg (`34.21 FPS`, peak `37.74 FPS`)**, `rt = 7.90 ms`, `VmRSS = 503.0 MB`, `VmSwap = 0 kB`.
      * **Main Menu:** **`21.90 ms` med (`45.66 FPS`) / `22.71 ms` avg (`44.03 FPS`, `+1.76 FPS`)**, `VmRSS = 289.8 MB`, `VmSwap = 0 kB`.
    * **Post-22 `gdb` Profile (`game/pgo/p22_profile.md`):** All 14 targets eliminated from Top 20; remaining mid-game CPU centers on the Pathfinding Cluster (`f_6F493410`, `f_6F49D8D0`, `f_6F493EA0`, `f_6F495320`, `f_6F49E020`, `f_6F4A87F0_lifted`) and Model/Render (`f_6F524BA0`, `f_6F5339C0`) for Phase 23 + Fresh PGO.

---

## 12. Verified Campaign, ARM64 Alignment, GLES Context & ListBox Snap Notes (2026-12-25)

* **Crash & Hang Report Paths on R36H:** `reFrozen` writes crash/hang dumps to `/home/ark/.local/share/refrozen/{crashes,hangs}/`. Always check these first before reproducing over SSH.
* **ARM64 Unaligned `CRITICAL_SECTION` (`SIGBUS`, `patch 0034`):** `game.dll` places a `CRITICAL_SECTION` on a 2-byte boundary (`+0x2C2` in Map Browser at `0x6F657244`); `__atomic_*` on `cs + 4` faults with `SIGBUS` on `aarch64`. Keep the aligned fast path and serialize `(cs & 3) != 0` via a host mutex + `Wr32` + `seq_cst` fence.
* **Campaign DirectShow (`BlizPlay`) & `SetTextAlign` (`patches 0033–0034`):**
  * `DrawCaptions` (`0x6F52BD40`) calls `gdi32.dll!SetTextAlign` (implemented in `gdi32.cpp`).
  * Without DirectShow (`blizzard.ax`), `BlizPlay` (`0x6F52C760`) dereferences NULL `s_pGraph` (`0x6FACC6A8`) in `WM_TIMER` (`0x6F52C3B0`). Failing `RegisterClassA("BlizPlay")` skips movie creation, **and must also set `s_movieDone` (`game.dll` `0x6FACC6B4`) = `1`** so `0x6F52BAF0` exits its `GetMessageA` wait loop into cleanup (`0x6F52BB50`) instead of hanging on a black screen.
* **GLES Context Recreation Black Screen (`patch 0035`):** Recreating the fullscreen window after movie cleanup caused `~GlesDevice()` to detach the new device's EGL context (`osd.vert compile failed (len=0)`, `swap=0.0ms`). Fixed by saving/restoring `prev_win`/`prev_ctx` in `~GlesDevice()` and checking `SDL_GL_GetCurrentContext() != ctx_` in `Present()`.
* **WC3 1.26a `CFrame` Visibility & `CCampaignMenu` Layout (`patch 0033`):**
  * Real `CFrame::Show` (`0x6F5FE690`) / `Hide` (`0x6F5FE6F0`) state lives at **`+0xB0`** (bit 0 = `hidden_self`, bit 1 = `hidden_by_parent`); visible iff `(*(va + 0xB0) & 3) == 0` AND `*(va + 0x108) == 1` (strict `== 1`, never `!= 0`, to avoid recursing into non-`CFrame` structs).
  * `CCampaignMenu` (`0x6F964A14`) extends past `+0x380`: `CCampaignListBox` (`0x6F95D64C`) is at **`+0x3DC`**, `CPopupMenu` (`0x6F96EB7C`, Difficulty) at **`+0x3F0`**, `Back` at **`+0x3F8`** (scan up to `+0x480` and skip `CGlueMgr` `0x6F965FFC` back-pointers).
  * `CListBoxWar3` (`0x6F95CCFC`) / `CCampaignListBox` (`0x6F95D64C`): `m_itemFrameCount` at **`+0x224`**, `m_itemFrames**` at **`+0x228`**, populated `data_count` at **`+0x1F0`** (cap scan at `min(count, data_count)`).
  * `CCampaignListBoxItem` (`0x6F95D4FC`) `SetData` (`0x6F557ED0`) hides locked/spacer campaign slots (`type == 6`) by calling `Hide()` on child widgets (`+0x1F8`, `+0x1FC`, `+0x200`) while leaving the item itself visible; filter by checking `(*(item->+0x1F8 + 0xB0) & 3) == 0`.

---

## 13. Verified WC3 1.26a In-Game HUD Coordinates, `CTargetMode` & `CustomKeys.txt` (2026-12-29)

* **`CGameUI` (`*(0x6FAB4F80)`) Live-Verified Offsets (`game.dll` 1.26a, `f_6F2FC360` + `f_6F2F4200` + live `/proc/mem` on R36H):**
  * `CGameUI + 0x1B4` = currently active `CInputMode*`; `CGameUI + 0x210` = `CTargetMode*` (vtable `0x6F935DEC`). WC3 is in Target Cursor mode iff `cur_mode != 0 && cur_mode == tgt_mode`.
  * `CGameUI + 0x3C8` = `CCommandBar*` (`0x6F9408AC`), `CGameUI + 0x3DC` = `CHeroBar*` (`0x6F93F974`), `CGameUI + 0x3F4` = `CPortraitButton*` (`0x6F9401E4`).
* **Pixel-Verified 4:3 HUD Normalized Centers (`640×480` live screenshot `hud_normal.bmp`, scales cleanly across all 4:3 resolutions):**
  * **Command Card 4×3**: `col U = {0.79375, 0.84844, 0.90313, 0.95781}` (`508, 543, 578, 613 px`), `row V = {0.80625, 0.87708, 0.94792}` (`387, 421, 455 px`).
  * **Inventory 2×3** (slots 1–6 = Numpad `7,8 / 4,5 / 1,2`): `col U = {0.66250, 0.71250}` (`424, 456 px`), `row V = {0.86250, 0.91250, 0.96250}` (`414, 438, 462 px`).
  * **Bottom-Center 3D Portrait** (Self-Cast target): `(0.31563, 0.89167)` (`202, 428 px`). **Top-Left Hero Icon (F1)**: `(0.03750, 0.09583)` (`24, 46 px`).
* **WC3 `CustomKeys.txt` Registry & Symlink Contract:**
  * Enable/disable via `[hkcu\software\blizzard entertainment\warcraft iii\gameplay]` `customkeys\t4\t01000000` (or `00000000`) in `registry.txt`, and symlink `$PORT_DIR/CustomKeys.txt` into `$GAME_VIEW/CustomKeys.txt` in `ports/Refrozen.sh` without modifying read-only `$GAMEDATA_SRC`.
* **Live-Verified `CGameWar3`, `CUnit`, `CPlayerWar3` Alliance & `CTargetMode` Target Flags (`game.dll` 1.26a, Patch `0062`):**
  * `CGameWar3 = [0x6FAB65F4]`, `local_slot = Rd16(gw + 0x28)`, `CPlayerWar3 = Rd32(gw + 0x58 + slot*4)`, `CSelectionWar3 = Rd32(player + 0x34) -> +0x20C` active subgroup.
  * `ally_mask`: `al = Rd32(player + 0x38)` → `ResolveHandle(Rd32(al+0x40), Rd32(al+0x44))` → `Rd32(obj + 0x78)` (`f_6F473170`; bit `1 << slot`).
  * Active `CUnit` scan via Global Agent Table `[0x6FAB7788]` (`f_6F03FA30`): `hi = 0..1`, `limit = Rd32(tbl + (hi ? 0x3C : 0x1C))`, `arr = Rd32(tbl + (hi ? 0x2C : 0x0C))`; valid entry has `Rd32(arr + idx*8) == 0xFFFFFFFE`, `obj = Rd32(arr + idx*8 + 4)`, `Rd32(obj + 0x0C) == 0x2B61676C ('+agl')`, `u = Rd32(obj + 0x54)`, `Rd32(u) == 0x6F931934` (`CUnit` vtable).
  * `CUnit` fields (live-verified on R36H): `+0x20` bit 4 = dead, `+0x30` = 4CC `type_id` (high byte `'A'..'Z'` = Hero), `+0x58` = `owner_slot` (`15` = Neutral Passive), `+0x5C` bit 8 = hidden / bit 29 = locust/invulnerable, `+0x148 | +0x14C` = per-player visibility mask (`f_6F26F9E0`, Fog-of-War safe), `+0xA0/+0xA4` → `CUnitLife` (`+0x78` HP, `+0x84` MaxHP), `+0x284/+0x288/+0x28C` = World `(x, y, z)`, `+0x290` = Facing radians.
  * `CTargetMode ([CGameUI + 0x210])`: `+0x14` mode flags (`0x02`=Point, `0x04`=Unit, `0x10`=AoE), `+0x30` = `CSpellAreaEffect*` (`!= 0` → AoE circle), `+0x18/+0x1C` → `CAbility*` (`+0x6C` = Blizzard `TargetsAllowed` bitmask from `0xA6F4E8`: `0x00010000`=enemies, `0x00004000`=allies, `0x00006000`=friend, `0x00001000`=self).
  * 3D World-to-Screen projection: capture `Mul(Mul(world_[0], view_), proj_)` on the first perspective (`|proj_[15]| < 0.5`) full-viewport 3D draw of each frame in `GlesDevice::Draw()` using `raw_viewport_`.

---

## 14. Phase 23 — Pathfinding Cluster, SW-Float Primitives, Model/Render Helpers & Mid-Game Weighted PGO (2026-12-30)

* **17 Bit-Exact Always-On Native Replacements (`src/replaced.cpp`, `config/game.manifest`, 100% Online-Ready):**
  * **Full `f_6F4A87F0` body** (inlining `f_6F4A7960`, `f_6F4813E0`, `f_6F481400`, `f_6F4813F0`, eliminating the `f_6F4A87F0_lifted` fallback completely).
  * **Deterministic SW-float primitives**: `f_6F6EF750` (`SwFloatSqrtBits`), `f_6F6EEC20` (`SwFloatToInt32Bits`), `f_6F6EF170` (`SwFloatFloorBits`) — inlined across pathfinding callers.
  * **Pathfinding / A* cluster**: `f_6F493410`, `f_6F49D8D0` (eliminating SEH `try/catch` + inlining 12 SW-float ops), `f_6F493EA0`, `f_6F495320`, `f_6F49E020`, `f_6F4A70D0`, `f_6F4A2C50`, `f_6F4A6D70`, `f_6F46E910`.
  * **Model / Render / Terrain**: `f_6F524BA0` (inlining `f_6F521780`), `f_6F5339C0`, `f_6F50B1A0` (24-byte material `memcmp` submit loop), `f_6F763F00` (inlining `f_6F741700`/`f_6F741720`).
  * **Shadow-Verify (`REFROZEN_VERIFY_REPLACED=1`)**: `0` mismatches (`64/64 PASS 0 diff`) across both `DotA v6.83d` and `DotA AI v6.90G`.
* **Fresh `3:1` Mid-Game Weighted PGO (`r36h_weighted_p23.profdata`):**
  * Captured `gp_dota683` (`2×`), `gp_dota_ai` (`1×`), `gp_losttemple` (`1×`) + `load_dota683` (`1×` at `3:1` Gameplay:Loading).
  * Regenerated `config/r36h_hot_tus.cmake` (`83` TUs: `95.51%` gameplay, `80.28% -> 98.75%` loading) and `config/r36h_hot_order.txt` (`450` Gameplay-only symbols).
  * Pass 2 verified `0` hash mismatches in `src/replaced.cpp` (binary `sha256: 4557e2a3b7c12a2cefc3c102d23d56b3a5865fb46d620e4d778c76c15c6f3591`).
* **Zero-Overhead Benchmarks on R36H (`REFROZEN_FPS_CAP=0`, `render_scale=1.0`, `REFROZEN_GLES_TEX16=1`, `REFROZEN_FAST_FP=1`, `performance` governor, `VmSwap=0`, `gl_err=0`, `pageflip=0`):**
  * `DotA v6.83d`: Mid-Game 3-Lane **`31.05 / 33.95 ms` (`32.21 / 29.45 FPS`)** (up from `42.30 / 45.40 ms`, **`+8.57 FPS` median**); Taverns `28.90 / 31.13 ms` (`34.60 / 32.13 FPS`); `rt=9.00 ms`.
  * `DotA AI v6.90G`: Mid-Game 3-Lane **`43.30 ms` median (`23.09 FPS`)** (up from `47.05 ms`, **`+1.84 FPS` median**); Overall Gameplay median **`42.20 ms` (`23.70 FPS`)**; `rt=10.50 ms`.
  * `(4)LostTemple.w3x`: Load `40s` | Gameplay `29.00 / 30.67 ms` (`34.48 / 32.61 FPS`, peak `37.74 FPS`, `rt=7.90 ms`).
  * Main Menu: `22.25 / 22.77 ms` (`44.94 / 43.92 FPS`, peak `58.48 FPS`).
* **Post-Phase 23 `gdb` Profile (`game/pgo/p23_profile.md`):** Lifted profile is now flat (`≤ 3.3%` self per lifted function on `DotA AI`; runtime `gl::Context`/`libc` is #1/#2 on `DotA 6.83d`, zero `_lifted` fallbacks).

---

## 15. Verified WC3 1.26a Native MOBA Orders (`CNetCommand`), `CCameraWar3` & `UNIT_TYPE_STRUCTURE` (2026-12-31)

* **Verified `game.dll` 1.26a Native Order & Selection ABIs (from `game/generated/war3/`, Patch `0083`, 100% Online-Ready deterministic lockstep):**
  * **Immediate Order (`Net 0x10`, `Stop 0xD0004`, `Hold 0xD0019`):** `f_6F339C60` (`__stdcall`, `ret 0x10`, 4 args `{order_id, 0, 0, 0}`) → `f_6F2CB940`.
  * **Point Order (`Net 0x11`, `Move 0xD0012`, `Attack-Move 0xD000F`):** `f_6F339CC0` (`__stdcall`, `ret 0x18`, 6 args `{order_id, 0, FloatBits(x), FloatBits(y), 0, 0}`) → `f_6F2CBA00`.
  * **Target Order (`Net 0x12`, `Attack 0xD000F`):** `f_6F339D50` (`__stdcall`, `ret 0x14`, 5 args `{order_id, 0, target_cunit_va, 0, 0}`) → `f_6F2CBAD0`.
  * **Local-Player Synchronous Selection (`Net 0x16`):** `CSelectionWar3* sel = Rd32(CPlayerWar3 + 0x34)`; requires `(Rd32(unit + 0x20) & 2) != 0` (selectable), then `CallGuestThiscall`: `f_6F424EF0(sel, lslot, 0)` (clear) → `f_6F424B80(sel, unit_va, lslot, 0, 1, 1)` (add) → `f_6F425490(sel, 0)` (sync Net `0x16`) → `f_6F332700(0)` (refresh UI).
* **Verified `game.dll` 1.26a `CCameraWar3` & `UNIT_TYPE_STRUCTURE` Offsets:**
  * **`CCameraWar3* cam = Rd32(CGameUI + 0x254)`** (`f_6F2F5ED0`):
    * `f_6F302920(cam, out_xyz_va)` (`__thiscall`, `ret 4`): reads current camera target `(x, y, z)` into guest stack buffer.
    * `f_6F3078B0(cam, FloatBits(x), FloatBits(y))` (`__thiscall`): sets camera target position smoothly (client-side visual only, Online-safe).
    * `f_6F3B4CD0(5)` (`__cdecl`, `CAMERA_FIELD_ROTATION`): returns camera yaw radians as float bits in `EAX` (default `π/2` = north-up).
  * **`UNIT_TYPE_STRUCTURE`:** `(Rd32(CUnit + 0x5C) & 0x00010000u) != 0` (verified from `IsUnitType` jump table entry 2 → `f_6F26DE50`). Used both to distinguish Towers/Buildings in `smart_attack_tower`/`smart_deny` and to ignore DotA's Circle of Power (structure) during the Tavern pre-Hero Auto-RTS check.
* **Guest Call Re-Entrancy & Linker Hygiene (`runtime.h` / `process.cpp` / `user32_window.cpp`):**
  * `CallGuestThiscall(Ctx&, uint32_t va, uint32_t this_ecx, std::initializer_list<uint32_t> args)` saves/restores `esp`/`ecx` and `hle::t_hle_depth`; callers in `PumpHostEventsCtx(Ctx*)` must wrap invocations in `MobaGuestScope` (saving/restoring `eax..ebp, eflags, fpu` + `in_moba_guest_call` re-entrancy guard).
  * Keep 0-arg `void recomp::PumpHostEvents()` exported for `present.cpp` (`_ZN6recomp14PumpHostEventsEv`), forwarding to `static void PumpHostEventsCtx(Ctx* ctx)` called with `&c` from `PeekMessageA`/`GetMessageA`/`MsgWaitForMultipleObjects`.
* **Live R36H Hardware Verification (2026-12-31, `build/r36h-arm64/refrozen` `sha256: 61b2dbf9384a374b7db94ffc6da05140d72903ba414567d9e80dbe0e90de247d`, `0` `.cold` symbols):**
  * `Maps\Scenario\(1)TheDeathSheep.w3m` (`moba.cfg`, `show_ui_overlay=1`, Hero active from frame 1): entered full 3D gameplay (837+ frames, `rt=8.6 ms`, `err=0x0`, `pageflip=0`, 0 crashes), visually verified Paladin Hero centered in `CCameraWar3` follow camera (`sheep_live1.png`).
  * `Maps\FrozenThrone\(2)EchoIsles.w3x` (`moba.cfg`, `show_ui_overlay=1`, 0 Heroes → Tavern/RTS Auto-Fallback): 420+ frames (`draws=419->200`, `rt=8.9 ms`, `err=0x0`, `pageflip=0`, 0 crashes).
  * `Maps\Downloads\DotA v6.83d.w3x` (`moba.cfg`, `show_ui_overlay=1`): clean load/presentation with `err=0x0`, `pageflip=0`, 0 crashes; `bash -n` verified clean on `/roms/ports/Refrozen.sh` and `/roms/ports/Refrozen_Config.sh`.

