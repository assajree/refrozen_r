# Changelog

All notable changes to **reFrozen — Warcraft III: The Frozen Throne 1.26a (R36H / R36S Port)** are documented in this file.
Entries are written in plain, player-friendly English for use in release notes.

Versioning for this R36H port starts at `0.1.0` and uses `r36h-vX.Y.Z` Git tags so they do not conflict with upstream `retronative/refrozen` tags (e.g. `v0.3.0-alpha.1`).

## [Unreleased]

### Added
- Native ARM64 (`aarch64`) cross-build toolchain on Debian Trixie (`GLIBC 2.41` compatible with `playOS`), targeting Cortex-A35 with cross-compiled SDL `3.2.30` (`KMSDRM`/`EGL`/`GLESv2`/`ALSA`) and a lightweight GBM shim (`libmali_gbm_shim.so`) for Mali-G31.
- Full OpenGL ES 3.20 (`#version 320 es`) fixed-function rendering backend (`gles_device.cpp`) with hardware VAO vertex attributes (no vertex-stage SSBO required on Mali-G31 `v1.r13p0`), software DXT1/DXT3/DXT5 decoding fallback, and varying-based clip-plane fallback.
- Optional `REFROZEN_GLES_TEX16=1` mode to repack textures to 16-bit formats (`GL_RGBA4`, `GL_RGB5_A1`, `GL_RGB565`), reducing peak menu RAM to ~274 MB on 1 GB DDR3L handhelds.
- Built-in SDL3 Gamepad → Virtual Mouse/Keyboard bridge (`GO-Super Gamepad` `484b:1100`): Left Stick cursor, Right Stick camera pan, `B`/`A` left/right click (respecting `playfe.cfg` `swap_ab`), `X` Enter, `Y` Esc, D-Pad arrows, `L1`/`R1` Shift/Ctrl, `L2`/`R2` `A`/`S`, `L3` `F1`, and `Select + Start` clean exit (`rightstick`/`b15` intentionally unbound due to the R36H `Vol+` hardware quirk).
- Ready-to-run `playfe` launcher script (`ports/Refrozen.sh`) that exports full `SDL_GAMECONTROLLERCONFIG`, enables `640×480` native output and 16-bit textures, reads `swap_ab` from `playfe.cfg`, and creates a case-sensitive `/tmp/refrozen-game` view without modifying the original game data folder.

### Improved
- Accelerated Mali-G31 draw submission ~56× (`2,021 ms → 36 ms` for ~140 draws) using ring-buffered UBOs/VBOs with `GL_MAP_UNSYNCHRONIZED_BIT` and fragment-uniform deduplication.
- Added `mediump` (`fp16`) 1-stage fast-path shaders (`fast1_prog_` and `fast1_opaque_prog_` without `discard` to preserve Early-Z / Forward Pixel Kill) and lazy front-buffer sync, cutting GPU frame time ~4.2× (`198 ms → 47 ms`).
- Reported the device's native `640×480` resolution on GLES-only builds (instead of inflating the desktop floor to `1024×768`) and added optional `REFROZEN_RES_W`/`REFROZEN_RES_H`/`REFROZEN_RES_BPP` overrides. Combined optimizations lifted main-menu speed ~15.5× (`0.44 → 5.5–6.8 FPS`, `err=0x0`).

### Fixed
- Fixed `SIGSEGV` at `0x8` during draw submission from the initial M1 GLES skeleton returning null pointers from `MapDraw()`.
- Fixed shader compilation failure on Mali-G31 `v1.r13p0` caused by vertex-stage SSBO usage (`GL_MAX_VERTEX_SHADER_STORAGE_BLOCKS == 0`).
