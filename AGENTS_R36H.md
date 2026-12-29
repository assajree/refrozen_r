# AGENTS_R36H.md — reFrozen R36H / R36S Operational Guide

R36H-specific operational rules and guardrails for porting **`retronative/refrozen`** (*Warcraft III: The Frozen Throne* 1.26a static recompilation) to the **R36H / R36S** handheld console (`playOS` ARM64).

Upstream rules remain in [`AGENTS.md`](./AGENTS.md). Verified hardware, OS, gamepad, TUI, and comparative `open-realm` benchmark facts live in [`R36H_KNOWLEDGE.md`](./R36H_KNOWLEDGE.md).

---

## 1. Upstream Git & Proprietary File Hygiene
* Keep R36H docs/configs cleanly separated from upstream (`AGENTS_R36H.md`, `R36H_KNOWLEDGE.md`, future `docker/`, `ports/`).
* **Check Existing Upstream Files Before Writing**: Before replacing a root file (e.g., `CHANGELOG.md`), check whether upstream already has one and preserve its entries rather than overwriting.
* **Never commit** game binaries, MPQs, lifted C++ code, or generated artifacts (`/game`, `/generated`, `/tools`, `*.exe`, `*.dll`, `*.mpq`, `*.w3m`, `*.w3x`, `build/`).
* **Read-Only Source Game Data**: `/mnt/d/Game/Warcraft III` (Patch 1.26a) must **never** be modified, moved, or overwritten. Mount read-only (`:ro`) in Docker.

## 2. Communication, Console UI & Script Standards
1. **User Communication Language (Thai)**: Always communicate, explain, and write summaries in **Thai (ภาษาไทย)**. Technical terms, code symbols, paths, commands, comments, and git commit messages remain in English.
2. **Handheld Scripts (English Only, Unix LF)**: Every `.sh` script under `ports/` must output **100% ASCII English** with **Unix LF (`\n`)** line endings.
3. **Menu-Launched Script Deadlock Ban**: Never run `systemctl restart/stop playfe.service` or `emulationstation.service` from inside a menu-launched `.sh` script (causes a 90s systemd cgroup deadlock).
4. **SSH-Driven KMSDRM Test Workflow**: When launching a KMSDRM app over SSH for automated testing, never run on top of an active `playfe.service` (causes DRM master, audio, and input contention). Wrap with `trap` so `playfe.service` always restarts on exit:
   ```bash
   trap 'echo ark | sudo -S systemctl start playfe.service >/dev/null 2>&1' EXIT INT TERM
   sudo systemctl stop playfe.service
   sleep 1
   /roms/ports/<launcher>.sh [args]
   ```
5. **Safe Process Checks & Atomic Deploy**:
   * Check running processes with **`pidof <basename>`** (never `pgrep -f`).
   * Avoid `ETXTBSY` by uploading as `<file>.new`, `chmod 755`, then `mv -f <file>.new <file>`.
   * For large binaries (`refrozen` ~122 MB) over R36H WiFi 2.4 GHz, compress with **`gzip -1`** (`~47 MB`) before `scp` with `timeout>=600`, then `gunzip -c <file>.gz.new > <file>.new`, `rm`, `chmod 755`, `mv -f`, `sync`, and verify `sha256sum`. If `Text file busy` occurs while `pidof refrozen` is empty, check `ps aux | grep sftp-server` for an orphaned upload holding the inode.
6. **NTFS Search Hygiene**: Never run unbounded `find` over `/mnt/d/r36h/` (slow traversal over `target/`/`build/`). Always scope to targeted subdirectories.
7. **TUI Standards**: Future config tools (`dialog` on `/dev/tty1` + `gptokeyb`, zero `fb0_mirror`) must follow the rules documented in `R36H_KNOWLEDGE.md` §4 (dynamic A/B mapping, orphan `gptokeyb` cleanup, `--menu --default-item`, never `--radiolist`).
8. **Changelog & Versioning**: Update root `CHANGELOG.md` (plain player-friendly English, Keep a Changelog style) under `## [Unreleased]` at each completed milestone, and cut releases with `r36h-vX.Y.Z` Git tags (starting from `0.1.0`) to avoid colliding with upstream tags (`v0.3.0-alpha.1`).
9. **Governor Lock & Clock Ceiling**: Launcher scripts (`ports/*.sh`) may lock CPU/DMC/GPU governors to `performance` via `sudo -n` (user `ark` has `NOPASSWD: ALL`) **only** with a `trap` restoring original governors (`conservative`/`dmc_ondemand`/`simple_ondemand`) on `EXIT INT TERM HUP`, and must **not** use `exec` for the game binary (which bypasses the `EXIT` trap). Keep clocks within `playOS` default `scaling_max_freq` (`1.296 GHz` CPU / `520 MHz` GPU); do not overclock.

