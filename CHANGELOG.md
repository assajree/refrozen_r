# Changelog

All notable changes to **reFrozen — Warcraft III: The Frozen Throne 1.26a (R36H / R36S Port)** are documented in this file.
Entries are written in plain, player-friendly English for use in release notes.

Versioning for this R36H port starts at `0.1.0` and uses `r36h-vX.Y.Z` Git tags so they do not conflict with upstream `retronative/refrozen` tags (e.g. `v0.3.0-alpha.1`).

## [Unreleased]

### Added
- Native ARM64 (`aarch64`) cross-build toolchain on Debian Trixie (`GLIBC 2.41` compatible with `playOS`), targeting Cortex-A35 with cross-compiled SDL `3.2.30` (`KMSDRM`/`EGL`/`GLESv2`/`ALSA`) and a lightweight GBM shim (`libmali_gbm_shim.so`) for Mali-G31.
- Full OpenGL ES 3.20 (`#version 320 es`) fixed-function rendering backend (`gles_device.cpp`) with hardware VAO vertex attributes (no vertex-stage SSBO required on Mali-G31 `v1.r13p0`), software DXT1/DXT3/DXT5 decoding fallback, and varying-based clip-plane fallback.
- Optional `REFROZEN_GLES_TEX16=1` mode to repack textures to 16-bit formats (`GL_RGBA4`, `GL_RGB5_A1`, `GL_RGB565`), reducing peak menu RAM to ~274 MB on 1 GB DDR3L handhelds.
- Built-in SDL3 Gamepad -> Virtual Mouse/Keyboard bridge (`GO-Super Gamepad` `484b:1100`): Left Stick cursor, Right Stick camera pan, `B`/`A` left/right click (respecting `playfe.cfg` `swap_ab`), `X` Enter, `Y` Esc, D-Pad arrows, `L1`/`R1` Shift/Ctrl, `L2`/`R2` `A`/`S`, `L3` `F1`, and `Select + Start` clean exit.
- Ready-to-run `playfe` launcher script (`ports/Refrozen.sh`) that exports full `SDL_GAMECONTROLLERCONFIG`, enables `640x480` native output and 16-bit textures, reads `swap_ab` from `playfe.cfg`, locks CPU/DMC/GPU `performance` governors during play with an exit trap to restore defaults, and creates a case-sensitive `/tmp/refrozen-game` view without modifying the original game data folder.
- Optional `REFROZEN_RENDER_SCALE` (e.g. `0.75` for `480x360` internal FBO upscaled to `640x480` on `Present()`) and `REFROZEN_GL_PROFILE=1` per-frame OpenGL CPU profiler.
- Configurable `cursor_speed` (default `320` px/s) and `cursor_deadzone` (default `0.18`) options in `ports/refrozen.cfg`, forwarded via `REFROZEN_CURSOR_SPEED` and `REFROZEN_CURSOR_DEADZONE` in `ports/Refrozen.sh` (which also supports `swap_ab` detection across `playOS` and `dArkOS`/`EmulationStation`).
- Native FFmpeg + GLES 3.2 `YUV420P` cinematic player (`src/cinematic_player.cpp`, `0056-runtime-r36h-gles-cinematic-player.patch`) replacing `GxVideoPlay` (`0x6F52C940`) and `StartupIntro` (`0x6F006750`): plays all 9 Blizzard `Movies/*.mpq` (`800x368 @ 24 FPS` `BLZ0` MPEG-4 + 44.1 kHz MP3) with SDL3 audio-clock sync, original Letterbox (`640x294` centered on `640x480`), crisp TrueType subtitles (`stb_truetype.h` using MPQ `FRIZQT__.TTF` + `NotoLoopedThai-Regular.ttf` fallback with Thai combining-mark positioning), standalone `Start`-only gamepad skip (protecting against accidental skips on `A`/`B`/`Vol+`), and `0` KMSDRM `pageflip: -22` errors by keeping WC3's `BlockingWindow` headless.
- Separate Reign of Chaos launcher (`ports/Refrozen_RoC.sh`, 3-line wrapper passing `-classic` to `Refrozen.sh`), independent startup intro playback & persistence (`IntroX.mpq` / `seenintromovie_tft` for TFT vs `TutorialIn.mpq` / `seenintromovie_roc` for RoC), `Replay Intro Movie (TFT / RoC / Both)` option in `ports/Refrozen_Config.sh`, and `512x512` `playfe` cover icons (`ports/images/Refrozen_RoC-thumb.png`, `ports/images/Refrozen_Config-thumb.png`).
- Configurable software FPS cap (`fps_cap` in `ports/refrozen.cfg`, `REFROZEN_FPS_CAP` in `ports/Refrozen.sh`, and `FPS Cap` menu in `ports/Refrozen_Config.sh`) with presets `0` (Unlimited / 60Hz VSync), `15`, `20` (default), `30`, and `60`, drift-free `SDL_DelayNS` pacing in `GlesDevice::Present()` that keeps loading-bar throttling and 24 FPS cinematics unthrottled, in-session `Select+R1` / `F11` cycling hotkey, and live `%d/%d FPS` cap display on the FPS OSD (`0057-runtime-r36h-fps-cap-hotkey-osd.patch`).
- Physical gameplay `bind_b`/`bind_a` remapping with `auto` (`swap_ab`) fallback (`0058-runtime-r36h-physical-bind-ab.patch`, `ports/Refrozen_Config.sh`) and default standalone `R3` bindings (`bind_r3=box_select_all` in `ports/controllers/rts.cfg`, `bind_r3=key:H` in `ports/controllers/moba.cfg`) after confirming via live `evdev` + `SDL3` + in-game testing on R36H `playOS` that `R3` (`event2` `b15`) and `Vol+` (`event3` `KEY_VOLUMEUP`) do not collide.
- Automatic standalone `Start`-release skip (`Escape`) during in-game engine cutscenes (`0059-runtime-r36h-start-skip-ingame-cutscene.patch`), detecting Warcraft III 1.26a letterbox/cinematic mode directly from `CGameUI+0x180` (`1` = fading out to letterbox, `3` = hidden/letterbox, while `!in_menu`), matching FMV cinematic skip UX across all controller profiles and immediately restoring normal `bind_start` (`F10`) behavior upon returning to gameplay.
- Full 5-layer Order-Sensitive Modifier Chords (`Select`, `L1`, `R1`, `L2`, `R2`) and Hold-to-Show R36H Controller Diagram Overlay (`0060-runtime-r36h-controller-overlay.patch`, `ports/refrozen.cfg`, `ports/Refrozen.sh`, `ports/Refrozen_Config.sh`): every modifier layer can bind all non-Select/Start buttons plus D-Pad and 4-direction Dominant-Axis Left/Right Analog sticks (automatically suppressing stick cursor/pan/move only when that stick has bindings in the active layer, and locking onto the first-pressed modifier so `L1+R1` vs `R1+L1` never double-fire); holding `Select` (always) or `L1`/`R1`/`L2`/`R2` (when bound) past `controller_overlay_delay_ms` (default `300 ms`) renders a cached `580x384` R36H controller diagram showing that layer's bindings (suppressing standalone `Select` tap on release and updating live on `Select+L3` profile switch); reorganized `Refrozen_Config.sh` Key Mapping into clean per-layer sub-menus and added `Controller Overlay` toggle + `Overlay Hold Delay` presets.

