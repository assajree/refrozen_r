# reFrozen for R36H / R36S (`playOS` ARM64)

Native ARM64 port of **reFrozen** (*Warcraft III: The Frozen Throne* 1.26a static recompilation) targeting the **R36H / R36S** handheld console (RK3326 Cortex-A35, Mali-G31 MP2 OpenGL ES 3.2, `640×480` KMSDRM).

> **Note:** This repository contains no game data, assets, or binaries. Provide your own legally obtained *Warcraft III* 1.26a installation. See [README.md](README.md) for upstream project details.

---

## Default RTS Key Mapping (`rts.cfg`)

![reFrozen R36H Default RTS Key Mapping](docs/images/r36h-rts-keymap.png)

### Why It's Easy to Remember

The default RTS profile ([`ports/controllers/rts.cfg`](ports/controllers/rts.cfg)) is designed around the physical layout of the *Warcraft III* bottom HUD so you can build muscle memory in seconds:

1. **`L1 +` = Left side of the HUD (Inventory 2×3)**
   - **D-Pad** controls the **left column** (`↑` Top, `←`/`→` Middle, `↓` Bottom).
   - **Face buttons** control the **right column** (`X` Top, `Y`/`A` Middle, `B` Bottom).
2. **`R1 +` = Right side of the HUD (Command Card 4×3)**
   - **Row 3 (bottom skills 1–4)** needs **no modifier** — tap **D-Pad** directly (`←`, `↑`, `↓`, `→`).
   - Hold **`R1`** to access **Row 1** and **Row 2** of the Command Card.
3. **Face = Row 1 (frequent) &nbsp;/&nbsp; D-Pad = Row 2 (sparse)**
   - **Row 1** holds the most frequently used orders and build/train slots, so it is mapped to the **Face buttons**.
   - **Row 2** is used less often and is mostly populated on the left/right edges (e.g., *Patrol* and *Hero Skills*), so it sits on the **D-Pad**.
4. **`YX + BA` Pair Order**
   - Across all 4-slot rows, Face buttons are grouped into two intuitive pairs — **`Y, X`** (Left, Top) followed by **`B, A`** (Bottom, Right) — mirroring the exact **`←, ↑, ↓, →`** flow of the D-Pad.

---

### Base Controls & System Chords

| Input | Action | Notes |
| :--- | :--- | :--- |
| **Left Stick** | Virtual Cursor | Smooth analog cursor (menus & gameplay) |
| **Right Stick** | Camera Pan | 8-way map scroll |
| **D-Pad** | Row 3 Skills (`cmd:0,2`..`3,2`) | `←` Skill 1, `↑` Skill 2, `↓` Skill 3, `→` Skill 4 (double-tap = Self-Cast) |
| **B / A** | Left Click / Right Click | Follows OS `swap_ab` (`auto`); in menus Back = `Escape` |
| **X / Y** | Attack-Move (`A`) / Stop (`S`) | Direct combat orders |
| **L1 / R1** | Modifier Layers / Target Cycle | Hold for Inventory / Command Card; tap in Target Mode to cycle Auto-Aim target |
| **L2** | Select Hero (`F1`) | Double-tap to center camera on Hero |
| **R2** | Select All Visible Units | Box-selects all controllable units on screen |
| **L3** | Center Cursor | Snaps cursor to playfield center (`50% X, 40% Y`) |
| **R3** | Hold Base Key Map Overlay | Instant hold-to-show Base Map diagram; release to hide |
| **Start** | Pause Menu (`F10`) | Skips in-game cinematics when letterbox is active |
| **Select + Start** | Exit Game | Clean shutdown |
| **Select + L3** | Switch Controller Profile | Live-switches between `rts.cfg` and `moba.cfg` |
| **Select + R1** | Cycle FPS Cap | `15 → 20 → 30 → 60 → Unlimited` (session-only) |
| **Select + R3** | Toggle FPS OSD | Top-left FPS / batch counter (session-only) |

---

## Customizing Controls

- Launch **`Refrozen_Config.sh`** from the Ports menu on your R36H / R36S to edit bindings, switch between **RTS** (`rts.cfg`) and **MOBA** (`moba.cfg`) profiles, toggle **Smart Auto-Aim**, configure **FPS Cap**, or reset to defaults.
- Hold **`Select`**, **`L1`**, or **`R1`** in-game (default `300 ms`) to view that modifier layer's live R36H diagram, or hold **`R3`** to view the **Base Map** instantly.