## 3. R36H Hardware & Gamepad Invariants
* **Device**: R36H (`HL-R36H-V20`) / R36S — **RK3326** (Quad Cortex-A35 @ 1.3 GHz, `aarch64`), **Mali-G31 MP2** (**OpenGL ES 3.2 `v1.r13p0`**, **no Vulkan!**), **1 GB DDR3L RAM**, **`640×480`** 4:3 IPS display.
* **OS / Frontend**: `playOS` (Debian 13 Trixie `arm64`, Kernel `4.4.189`), `playfe`, ports at `/roms/ports/`.
* **SSH**: `ark@playos.local` (fallback dArkOS: `ark@svvv.local`), port `22`, pass `ark`, escalate via `sudo`. Use Python stdlib `pty` + `ssh` (`sshpass` is not installed on host PC).
* **Gamepad (`GO-Super Gamepad`, `484b:1100`)**:
  * Evdev indices: `b0`=B (South/304), `b1`=A (East/305), `b2`=X (North/307), `b3`=Y (West/308) — **never invert X/Y**.
  * SDL2 default mapping on `playOS` **omits `back:b12`, `start:b13`, `leftstick:b14`, `rightstick:b15`** — always export full `SDL_GAMECONTROLLERCONFIG`.
  * **Hardware Quirk**: Pressing **Volume Up (`Vol+`)** triggers **`b15`** (`rightstick`) on this R36H unit. Avoid binding critical gameplay actions to `rightstick` without verifying raw evdev codes.
  * **Virtual Cursor & Menu-Context Invariants**:
    * Both Left Analog and D-Pad snap must treat guest `g_mouse_x`/`g_mouse_y` as the single source of truth (re-sync whenever drift ≥ 1.5 px after `SetCursorPos`, clamp to `guest_w`/`guest_h` rather than host window size) so the cursor can always reach the right/bottom edges.
    * Context-aware gamepad switching (e.g. Right-Click vs `Escape`, D-Pad arrows vs menu snap) must check `CEscMenu +0x108 != 0` **first**, and fall back to checking active child panels (`+0x18/+0x1C/+0x20`) with **`vis == 1 && (+0xB0 & 3) == 0`** (`ConfirmQuitPanel` leaves `CEscMenu +0x108 == 0` while `CEscMenuMainPanel` stays visible at `hf=0x2c`). Never rely on child `+0x108` alone.
    * Keep player-tunable analog/snap parameters (`cursor_speed`, `cursor_deadzone`, `cursor_poll_hz`, `cursor_smoothing`, `auto_snap_menu`, `auto_snap_dialog_target`) in `ports/refrozen.cfg`, and keep shareable button/stick mappings in flat INI files under `ports/controllers/*.cfg` (referenced by `controller_profile=<file>.cfg` and editable via `ports/Refrozen_Config.sh`).
    * **Live Guest Memory Inspection on Stripped `refrozen` (`playOS`):** `gdb` cannot evaluate `recomp::g_proc->mem.base` without DWARF, and `mawk` lacks `strtonum`. Use Python to scan `/proc/$RPID/maps` for an `rw` region aligned so `cand + 0x6F000000` starts with `b"MZ"` (e.g. `0x1000000000`), then read guest addresses directly from `/proc/$RPID/mem`.