### Improved
- Accelerated Mali-G31 draw submission ~56x (`2,021 ms -> 36 ms` for ~140 draws) using ring-buffered UBOs/VBOs with `GL_MAP_UNSYNCHRONIZED_BIT` and fragment-uniform deduplication.
- Added `mediump` (`fp16`) 1-stage fast-path shaders (`fast1_prog_` and `fast1_opaque_prog_` without `discard` to preserve Early-Z / Forward Pixel Kill) and lazy front-buffer sync, cutting GPU frame time ~4.2x (`198 ms -> 47 ms`).
- Reported the device's native `640x480` resolution on GLES-only builds (instead of inflating the desktop floor to `1024x768`) and added optional `REFROZEN_RES_W`/`REFROZEN_RES_H`/`REFROZEN_RES_BPP` overrides. Combined optimizations lifted main-menu speed ~15.5x (`0.44 -> 5.5-6.8 FPS`, `err=0x0`).
- Optimized `librecomp_opengl` (`Context`) with a capability bitmask (replacing `std::set`), granular dirty flags for state/lighting/clip/matrices/textures, O(1) direct texture table lookup, and a fused single-pass vertex gather for the common Warcraft III format (`gl_cpu` `7.0 ms -> 5.9 ms`).
- Added consecutive triangle-list draw-call batching, vertex-shader UBO deduplication, state-change deduplication, and specialized no-fog/no-specular `fast1` shaders in `gles_device.cpp` (`draw` `27.8 ms -> 23.4 ms`, steady main menu `7.0-7.6 FPS` at native `640x480`, `7.6-8.0 FPS` at `REFROZEN_RENDER_SCALE=0.75`).
- Added opt-in hardware FP64/FP32 fast paths (`RECOMP_FAST_FP_INLINE=1` compile-time flag in `x87.h` plus `REFROZEN_FAST_FP=1` runtime flag in `x87.cpp`/`sse.cpp`, enabled in `ports/Refrozen.sh`), cutting lifted `game_cpu` time ~39% (`~75 ms -> ~46 ms`) and audio thread CPU ~61% (`37.5% -> 12.5-14.5%`), lifting steady main-menu speed to `9.3-10.0 FPS` at native `640x480` (+33%) and `10.5-11.4 FPS` at `REFROZEN_RENDER_SCALE=0.75` (+40%) with `err=0x0` and 0 pageflip errors.
- Added native C++ replacements in `src/replaced.cpp` (`config/game.manifest`) for Warcraft III's hot CPU skeletal skinning loop (`f_6F533BB0`) and `Vec3*Mat3x4` transform (`f_6F533A50`), shadow-checked with `max_err=0`, further reducing `game_cpu` (`~46 ms -> ~38 ms`) and lifting native `640x480` main-menu speed to `10.0-11.1 FPS` (`avg 10.5 FPS`, +44% over baseline) with `err=0x0` and 0 pageflip errors.
- Optimized `gles_device.cpp` for Mali-G31 TBDR (`0036`): added Direct-to-Backbuffer rendering on native `640x480` (`FBO 0` + `glInvalidateFramebuffer` for depth/stencil), replaced per-draw `RingUpload` (~450 map/unmap calls/frame) with a deferred per-pass single-upload queue + `glDrawElementsBaseVertex` + cached VAO/sampler/texture tables, fast 3x3 `NormalMatrix`, and zero-branch FP16 specialized `fast1` modulate shaders (`134/143` menu draws). Cut GPU `swap` from `28.0 ms -> 11.2 ms` (-60%), `gles draw` from `23.5 ms -> 10.7 ms` (-54%), and lifted native `640x480` main-menu speed to `17.0-18.1 FPS` (`avg 17.0 FPS`, +59% over 10.7 FPS baseline; `25.2 FPS` intro) with `err=0x0` and 0 pageflip errors.
- Added 11 ARM64 NEON-accelerated native C++ replacements in `src/replaced.cpp` (`config/game.manifest`) for Warcraft III's hot 3D math and bone-hierarchy core (`f_6F4B6B30` `Mat3x4*Mat3x4`, `f_6F508EA0` `MatStack::Translate`, `f_6F4B15E0` `Quat::ToMat3x3`, `f_6F521950` `Quat*Quat`, `f_6F4B6D50`/`6E10`/`6EF0`/`6F70`/`68E0`/`67F0`/`70D0`) and upgraded `f_6F533BB0`/`f_6F533A50` to NEON with bone-matrix caching, all shadow-verified under `REFROZEN_VERIFY_REPLACED=1` and gated by `REFROZEN_FAST_FP=1` (Online-Ready). Reduced median main-menu frame time from `58.9 ms -> 54.5 ms` (`18.3-18.5 FPS` steady, `26.4 FPS` intro) at native `640x480`.
- Enabled `-O3` + selective `-ffast-math -fno-finite-math-only` on R36H Online-safe runtime libraries (`recomp_gfx`, `recomp_opengl`, `recomp_audio`, `0037`), `-O3` on `recomp_runtime`/`recomp_x87`, `-O3 -ffunction-sections` on the top 21 hot Main-Thread lifted TUs + `src/replaced.cpp`, and `lld --symbol-ordering-file=config/r36h_hot_order.txt` to pack 127 hot Main-Thread functions into ~196 KB at the start of `.text` (for Cortex-A35 32 KB L1 I-cache). Lifted steady `640x480` main-menu speed to `18.0-19.0 FPS` (`52.7-55.6 ms`, `gl_tot=6.3 ms`, `swap=11.0-11.2 ms`).
- Added Phase 4 GLES/OpenGL/CPU optimizations (`0038`, `src/replaced.cpp`, `config/game.manifest`, `config/msvcr80.manifest`): expanded `GL_TRIANGLE_STRIP`/`GL_TRIANGLE_FAN` UI border quads into coalesced indexed `GL_TRIANGLES` batches (cutting menu draw batches `142->125` down to `142->75`, `-40%`), added VS/FS UBO generation-counter deduplication (skipping 2 KB `VsUniforms` stack copies and `memcmp` on unchanged draws) and branchless specialized vertex-gather loops in `librecomp_opengl`, replaced 15 hot `msvcr80.dll` CRT math transcendentals (`_CIcos`/`_CIsin`/`_CIpow`/`_CIsqrt`/`_CIatan2`/`floor`/`ceil`/etc.) and 5 hot `game.dll` `CGxDeviceOpenGl`/NEON matrix functions (`f_6F533480`, `f_6F5320F0`, `f_6F532430`, `f_6F4B7150`, `f_6F5138B0`) under `REFROZEN_FAST_FP=1` (Online-Ready, 23/23 shadow-verified at `max_err=0`..`2.6e-6`), and upgraded `gen_mp3dec_000.cpp`/`gen_msvcr80_009..010.cpp` to `-O3`. Lifted native `640x480` steady main-menu speed to `22.0-22.9 FPS` (`43.6-45.5 ms`, **2.15x** over 10.67 FPS baseline) and full-3D Icecrown intro to **`30.1 FPS`** (`33.2-33.8 ms`) with `err=0x0`, 0 pageflip errors, and pixel-identical visuals.
- Added Phase 5 runtime & native replacement improvements (`0039`, `src/replaced.cpp`, `config/game.manifest`): eliminated per-`x87::run` GOT loads of `g_enabled`/`g_doubles` under `RECOMP_FAST_FP_INLINE` and added `__builtin_expect` hints in `x87.h`, implemented single-pass `Compact<uint16_t>` + tiny UI quad `{0,1,2,3}` fast path in `librecomp_opengl`, upgraded `f_6F533BB0` to run 100% natively in C++ (both `mode==0` and `mode==1`, inlined BGRA->RGBA color swizzle `f_6F533B30`, and texcoord unit setup with zero `f_6F533BB0_lifted` calls, also fixing a latent gameplay edge case on colored skinned meshes), and added native replacements for `f_6F4B71E0` (`Mat3x4::FromAxisAngle`, shadow-verified `20/20 PASS, max_err=0`) and `f_6F5336F0` (`CGxDeviceOpenGl::LoadProjectionMatrix`, render-only). Reached `22.2-23.1 FPS` (`43.2-45.0 ms`) steady main menu and `30.1 FPS` (`33.2 ms`) 3D Icecrown intro at native `640x480`.
- Added Phase 6 GLES UI batching (`0040`) and native `libavcodec` MP3 audio decoding (`src/replaced.cpp`, `config/mp3dec_asi.manifest`, `CMakeLists.txt`): implemented strict non-overlapping 2D screen-AABB cross-draw batching, `SubDraw` zero-`memmove` GPU buffer packing, CPU view-space transform baking + zero-copy 16-slot VS UBO deduplication, and algebraic zero-effect lighting elision for unlit/emissive UI quads (`mat_diffuse == 0`), collapsing steady main-menu batches from `144->77` down to **`144->53` (-31%)**, `gles draw` `9.4 -> 8.3 ms` (`gl` `8.8 -> 7.8 ms`), and Mali-G31 `swap` `10.8 -> 9.9-10.4 ms` (`err=0x0`, pixel-verified screenshot; toggleable via `REFROZEN_NO_UI_BATCH=1`). Replaced `Mp3dec.asi` `ASI_stream_open`/`close`/`process`/`seek` with native ARM64 NEON `libavcodec` (`AV_CODEC_ID_MP3`, enabled under `REFROZEN_FAST_FP=1`, opt-out via `REFROZEN_FAST_MP3=0`, 100% Online-safe), cutting the Miles audio thread CPU by **-65%** (`15.9% -> 5.5%` CPU, `TIME+ 1.06s -> 0.44s`), eliminating periodic MP3 decode frame spikes, and achieving `43.2-45.0 ms` (`22.2-23.15 FPS`) steady main menu with verified 44.1 kHz stereo PCM (`rms=2650.4`, `peak=14771`).
- Added Phase 7 LLVM IR PGO + Machine Function Splitting + ExtTSP + Targeted ThinLTO + Bitwise `x87::run::Guard` (`0041`, `CMakeLists.txt`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`, `docker/Dockerfile.r36h-cross`): converted `x87::run::Guard` and `ToD` to single-branch bitwise/unsigned checks so `llvm.expect` eliminates inline x87 fallbacks, added clean opt-in `REFROZEN_PGO_GENERATE` / `REFROZEN_PGO_PROFILE` CMake modes, profiled live Main Menu + Gameplay on R36H (`27,749` active functions), auto-selected the Top 48 hot TUs (`97.76%` of lifted execution weight) for `-O3 -flto=thin` + Top 400 symbol ordering (`lld --symbol-ordering-file`), and applied `-fprofile-use` + `-fsplit-machine-functions` + `-mllvm -enable-ext-tsp-block-placement` across all 242 TUs and 4 shared runtimes. Cut `game_cpu + gl_cpu` by **~4.5–5.0 ms (-23%)**, lifting native `640x480` steady main-menu speed to **`24.5–26.2 FPS` (`38.2–40.9 ms`, median `25.2 FPS`, +2.46x over 10.67 FPS baseline)** and full-3D Icecrown intro to **`32.6 FPS` (`30.7–30.9 ms`)** with `VmRSS = 268 MB`, `VmSwap = 0`, `err=0x0`, and 0 pageflip errors.
- Added Phase 8A/8B Pipelined GLES Render Thread, Compact Fast1 UBOs, Fast Runtime Dispatch, and NEON Pixel/Hotspot Paths (`0042`, `0043`, `src/replaced.cpp`, `config/game.manifest`): moved GLES pass submission, texture ops, and `SDL_GL_SwapWindow` onto a dedicated double-buffered Render Thread (overlap game CPU + GPU submission across RK3326 cores; fallback via `REFROZEN_GLES_SYNC=1`), split `Fast1` UBOs into compact `368 B` unlit / `1,504 B` lit vertex blocks + `48 B` modulate fragment block with GLES 3.2 `glBindVertexBuffer` VAO caching and uninitialized `PodVec` staging buffers, accelerated `recomp::Dispatch` (primary `game.dll` fast path) and `hle::CallThunk` (bypassing `ImportScope`/mutex when idle), replaced zero-filled `gl::Context` compaction buffers with `RawPodBuf`, added ARM64 NEON `ToArgb` and 16-bit texture repacking (`-60%` texture upload time), and replaced 3 pure-integer Online-safe hotspots (`f_6F4C85E0`, `f_6F5318F0`, `f_6F78AA10`, shadow-verified at `0 diff`). Doubled native `640x480` steady main-menu speed to **`48.1–51.8 FPS` (median `~50.2 FPS`, `19.3–20.8 ms`)** and lifted full-3D Icecrown intro to **`55.6–58.1 FPS` (`17.2–18.0 ms`)** with `VmRSS = 282.9 MB`, `VmSwap = 0`, `err=0x0`, 0 pageflip errors, and pixel-verified visuals.
- Added Phase 9A/9B/9C Tiered Multi-Texture UI Batching, HW Normalized Colors, Zero-Copy `MapDraw`, `Compact<uint16_t>` Fast-Paths, and Fresh Runtime PGO (`0044`, `0045`): switched vertex diffuse/specular attributes to hardware-normalized `GL_UNSIGNED_BYTE` + `.zyxw`, added fixed 28-byte `MtexVert` with tiered `1/4/8`-slot `kFast1Mod*Mtex` shaders (eliminating Mali-G31 8-sampler register pressure on single-texture batches; toggle via `REFROZEN_NO_MTEX_BATCH=1`), implemented zero-copy `MapDraw()` directly into staging slots (eliminating the second ~600 KB/frame vertex copy and ~100 KB/frame index loop), added UI quad-6 / repeated quad-list / sequential fast-paths in `Compact<uint16_t>` with 32-bit RGBA->ARGB swizzling, and re-captured fresh LLVM IR PGO profiles across Main Menu and live `(4)LostTemple.w3x` gameplay (`0` hash mismatches on all hot runtime paths). Lifted native `640x480` full-3D Icecrown intro to **`58.8–59.9 FPS` (`16.7–17.0 ms`, `48->25` batches)**, cut steady main-menu staging `-24%` (`2.6 -> 1.9 ms`, `VmRSS = 277.7 MB`), and verified live Skirmish gameplay (`(4)LostTemple.w3x`) at **`25.2–27.0 FPS` (`37.0–39.7 ms`)** with **`319->74` batches (-77%)** and **Core 1 GLES+Swap at `15.8–16.5 ms`** (`VmRSS = 523.3 MB`, `VmSwap = 0`, `err=0x0`).
- Added Phase 10A/10B/10C Core 0 Gameplay & DotA AI CPU Optimizations (`0046`, `src/replaced.cpp`, `config/game.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): added 5 shadow-verified (`64/64 PASS`, `0 diff` / `max_err=0`) native leaf replacements for hot gameplay picking, spatial-grid traversal, and light-cache lookup (`f_6F509910`, `f_6F5085F0`, `f_6F50BFC0` with 97.8% bounding-sphere fast-reject, pure-integer Online-safe `f_6F47D8A0` with inlined `f_6F47D750` + fast `TSGrowableArray` append, and `f_6F7B5F20` with 98.9% light-cache hit), added `#ifdef REFROZEN_PGO_GENERATE`-only gameplay counter-reset and clean flush hooks (`REFROZEN_PGO_RESET_FILE` / `REFROZEN_PGO_FLUSH_FILE`), captured 100% Gameplay-Only LLVM IR PGO profiles across `(4)LostTemple.w3x` and `DotA AI v6.90G`, refreshed `config/r36h_hot_tus.cmake` (Top 52 Gameplay TUs, `93.79%` weight) and `config/r36h_hot_order.txt` (Top 400 Gameplay symbols), and rebuilt Pass 2 across all 242 lifted TUs and 4 runtime DSOs. Lifted live `(4)LostTemple.w3x` skirmish gameplay to **`27.7–32.6 FPS` (median `35.7 ms`, `30.7–36.1 ms`, `+12–21%` FPS)** and boosted live **`DotA AI v6.90G`** gameplay by **`+58%` (`-32.5 ms/frame`, from `11.2 FPS` / `89.0 ms` up to `17.7–19.7 FPS` / `50.7–63.8 ms`, median `56.5 ms`)** with zero map-load regression (`164s`) and `err=0x0`.
- Added Phase 11A/11B Core 0 `game.dll` Hotspot Replacements, `gl::Context`/`GlesDevice` Light Dirtying, Inline `Dispatch`/`x87::ConstValue`, and Full Gameplay-Only PGO (`0047`, `0048`, `src/replaced.cpp`, `config/game.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): added 13 native replacements covering ~22.3% of `game.dll` execution weight (9 pure-integer/exact-comparison Online-safe including NEON `vqaddq_u8` `f_6F73B230`, 16x16 fog/minimap LUT blitter `f_6F751EE0`, deterministic SW float mul/add `f_6F6EEE20`/`f_6F6EF000`/`f_6F6EEC00`, handle lookup `f_6F03FA30`, ctz bitmask scanner `f_6F49F1E0`, 2D AABB `f_6F719E80`, min-heap `Pop()` `f_6F46C9C0`; plus 4 `REFROZEN_FAST_FP=1`-gated frustum-cull/picking hotspots `f_6F7B7510`, `f_6F73B120`, `f_6F4D2D70`, `f_6F0116E0`, all shadow-verified at `0 diff` / `max_err=0`), added value-unchanged early-outs and per-light dirty masks in `gl::Context` + flat 8-light array in `GlesDevice` (`0047`), inlined `recomp::Dispatch`'s primary `game.dll` fast path in `lifted.h` and `x87::run::ConstValue` in `x87.h` (`0048`), and rebuilt Full Gameplay-Only PGO Pass 1+2 with Top 68 Hot TUs (`96.91%` weight) and Top 450 ordered symbols. Lifted native `640x480` live `(4)LostTemple.w3x` gameplay to **`29.9 FPS` median (`30.7–34.9 ms`, peak `32.6 FPS`, `rt = 15.1–16.0 ms`)** and live **`DotA AI v6.90G`** gameplay to **`21.3–23.7 FPS` (median `45.7 ms` steady / `46.9 ms` with overlay, `-10.8 ms` vs Phase 10B and ~2x faster than Phase 9C `11.2 FPS`)**, with `err=0x0`, `VmSwap = 0`, and pixel-verified screenshots.
- Added Phase 12A/12B/12C Map Loading Optimization and Weighted PGO (`10x Gameplay + 1x Loading`) (`src/replaced.cpp`, `config/{msvcr80,storm,ijl15}.manifest`, `CMakeLists.txt`, `docker/Dockerfile.r36h-cross`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): profiled live map loading on R36H and replaced 19 verified loading hotspots — 18 pure-integer bit-exact Online-safe functions across `msvcr80.dll` (`_vsnprintf`, `_strnicmp`, `_stricmp`, `strtol`, `strlen`, `memset`, `strcmp`, `strchr`, `strncmp`, `memcpy`, `memmove`, `strrchr`, `strcpy`, `strncpy`) and `Storm.dll` (`SStrHash` Jenkins `lookup2`, `SStrCmpI`, `SStrCopy`, `SStrChr`), plus native ARM64 NEON `libjpeg-turbo` (`libjpeg.so.62`) BLP1 JPEG decoding for `ijl15.dll!ijlRead` under `REFROZEN_FAST_FP=1` (all shadow-verified with `0` mismatches; `ijlRead` `32/32 PASS` at `max_px_diff=1`). Merged separate Loading-only and Gameplay-only LLVM IR PGO profiles at `10x Gameplay + 1x Loading` while keeping `config/r36h_hot_tus.cmake` (Top 68 TUs, `97.36%` gameplay weight) and `config/r36h_hot_order.txt` (Top 450 symbols) strictly Gameplay-only. Cut **`DotA AI v6.90G` map load time by -38% (`~164s -> 102s`, `-62s`)** and **`(4)LostTemple.w3x` load time (`~55–66s -> 49s`)**, while further improving Gameplay FPS (**LostTemple `33.0 ms` med / `30.3 FPS`**, **DotA AI `43.0 ms` med steady / `23.3 FPS`, peak `24.0 FPS`**, Main Menu `49.8–52.9 FPS`, Intro `58.5–59.9 FPS`, `err=0x0`, `VmSwap = 0`, pixel-verified screenshots).
- Added Phase 13 Core 0 Gameplay FPS Push (`0049`, `0050`, `src/replaced.cpp`, `config/{mss32,game}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): implemented whole-function 6-bit EFLAGS dead-flag elimination in `recomp_lift` (eliding/narrowing `51.9%` of `469,585` flag-writing ops), pure-integer nibble-LUT `Parity` (eliminating AArch64 GPR-to-NEON roundtrips) and pre-masked `Flags::misc`, cutting `.text` by `-4.18 MB` (`-3.57%`); added ARM64 NEON `ToArgb` paths (`-74%` weight), NEON dense-range `DrawElements` + sequential `DrawVertices` gather, 3D lit skip-bake/AABB offloading to Mali-G31 VS (`-60%` Core 0 staging `st`), and a lean `hle::CallThunk` fast path; replaced `Mss32.dll` software PCM mixer hotspots (`f_2113D205` and `f_2113D047` via ARM64 NEON, shadow-verified `64/64 PASS 0 diff`), `game.dll` spatial grid visitor `f_6F4A8240`, and guard-variable env checks (`29M` calls); and rebuilt with fresh `10x Gameplay + 1x Loading` Weighted PGO. Lifted live native `640x480` **`(4)LostTemple.w3x` gameplay to `34.5 FPS` median (`29.0 ms`, peak `40.7 FPS`, `+13.8%`)** and **`DotA AI v6.90G` to `24.4–24.7 FPS` median (`40.5–41.0 ms`, peak `26.5 FPS`, `99s` load)** with `err=0x0`, `VmSwap = 0`, and pixel-verified screenshots.
- Added Phase 14 Core 0 Final Push (`0051`, `src/replaced.cpp`, `config/{game,mss32}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): replaced 9 remaining gameplay hotspots across `game.dll` and `Mss32.dll` (5 pure-integer Online-safe: minimap fog-of-war alpha blitter `f_6F356240`, Miles 16-bit mono PCM resampler/mixer `f_2113A432`, render-batch sort comparator `f_6F5083C0`, ARM64 NEON 2D fog-of-war bitmask loop `f_6F406B00`, 48-byte matrix copy `f_6F513690`; plus 4 `REFROZEN_FAST_FP=1`-gated: 3x3->4x3 matrix copy `f_6F00C910`, 6-plane frustum-AABB cull `f_6F719ED0`, ARM64 NEON 4x4 matrix multiply `f_6F4B5050`, 4x3->4x4 matrix expand `f_6F5268D0` — all 9 shadow-verified `64/64 PASS, 0 diff`) and replaced zero-initialized `std::vector<int16_t>` MP3 PCM staging with uninitialized `RawPcmBuf`; added ARM64 NEON 16-pixel quantized `ToArgb` (`-83%` weight) and unrolled/NEON `DrawVertices` gather (`gl_draw_test`/`gl_texture_test` `0 failures` on ARM64), direct `sl.vs_ubos` packing for 3D lit `Fast1VsLitUniforms` in `GlesDevice::DrawImpl` (`-32%` weight), and a flat contiguous secondary-module table in `DispatchFallback` (`-41%` weight); and rebuilt with fresh `10x Gameplay + 1x Loading` Weighted PGO (`-11.9%` total gameplay block count, `97.35%` Top-68 TU coverage). Lifted live native `640x480` **`(4)LostTemple.w3x` gameplay to `38.5–38.9 FPS` median (`25.7–26.0 ms`, peak `41.0 FPS`, `+12.2%` FPS, `49s` load)** and **`DotA AI v6.90G` to `24.8–26.1 FPS` median (`38.3–40.4 ms`, peak `28.7 FPS` at `34.9 ms`)** with `err=0x0`, `VmSwap = 0`, and pixel-verified screenshots.
- Added Phase 15 Core 0 GL/GLES + `game.dll` + Audio/NEON Pass 3 (`0052`, `src/replaced.cpp`, `config/game.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): replaced 10 remaining `game.dll` gameplay hotspots (6 pure-integer/exact Online-safe: `f_6F6EEEF0`, `f_6F483E70`, `f_6F4D8550`, `f_6F5272D0`, `f_6F5086D0`, `f_6F50D130`; plus 4 `REFROZEN_FAST_FP=1`-gated: bone/node transform `f_6F512D40`, terrain tile lookup `f_6F747450`, matrix-stack dispatch `f_6F50D240`, ARM64 NEON skeletal bone matrix averaging `f_6F50C610`), tuned `f_6F356240` (row-cached + ARM64 NEON `vld4q_u8`/`vst4q_u8` minimap fog blitter), `Mss32.dll!f_2113A432` (ARM64 NEON 2x 22050->44100 Hz PCM upsampler), and `Storm.dll!f_150348A0` (single-pass LUT Jenkins hash) — all 12 live-exercised functions shadow-verified `64/64 PASS (0 diff / err=0)`; cached `Mtex` VS UBO & `DecodeFvf`, added ARM64 NEON index clamping/offsetting and hoisted `Mtex` vertex copies in `GlesDevice::DrawImpl`, and optimized `gl::Context::Light` (NEON `POSITION`, 16-byte XOR) and `gl::Context::DrawVertices` (`gl_draw_test`/`gl_texture_test` `0 failures` on ARM64); and rebuilt with fresh `10x Gameplay + 1x Loading` Weighted PGO (`0` hash mismatches on `src/replaced.cpp` and hot runtime paths). Broke **40 FPS median** on native `640x480` **`(4)LostTemple.w3x` (`24.95 ms` = `40.1 FPS`, peak `43.1–44.1 FPS`, `st = 1.3 ms`, `rt = 19.7 ms`, `49s` load)** and lifted **`DotA AI v6.90G`** to **`38.5 ms` clean / `37.4 ms` early-game (`26.0–26.7 FPS`, peak `29.1–31.7 FPS`, `rt = 32.2 ms`, `100s` load)** with `err=0x0`, `VmSwap = 0`, and pixel-verified screenshots.
- Added Phase 16 Static-Link Cross-TU ThinLTO, FastThunk/Inline Thunk Dispatch, Leaf Hotspots, and Hybrid 3D-Only Render Scale (`0053`, `CMakeLists.txt`, `src/replaced.cpp`, `config/{game,storm}.manifest`, `ports/{Refrozen.sh,refrozen.cfg}`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): statically linked all 6 core runtime libraries (`recomp_image`, `recomp_x87`, `recomp_hlsl`, `recomp_gfx`, `recomp_runtime`, `recomp_opengl`) into `refrozen` with CMake `WHOLE_ARCHIVE` and Pass 2 cross-TU ThinLTO (eliminating PLT/GOT overhead and runtime `.so` files), added an inline thunk range check in `lifted.h` (`DispatchFallback` `-55%`) and a flat 16-byte `FastThunk` table in `hle.cpp` (`CallThunk` `-49%`), replaced 5 high-ROI leaf/loop hotspots (`Storm.dll!f_15001000` CRC32, `game.dll!f_6F4C8520` key hash, `f_6F759D60` fog tile sync, `f_6F47DA10` grid visitor, `f_6F74CAB0` terrain lookup — all live-exercised shadow-verified `64/64 PASS 0 diff`), implemented **Hybrid 3D-Only Render Scale** (`render_scale < 1.0`, configurable in `ports/refrozen.cfg`, default `1.0`) rendering 3D world draws into a scaled offscreen FBO with `glInvalidateFramebuffer` depth discard and compositing onto `FBO 0` so all 2D UI/HUD/text/minimap render at razor-sharp native `640x480`, and rebuilt with fresh `10x Gameplay + 1x Loading` Weighted PGO. Lifted native `640x480` **`DotA AI v6.90G` to `27.8 FPS` median (`35.95 ms`, `+1.8 FPS`, peak `31.2 FPS`, load `95s` `-5s`)** and **`(4)LostTemple.w3x` to `40.5 FPS` median (`24.70 ms`, peak `43.3–44.6 FPS`, load `48–49s`)**; with optional `render_scale=0.75` Hybrid 3D-Only, Main Menu jumps to **`58.5 FPS` (`17.10 ms`, `+10.0 FPS`)**, LostTemple hits **`40.7 FPS` (peak `45.2 FPS`, GPU `rt -2.5 ms`)**, and DotA AI gains **`-4.2 ms` GPU headroom (`rt = 28.2 ms`)** with razor-sharp native `640x480` UI (`err=0x0`, `VmSwap = 0`, visually verified screenshots).
- Added Phase 17 Pure Map Loading Screen Optimization + Combined `3:1` Weighted PGO & Loading ThinLTO (`0054`, `src/replaced.cpp`, `config/{game,storm}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): added a 100% Online-safe loading-bar `Present()` VSync throttle (`~8.3 Hz` / `120 ms` interval on 2D-only loading frames, opt-out via `REFROZEN_NO_LOAD_THROTTLE=1`, zero impact on Intro/Menu/Gameplay), coalesced `GuestMemory::Decommit` into a single `mmap(PROT_NONE, MAP_FIXED)` call per contiguous free range (eliminating thousands of per-4 KB-page `mmap` syscalls and TLB shootdowns during `VirtualFree`), replaced 15 pure-integer bit-exact Online-safe `Storm.dll`/`game.dll` loading hotspots (`HashString`, `SStrCmp`, `SStrPrintf`/`SStrVPrintf`, `SStrHashHT`, `SHA1_Transform`/`SHA1_Update`, `TSHashTable::Ptr`, SLK `C;Y;X;K` parser, JASS lexer `NextChar`, `TSGrowableArray::Reserve`, type-name matcher, stride-`0x18` linear scan — all shadow-verified `64/64 PASS 0 diff`, cutting `DispatchFallback` loading calls `-48.4%`), and rebuilt Pass 2 with **`3:1` Weighted PGO** + **Top 15 Loading-only TUs added to ThinLTO** (`88.32% -> 98.81%` loading coverage) while keeping `r36h_hot_order.txt` strictly Gameplay-only Top 450 symbols. Cut **`DotA AI v6.90G` map load time from `95s -> 76.0s` (`-19.0s` / `-20.0%`)** and **`(4)LostTemple.w3x` load time from `48–49s -> 42.35s` (`-6.2s` / `-12.8%`)** while simultaneously improving native `640x480` gameplay speed (`LostTemple` **`40.5 -> 42.4 FPS` median, peak `50.0 FPS`**, `DotA AI` **`27.8 -> 27.9 FPS` median**, Main Menu **`48.5 -> 49.0 FPS`**, `err=0x0`, `VmSwap = 0`, visually verified screenshots).
- Added Phase 18 Map Loading Round 2 + RK3326 ARMv8 Hardware `sha1`/`crc32` & NEON Hot Loops (`src/replaced.cpp`, `config/{game,storm}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): replaced 8 top unreplaced map-loading hotspots (`game.dll` `#1 f_6F75C550` mesh/terrain normal smoother under `REFROZEN_FAST_FP=1`, JASS Flex DFA `yylex` `f_6F45FF30` with inlined `NextChar`, 2D pathing check `f_6F4A0E80`, SLK cell getters `f_6F4CB320`/`f_6F4CB3F0`, `__security_check_cookie` `f_6F7E1059`; plus `Storm.dll` pure-integer zlib 1.1.x `inflate_fast` `f_1503F630` and `inflate_flush` `f_1503F4F0`), accelerated `Sha1TransformNative` and `Storm.dll!f_15001000` with runtime-detected RK3326 ARMv8 `+crypto` (`sha1`) and `+crc` (`crc32`) hardware extensions, upgraded `f_6F6FA2A0` to 4x unrolled ARM64 NEON `vceqq_u32` (`-74%` block count) and `f_6F706B40` to boolean `AsciiStricmpEq` (all 12 Phase 18 functions shadow-verified `64/64 PASS 0 diff` / `max_err=0`), and rebuilt Pass 2 with fresh `3:1` Weighted PGO (`-16.4%` total loading block sum, `96.64%` gp + `98.19%` loading ThinLTO coverage, Gameplay-only Top 450 symbol order). Further cut **`DotA AI v6.90G` map load time from `76.00s -> 68.94s` (`-7.06s`, `-95.1s` / `-58%` vs Phase 10 `164s`)** and **`(4)LostTemple.w3x` load time from `42.35s -> 40.17s` (`-2.18s`)** while maintaining native `640x480` gameplay speed (`LostTemple` `41.7 FPS` med / peak `48.5 FPS`, `DotA AI` `27.4 FPS` med / peak `30.5 FPS`, Intro `57.5 FPS`, `err=0x0`, `VmSwap = 0`, visually verified screenshots).
- Added Phase 19 Loading + Gameplay Hotspots, NEON `FastSStrHash` / 64-bit `inflate_fast`, Direct-TEB `TlsGetValue`, Fresh `3:1` Weighted PGO, and Default vs Max Settings A/B (`src/replaced.cpp`, `config/{game,storm,msvcr80}.manifest`, `config/r36h_hot_tus.cmake`, `config/r36h_hot_order.txt`): replaced 7 unreplaced loading hotspots (`f_6F74CC90`, `f_6F4D23E0` INI parser, direct `c.fs_base` TEB `f_6F6D98E0`, `f_6F7523C0`, `Storm.dll` `f_1503EEB0` `huft_build` & `f_1500D240` Wave ADPCM 16-bit, `msvcr80.dll` `f_78144ED0` `strstr`), accelerated `FastSStrHash` with page-safe ARM64 NEON (`-22.2%` blocks) and `inflate_fast` with 64-bit bit-buffer refill (`-26.4%` blocks), upgraded `f_6F7B5F20` to a 100% native miss path and added `f_6F7B6DC0` 6-plane frustum extraction (all shadow-verified `64/64 PASS 0 diff` / `max_err<=1e-4`), and rebuilt Pass 2 with fresh `3:1` Weighted PGO (`96.56%` gp + `97.92%` loading ThinLTO coverage, Gameplay-only Top 450 order). Cut **`(4)LostTemple.w3x` load time below 40s (`40.17s -> 39.09s`)** and lifted **`DotA AI v6.90G` native `640x480` gameplay to `28.4–28.7 FPS` median (`34.80–35.15 ms`, `+1.0–1.3 FPS`, peak `31.2 FPS`, load `68.45s`)** and **`(4)LostTemple.w3x` to `42.0 FPS` median (peak `48.3 FPS`)**; verified **Max Settings** (High quality + Unit Shadows + Occlusion at native `640x480`) runs cleanly at **`37.3 FPS`** (LostTemple, `38.89s` load) and **`25.6 FPS`** (DotA AI, `68.18s` load) with `err=0x0`, `VmSwap = 0`, and visually verified screenshots.

