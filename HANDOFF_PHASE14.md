# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ Phase 14 (Core 0 Final Push toward GPU Core 1 Ceiling)

อัปเดตล่าสุด: 2026-12-26 (จบ Phase 13 ครบถ้วน และยืนยันผลบน R36H จริงแล้ว — หยุดและปิดเครื่อง R36H + PC ตามคำสั่งผู้ใช้)

---

## 1. สถานะปัจจุบัน (VERIFIED — จบ Phase 13)

- **Git State:**
  - Root repo (`/mnt/d/r36h/wc3/refrozen`): branch **`r36h`**, commit ล่าสุดของ Phase 13 คือ **`2806a74`** (ยังไม่ได้ push ขึ้น `origin/r36h`)
  - `tools/x86recomp`: branch **`refrozen`**, HEAD **`bc6edbb`** (clean working tree)
  - Patches ที่ export แล้วใน Phase 13:
    - `patches/x86recomp/0049-lifter-r36h-dead-flag-elim-fast-parity.patch` (Whole-Function 6-bit EFLAGS Dead-Flag Elimination + nibble-LUT parity + pre-masked `Flags::misc`)
    - `patches/x86recomp/0050-runtime-r36h-gl-fast-path-lean-callthunk.patch` (`gl::Context::ToArgb` NEON, `DrawElements` dense-range NEON fast path, `GlesDevice::DrawImpl` 3D lit offload, lean `hle::CallThunk`)
- **ผลวัดจริงบน R36H (`640×480` native, `performance` governor, Pure Optimization, Online-Ready 100%, `err=0x0`, `VmSwap=0`, screenshots verified):**
  - **`(4)LostTemple.w3x` Gameplay:** **`29.0 ms` med (`34.5 FPS`, peak `40.7 FPS` @ `24.6 ms`!)** (`-4.0 ms` / `+13.8%` FPS vs Phase 12C), `st = 1.6 ms` (`-63%`), Core 1 `rt = 19.2–19.8 ms`, Load `52s`, `VmRSS = 530.5 MB`
  - **`DotA AI v6.90G` Gameplay:** **`40.5–41.0 ms` med (`24.4–24.7 FPS`, peak `26.5 FPS` @ `37.8 ms`!)** (`-2.5 ms` / `+6.2%` FPS vs Phase 12C), `st = 2.6 ms` (`-58%`), Core 1 `rt = 30.2–32.2 ms`, Load **`99s`** (ต่ำกว่า 100 วิแล้ว!), `VmRSS = 580.7 MB`
  - **Steady Main Menu:** **`20.3–21.7 ms` (`46.1–49.3 FPS`)**, `st = 1.2–1.3 ms`, `VmRSS = 302.9 MB`
  - **Intro 3D Icecrown:** **`16.7–17.4 ms` (`57.5–59.9 FPS`)**, `st = 0.6 ms` (~60 FPS lock)
  - **Binary `.text` Size:** **`111.54 MB → 107.56 MB` (`-4.18 MB` / `-3.57%`)**; Total gameplay block count **`2.61B → 2.11B` (`-19.1%`)**
- **R36H State:** deploy Phase 13 Pass 2 ล่าสุดครบใน `/roms/ports/refrozen/`, คืน `playfe.service` + governors, ลบ `/roms/ports/refrozen_pgo_*` และปิดเครื่อง R36H อย่างปลอดภัยแล้ว

---

## 2. แผนงาน Phase 14 — Core 0 Final Push toward GPU Core 1 Ceiling

- **Headroom ที่เหลือ (Core 0 vs Core 1 `rt`):**
  - **`(4)LostTemple.w3x`**: Core 0 `29.0 ms` vs Core 1 `rt = 19.5 ms` → เหลือ **`~9.5 ms`** (เพดาน GPU `~51 FPS`)
  - **`DotA AI v6.90G`**: Core 0 `40.5–41.0 ms` vs Core 1 `rt = 30.7 ms` → เหลือ **`~10.0 ms`** (เพดาน GPU `~32 FPS`)
- **แทร็ก ROI สูงสุดจาก `game/pgo/p13_all_funcs.txt`:**
  1. **Remaining `game.dll` Gameplay Hotspots (`~10–12%` weight, est. `-2.5 to -4.0 ms`):**
     - `f_6F512D40` (`1.85%`), `f_6F356240` (`1.67%`), `f_6F7B5F20_lifted` cache-miss path (`1.30%`), `f_6F00C910` (`1.03%`), `f_6F4D4100` (`1.00%`), `f_6F47DB20` (`0.95%`), `f_6F5083C0` (`0.82%`), `f_6F719ED0` (`0.78%`), `f_6F4B5050` (`0.78%`).
  2. **`GlesDevice::DrawImpl` (`8.25%`) + `gl::Context::DrawVertices` (`2.08%`) + `ToArgb` (`3.62%`) Pass 2 (est. `-1.0 to -2.0 ms`):**
     - ตรวจ call-site ที่เหลือของ `ToArgb` (quantized/non-NEON), ทำ NEON 36-byte lit vertex gather ใน `DrawVertices`, และลด UBO/state overhead ใน `DrawImpl` สำหรับ 3D lit draws.
  3. **`Mss32.dll` (`f_21120FC0` `1.21%` + `f_2113A432` `1.21%`) + `Mp3dec` (`f_26F01DD0` `1.40%`) + `DispatchSlow`/`DispatchFallback` (`2.03%`) (est. `-1.0 to -1.5 ms`):**
     - Secondary-module (`Storm.dll`/`Mss32.dll`) fast dispatch table ใน `DispatchSlow` (ลดการวน `g_dlls` บน `7.17M` calls) + เร่ง audio mixer/resampler ด้วย NEON.
  4. **Weighted PGO (`10× Gameplay + 1× Loading`) รอบใหม่** โดยคง `config/r36h_hot_tus.cmake` และ `config/r36h_hot_order.txt` จาก **`gameplay.profdata` ล้วน** เสมอ.

---

## 3. Starter Prompt สำหรับเปิด Session ใหม่ (Copy-Paste ได้ทันที)

```text
/goal ใช้ skill phased-subagent-goal ร่วมกับ r36h-gles-perf และอ่าน AGENTS_R36H.md, R36H_KNOWLEDGE.md (ช่วง Phase 12–13), HANDOFF_PHASE14.md แล้วลุยยาวอัตโนมัติบน R36H (640x480 native, Pure Optimization, Online-Ready 100%) แบบ 1 sequential self subagent ต่อ 1 Phase เริ่มจาก Phase 14 ตาม HANDOFF_PHASE14.md (Remaining game.dll hotspots + GlesDevice::DrawImpl/DrawVertices/ToArgb Pass 2 + Mss32/DispatchSlow fast table + Weighted PGO 10x/1x) แล้วต่อ Phase 15+ อัตโนมัติจนกว่าจะเข้า Stop Condition (Core 0 gap <= Core 1 rt + 3 ms หรือ Diminishing Returns < 3% / < 1.0 ms)
```