## 4. reFrozen Performance & Incremental Build Guardrails
* **Online-Ready Determinism**: Never apply `-ffast-math` to `war3_lifted` (breaks multiplayer/replay lockstep). Keep `-ffast-math` strictly on render/audio runtimes (`recomp_gfx`, `recomp_opengl`, `recomp_audio`). Gate all non-bit-exact simulation/math replacements in `src/replaced.cpp` under `REFROZEN_FAST_FP=1` (with `*_lifted(c)` fallback) and shadow-verify via `REFROZEN_VERIFY_REPLACED=1` before sign-off.
* **Pure Native Default & Opt-In Hybrid 3D Scale**: Default `ports/Refrozen.sh` / `ports/refrozen.cfg` to native `640×480` Direct-to-Backbuffer (`render_scale = 1.0`, `REFROZEN_GLES_TEX16=1`, `REFROZEN_FAST_FP=1`); `render_scale < 1.0` (e.g. `0.75`) uses Hybrid 3D-Only Scaling (scaled 3D FBO blitted to `FBO 0` + sharp native `640×480` UI/text). 2D-only loading-bar `Present()` throttling (`~8.3 Hz`, opt-out `REFROZEN_NO_LOAD_THROTTLE=1`) is presentation-only and Online-safe. Do not add UI caching, half-rate gameplay hacks, or overclocking beyond `playOS` default clocks.
* **Avoid Accidental 242-TU Rebuilds**: Never touch shared lifted headers (`x87.h`, `lifted.h`, `ctx.h`) or add target-wide `COMPILE_DEFINITIONS`/`COMPILE_OPTIONS` to `war3_lifted` unless intending a ~25-minute full rebuild. Attach `src/replaced.cpp`-only defines/includes via `set_property(SOURCE src/replaced.cpp TARGET_DIRECTORY war3_lifted ...)`. When re-lifting manifest changes, lift to a temp directory and copy only byte-different `gen_*.cpp` files into `game/generated/war3/`.
* **PGO Profile Hygiene & Weighted PGO (`3:1`) Hot Lists**: Keep captured `.profraw` / `r36h.profdata` files under git-ignored `game/pgo/` and pass them opt-in via `-DREFROZEN_PGO_PROFILE=...` so clean builds without a profile still work. Use **`3× Gameplay + 1× Loading`** Weighted PGO with Top 68 Gameplay + Top 15 Loading-only TUs in `config/r36h_hot_tus.cmake` (ThinLTO `-O3`), while keeping `config/r36h_hot_order.txt` strictly **Gameplay-only** Top 450 symbols so loading code never evicts gameplay from the 32 KB L1I cache.
* **MSVCRT / Storm String-Compare Parity**: Native replacements for `strcmp`/`_stricmp`/`_strnicmp`/`SStrCmpI` in `src/replaced.cpp` must return normalized `-1 / 0 / +1` (whereas `Storm.dll!SStrCmp` / `strncmp` return raw `int(a) - int(b)`), and locale-dependent functions must fall back to `*_lifted` when `[0x781C406C] != 0`; always confirm `0 diff` via `REFROZEN_VERIFY_REPLACED=1`.
* **PGO Pass 1/2 Parity & RK3326 Map-Load Stability**: Keep `RECOMP_FAST_FP_INLINE=ON` aligned between `build/r36h-arm64-pgo-gen` and `build/r36h-arm64`, stage Pass 1 binaries/`.profraw` under `/roms` (never `/tmp` `tmpfs` on 1 GB RAM), and keep `REFROZEN_WATCHDOG_SECS="${REFROZEN_WATCHDOG_SECS:-0}"` in `ports/Refrozen.sh` so long DotA/custom-map loads never trigger `SIGUSR2` `libgcc_s` unwind faults.
* **Headless `-loadfile` & `REFROZEN_TEST_INPUT` Hygiene**: Pass game arguments directly without `--` (`./refrozen --game "$GAME_VIEW" -loadfile '...'`; a bare `--` is forwarded to `war3.exe` and makes WC3 ignore `-loadfile`), and wrap map paths containing spaces in literal double quotes (e.g. `-loadfile '"Maps\Downloads\DotA AI ...w3x"'`). `REFROZEN_TEST_INPUT` lines use `<seconds> <action>` (e.g. `42 shot name`, `150 key Space`) with `REFROZEN_TEST_FOCUS=follow`.
* **Docker Cross-Build Mount Parity, `PKG_CONFIG_LIBDIR` & Standalone `LD_PRELOAD`**: Always bind-mount the repository at its exact host path (`-v /mnt/d/r36h/wc3/refrozen:/mnt/d/r36h/wc3/refrozen -w /mnt/d/r36h/wc3/refrozen`) and pass `-e PKG_CONFIG_LIBDIR=/opt/r36h-sdl3/lib/pkgconfig:/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig` when running `cmake`/`ninja` inside `refrozen-r36h-cross:latest` (mounting as `:/src` breaks cached absolute paths in `build/r36h-arm64*`, and omitting `PKG_CONFIG_LIBDIR` breaks `pkg_check_modules` for `libavformat`/`libavcodec`). When invoking `./refrozen` directly over SSH without `ports/Refrozen.sh`, always export `LD_PRELOAD="$PORT_DIR/libmali_gbm_shim.so"` (otherwise `libSDL3.so.0` fails with `undefined symbol: gbm_bo_get_offset`) and populate `$GAME_VIEW` symlinks.
* **RoC/TFT Launcher Wrapper & Native Cinematic Invariants**: Keep `ports/Refrozen_RoC.sh` as a minimal wrapper (`exec /roms/ports/Refrozen.sh -classic "$@"`) so governor/audio/SDL logic stays single-sourced in `ports/Refrozen.sh` (`exec` to the parent launcher is safe because `Refrozen.sh` owns the governor `trap`). Keep TFT (`seenintromovie_tft`, `IntroX.mpq`) and RoC (`seenintromovie_roc`, `TutorialIn.mpq`) intro flags independent, keep Win32 `"BlockingWindow"` headless on KMSDRM (skip `SDL_CreateWindow`, no-op `GdiFillWindow`), and restrict gamepad cinematic skip strictly to standalone **`Start` release** (preventing accidental skips from `A`/`B`/`Vol+`(`R3`)).