### Fixed
- Fixed per-frame `ERROR: Could not queue pageflip: -22` spam on SDL3 KMSDRM (RK3326 kernel 4.4) by keeping swap interval at `1` on KMSDRM instead of requesting unsupported async pageflips.
- Fixed `SIGSEGV` at `0x8` during draw submission from the initial M1 GLES skeleton returning null pointers from `MapDraw()`.
- Fixed shader compilation failure on Mali-G31 `v1.r13p0` caused by vertex-stage SSBO usage (`GL_MAX_VERTEX_SHADER_STORAGE_BLOCKS == 0`).
- Fixed gamepad right-click (and D-Pad camera pan) not working during gameplay when `EscMenuMainPanel` remained flagged visible (`+0x108 == 1`) while its parent `CEscMenu` was hidden; menu detection now requires `CEscMenu +0x108 != 0`.
- Fixed Left Analog virtual cursor getting stuck before the right-hand command card skills after in-game `SetCursorPos` calls by keeping the analog cursor synchronized with the real guest cursor (`g_mouse_x`/`g_mouse_y`) and guest screen bounds.
- Implemented `user32.dll!GetWindowPlacement` (`0041`), fixing a shutdown crash (`FATAL: unimplemented import user32.dll!GetWindowPlacement`) when quitting Warcraft III cleanly via the Quit menu or `Select + Start`.
- Defaulted `REFROZEN_WATCHDOG_SECS=0` in `ports/Refrozen.sh`, preventing the 5-second `SIGUSR2` hang-dump signal from triggering an async-signal-unsafe `libgcc_s` unwind fault during long custom-map / DotA JASS loads on RK3326.
- Fixed a latent Phase 10 bug in `f_6F7B5F20` (`src/replaced.cpp`) where the `1.0 / 1024.0` constant at `0x6F985BC0` was read as a 32-bit `float` (`0.0f`) instead of a 64-bit `double`, which had forced spatial light lookups into `bucket=0` cache misses.

---

## Upstream History (`retronative/refrozen`)

## [0.3.0-alpha.1]: 2026-12-14, Linux alpha (experimental, source only)

The first Linux build of reFrozen, for developers and testers. **Nothing changes for Mac users:
stay on 0.2.1** (no new Mac app; `VERSION` stays 0.2.1). There is no Linux package: you build
from a source checkout with your own game files. Details and the exact commands are in
[reference/LINUX.md](reference/LINUX.md).

### Added

- **Linux x86-64 support** (tested on one Ubuntu 26.04.1 machine without a GPU): sockets on Linux
  (epoll; runtime patch 0030), a lift byte-identical to the macOS one for the same game files, and
  a terminal first-run setup and launcher, `scripts/linux_setup.py`: dependency check, your
  installers and CD keys (typed without echo, passed only to the installer), install, recompile,
  launch. Data in `~/.local/share/reFrozen`.
- Mutants for code only one platform compiles run on that platform and are reported SKIPPED-HOST
  elsewhere.

### Verified (software rendering only)

- A full 65-minute DotA 6.83d AI match with nine computer players, to the score screen, without a
  crash, under Xvfb with software Vulkan (lavapipe): about 12–23 fps for the first 36 minutes,
  then about 10 fps. That match ran from an install made on a Mac; an install made on Linux by the
  setup was verified identical and reached the main menu.

### Known issues and limits

- **No real GPU has been tested.** Volunteers welcome: see [CONTRIBUTING.md](CONTRIBUTING.md).
- **Sound has not been heard:** audio ran on SDL's dummy driver.
- Developer setup only: a source checkout and the full toolchain (clang, SDL 3, FFmpeg, StormLib,
  ...). No graphical setup, desktop entry or package. arm64 Linux and LAN games with other
  machines are untested.

## [0.2.1]: 2026-10-30, maintenance

A maintenance release of 0.2.0 Beta. The full notes are on the
[release page](https://github.com/retronative/refrozen/releases/tag/v0.2.1). The SHA-256 of
`reFrozen-0.2.1.dmg` is `576a1e5836251c23b9751c7dded8922faf280c81de4f56b0fae820990a47a3cc`.

### Fixed

- **The intermittent crash in long AI matches** (a known issue of 0.1.0 and 0.2.0). A map's trigger
  that waited, then asked which unit attacked (`GetAttacker`, for attacks on any of a player's units
  or on one unit), could find that the game had discarded the event's information during the wait,
  and the game stopped. reFrozen now answers "no unit" in that case, as the game does for a unit that
  has left the game, and play continues. Verified with a regression test and mutation testing for
  both kinds of attack event, a test map that forces the condition, and a real DotA AI match in
  which the guard took effect and the game continued without a crash.

### Known issues

- **A related handle-reference issue is not fixed.** In the same situation, the game may have
  reused the reference the trigger still holds, so the answer can in rare cases be a different
  unit instead of none. It does not stop the game, but a map's script may then act on the wrong
  unit. It is unresolved and under investigation; this release does not fix every issue related
  to the crash.
- As in 0.2.0: Terror of the Tides stops the game when you start it; saved games of DotA v6.83d AI
  (PMV 1.42 EN) can't be loaded; the game opens on the Mac's main display; short pauses while the
  game loads, and an occasional freeze of about a second during a match.
- LAN games with the original Windows 1.26a client stay experimental; official testing is planned
  for 0.2.2.

## [0.2.0]: 2026-10-30, Beta (LAN multiplayer)

reFrozen 0.2.0 Beta adds LAN multiplayer between Macs to the offline game of 0.1.0. The full notes,
with the requirements, the known issues and the experimental status of games with the Windows
1.26a client, are on the [release page](https://github.com/retronative/refrozen/releases/tag/v0.2.0).

### Added

- Mac-to-Mac LAN games: hosting, finding games on the local network, joining, the lobby and chat.
- Custom map download when you join a game whose map you don't have.
- Hosting works with a VPN as the Mac's primary network connection: the game's LAN announcements go
  to each local network.
- The game's launcher carries reFrozen's name and a description of why it uses the local network,
  for macOS's local network permission.
- Installer: a refined progress bar (the light sweeps the whole track, a softer fill and a glowing
  progress edge; it stays still when Reduce Motion is on).

### Changed

- The game's clock follows Windows' standard 64 Hz system timer, as the original client does: the
  game draws up to 64 frames a second and runs its timers at the original cadence (0.1.0 drew
  about 170 frames a second, with its timers run one by one).

### Known issues

- **An intermittent crash in long AI matches** (as in 0.1.0). It happens occasionally in long
  matches with many computer players, and has also occurred on the dedicated test Mac. Its
  mechanism has been identified: a unit that a map's script still refers to across a wait can
  be removed during that wait, and the script's next lookup of it then fails. A fix is not
  verified yet; it is planned for 0.2.1. If it happens to you, please report it with the crash
  report from `~/Library/Application Support/reFrozen/crashes`.
- **Terror of the Tides (The Frozen Throne's Sentinel campaign) stops the game when you start it.**
  The game plays its opening cinematic through DirectShow, which reFrozen does not provide, and
  does not recover when that fails. The Founding of Durotar starts and its opening sequence plays (the rest of that campaign is
  not verified); the other campaigns are not verified yet.
- **Saved games of one map version, DotA v6.83d AI (PMV 1.42 EN), can't be loaded** (as in 0.1.0).
- **The game opens on the Mac's main display** and can't be moved to another display. To play
  on an external monitor, make it the main display in System Settings → Displays before you
  start the game.

## [0.1.0]: 2026-10-27, alpha (offline only)

reFrozen 0.1.0 (alpha, offline), the first public pre-release: Warcraft III: The Frozen Throne 1.26a
recompiled to run natively on Apple silicon Macs with macOS 14 or later, built on your Mac from your
own game files. The full notes, with the requirements and installation steps, are on the
[release page](https://github.com/retronative/refrozen/releases/tag/v0.1.0).

### What works

- Offline custom games: Single Player → Custom Game, including DotA maps you supply and DotA AI maps
  with computer players; choosing a hero by mouse.
- Sound, mouse and keyboard; fullscreen (Ctrl+Cmd+F switches to a window); Retina displays.
- Replays are written, and can be played back in the game.

Verified display configurations, from human playtests on an Apple M5 MacBook (the game's saved
settings): 1600 × 1200 and 2940 × 1912, both 32-bit colour, 60 Hz. No other resolution or display
mode is marked verified.

### Known limitations (alpha)

- **An intermittent crash in long AI matches.** It was seen 6 times in 12 runs on a development Mac
  running other heavy work at the same time. It was not seen in 3 clean 30-minute runs on a dedicated
  test Mac. Its cause is not known and it is not fixed. If it happens to you, please report it with
  the crash report from `~/Library/Application Support/reFrozen/crashes`.
- **A short pause before loading starts** (about half a second) when you select a map and when you
  press Start Game. The game fades its music out there and draws no frames meanwhile. This comes
  from the game itself.
- **The loading bar freezes for a few seconds** while a large map loads: one step of about 4.5 s on
  an M1 and less on newer Macs, plus shorter ones. Audio may stutter during match loading. Gameplay
  itself runs smoothly.
- The scoreboard may show expanded during a match.
- **Saved games of one map version, DotA v6.83d AI (PMV 1.42 EN), can't be loaded.** Saving works,
  but loading such a save shows "There was an error trying to load the save game. The save file is
  unavailable or corrupted.", and then the game crashes and closes. Your save files are not
  changed. This is specific to that map version, not to DotA AI maps in general: saving and loading
  work on a standard map (Booty Bay) and on DotA v6.78c AI 1.4e. How the original Warcraft III
  client behaves with this map version's saves has not been checked yet.

### Not in this release

LAN and private multiplayer, iCCup and Battle.net. Network menus are present but not supported.

### Checksum

`reFrozen-0.1.0.dmg` SHA-256: `0658af0ad31185e83b5b6af14e6eec7589a6c3a5739b394b759098eff4e46153`
(tag `v0.1.0`, commit `57a0db5`). The app is ad hoc signed and not notarized: see
[Getting started](docs/getting-started.md) for opening it.

[Unreleased]: https://github.com/retronative/refrozen/compare/v0.2.1...HEAD
[0.2.1]: https://github.com/retronative/refrozen/releases/tag/v0.2.1
[0.2.0]: https://github.com/retronative/refrozen/releases/tag/v0.2.0
[0.1.0]: https://github.com/retronative/refrozen/releases/tag/v0.1.0
