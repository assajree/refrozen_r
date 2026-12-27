# Handoff: reFrozen → R36H (`playOS` ARM64) — เข้าสู่ Phase 19 (Loading `< 60s` + Gameplay ชนเพดาน Mali-G31 + Max Settings A/B)

อัปเดตล่าสุด: 2026-12-27 (จบ Phase 18 ครบถ้วน และอัปเดต `/learn` + `my-skill` แล้ว)

---

## 1. สถานะปัจจุบัน (VERIFIED — จบ Phase 18)

- **Git State:**
  - Root repo (`/mnt/d/r36h/wc3/refrozen`): branch **`r36h`**, commit ล่าสุด `8e606c7` (`perf(r36h): Phase 18 map-loading hotspots, RK3326 ARMv8 sha1/crc32, NEON scan, and 3:1 PGO`, ยังไม่ได้ `git push`)
  - ไฟล์ที่แก้ไขค้างไว้ก่อนหน้า (controller/config ของผู้ใช้อีกงาน — **ห้ามแตะ/revert**): `AGENTS_R36H.md`, `ports/Refrozen.sh`, `ports/refrozen.cfg`, `ports/Refrozen_Config.sh`, `ports/controllers/`, `patches/x86recomp/0053-runtime-r36h-cursor-controller-autosnap.patch`
- **ผลวัดจริงล่าสุดบน R36H (`render_scale = 1.0` Native `640×480`, `performance` governor, Online-Ready 100%, `err=0x0`, `VmSwap=0`, screenshots verified):**
  - **`DotA AI v6.90G`:** Load **`68.94s`** *(ลด `-7.06s` ใน Phase 18; ลดรวม `-95.1s` / `-58.0%` จาก `164s`)* | Gameplay **`27.4 FPS` (`36.55 ms` med, peak `30.5 FPS` @ `32.80 ms`)**, Core 1 GPU ceiling `~32.4 ms` (`~31 FPS`), `VmRSS = 591.6 MB`
  - **`(4)LostTemple.w3x`:** Load **`40.17s`** *(ลด `-2.18s` ใน Phase 18)* | Gameplay **`41.7 FPS` (`24.00 ms` med, peak `48.5 FPS` @ `20.60 ms`)**, Core 1 GPU ceiling `~19.8 ms` (`~50 FPS`), `VmRSS = 536.2 MB`
  - **Intro 3D Icecrown:** **`57.5 FPS` (`17.40 ms` med, peak `59.2 FPS`)**
- **โครงสร้าง Binary & PGO ปัจจุบัน:**
  - Single static `refrozen` binary (`123 MB`, `0` hash mismatch ในทุก lifted TU / `src/replaced.cpp` / hot runtime; RK3326 ARMv8 HW `sha1` + `crc32` active ผ่าน `AT_HWCAP`)
  - Weighted PGO **`3:1`** (`game/pgo/r36h_weighted_p18.profdata`) + `config/r36h_hot_tus.cmake` (Top 68 Gameplay `96.64%` gp + Top 15 Loading-only `82.02% → 98.19%` ld) + `config/r36h_hot_order.txt` (Gameplay-only Top 450 symbols)
  - ไฟล์ profile อ้างอิงพร้อมใช้: `game/pgo/p18_loading_funcs.txt`, `game/pgo/p18_all_funcs.txt`, `game/pgo/p18_loading.profdata`, `game/pgo/p18_gameplay.profdata`
- **สถานะเครื่อง R36H (`PLAYOS.local` / `192.168.0.102`, user `ark`, pass `ark`):** deploy Phase 18 ล่าสุดครบใน `/roms/ports/refrozen/`, `playfe.service = active`, governors คืนค่า `conservative dmc_ondemand simple_ondemand`, ไม่มี `/roms/ports/refrozen_pgo_*`

---

## 2. แผนงาน Phase 19 — Loading `< 60s` + Gameplay ชนเพดาน Mali-G31 + Max Settings A/B

> **ขอบเขตที่ตกลงไว้กับผู้ใช้:**
> - **โฟกัสเฉพาะ Loading และ Gameplay** (ไม่ต้องสนใจ Main Menu)
> - **`DotA AI v6.90G` Load Time:** ลดจาก **`68.94s` → `< 60s`**
> - **`(4)LostTemple.w3x` Load Time:** ลดจาก **`40.17s` → `~36–38s`**
> - **Gameplay FPS (`1.0` Native):** เก็บ `~3–4 ms` สุดท้ายของ Core 0 ให้เข้าใกล้เพดาน Mali-G31 (`LostTemple >= 43–45 FPS`, `DotA AI >= 28.5–30 FPS`)
> - **Track 19D (Max Settings A/B):** ทำหลังจบ Phase 19 เฉพาะ **`render_scale = 1.0` Native** บนทั้ง `(4)LostTemple.w3x` และ `DotA AI v6.90G` เทียบ Default vs Max Settings (backup/restore registry เดิมอัตโนมัติใน `trap` เสมอ แค่รายงานผล + screenshots)
> - **กฎเหล็ก:** Online-Ready 100% bit-exact (ห้าม `-ffast-math` ใน `war3_lifted`), Shadow-Verify **`0 MISMATCH`** ทุกตัว, Selective re-lift (ไม่แตะ `lifted.h`/`x87.h`/`ctx.h`), ตรวจ screenshots (`lt/dota.bmp` + `lt_max/dota_max.bmp`), `err=0x0`, `VmSwap=0`, คืน `playfe.service` + governors, ลบ `/roms/ports/refrozen_pgo_*`, commit locally บน `r36h` อย่างเดียว (ไม่ต้อง `git push` และไม่ต้องปิดเครื่อง)

### แทร็กงานหลัก

1. **Track 19A — Wall-Clock Audit + Top Remaining Loading Hotspots (`p18_loading_funcs.txt`):**
   - เก็บ live `gdb` wall-clock sampling (`~120` samples, single-session `attach/detach` + `</dev/null`) ระหว่างโหลด `DotA AI` บน R36H เพื่อดูว่าเวลาที่เหลือ `~69s` อยู่ที่ไหนจริง (lifted/replaced vs kernel/mmap/libjpeg/I/O)
   - แทนที่ Top Unreplaced Loading Hotspots ที่มี ROI สูงใน `src/replaced.cpp` + manifests (selective re-lift ลง `/tmp/p19_lift`):
     - `#8 f_6F74CC90` (`2.25%`, terrain local-extrema scan, `REFROZEN_FAST_FP=1`)
     - `#17 Storm f_1503EEB0` (`0.89%`, zlib `huft_build`, pure-integer bit-exact)
     - `#18 f_6F4D23E0` (`0.77%`), `#20 msvcr80 f_78144ED0` (`0.69%`), `#21 f_6F6D98E0` (`0.62%`), `#22 Storm f_1500D240` (`0.62%`), `#24 f_6F7523C0` (`0.61%`)
   - เร่ง inner loop ของฟังก์ชันที่ติด Top 5 ทั้ง Loading + Gameplay:
     - `f_1503F630` (`inflate_fast`, `4.51%` ld + `0.64%` gp — ใช้ 64-bit bit-buffer refill แทน byte-by-byte)
     - `FastSStrHash` / `f_150348A0` / `f_6F706B40` (รวม `14.0%` ld + `1.84%` gp)
2. **Track 19B — Gameplay FPS Push (`p18_all_funcs.txt`):**
   - แทนที่ Top Unreplaced Gameplay Hotspots: `#5 f_6F7B5F20_lifted` (`1.69%` — ทำ miss path ให้ native 100%), `#8 Mss32 f_21120FC0` (`1.32%`), `#10 f_6F4D4100` (`1.30%`), `#11 f_6F47DB20` (`1.24%`), `#16 f_6F7B6DC0` (`0.88%`)
   - Shadow-Verify 100% บน R36H (`REFROZEN_VERIFY_REPLACED=1` ต้อง **`0 MISMATCH`** ทุกฟังก์ชันใหม่/ที่ปรับ)
3. **Track 19C — Fresh `3:1` Weighted PGO + Pass 2 + Atomic Deploy + R36H A/B (Default Settings):**
   - เก็บ PGO บน `/roms/ports/refrozen_pgo_gen/` (`load_lt`, `gp_lt`, `load_dota`, `gp_dota`), merge `3:1` → `game/pgo/r36h_weighted_p19.profdata`, อัปเดต `config/r36h_hot_tus.cmake` (Top 68 GP + Top 15 Loading-only) และ `config/r36h_hot_order.txt` (Gameplay-only Top 450 ล้วน)
   - Rebuild Pass 2 (`0` hash mismatch ใน lifted/replaced/hot runtime), deploy atomic ด้วย `zstd -9 -T0` + `scp -q`, วัด A/B จริงเฉพาะ `(4)LostTemple.w3x` และ `DotA AI v6.90G` (เวลาโหลด + Gameplay FPS + screenshots `lt.bmp`/`dota.bmp` + `err=0x0` + `VmSwap=0`)
4. **Track 19D — Default vs Max Settings A/B Benchmark (`render_scale = 1.0` Native เท่านั้น):**
   - Backup registry file ของ `reFrozen` บน R36H ไว้ก่อน (คืนค่าเดิมอัตโนมัติใน `trap` เสมอหลังวัดเสร็จ!)
   - ตั้งค่า Warcraft III Video Options (`HKCU\Software\Blizzard Entertainment\Warcraft III\Video`) เป็น **Max Settings** (High Model/Anim/Texture/Particles/Lights/Spells + Unit Shadows On + Occlusion On)
   - วัด A/B บน `(4)LostTemple.w3x` และ `DotA AI v6.90G` ที่ `render_scale = 1.0` Native: บันทึก Load Time, Gameplay FPS (med/peak), GPU `rt`, `VmRSS`, `VmSwap`, `err=0x0` และตรวจ screenshots (`lt_max.bmp`, `dota_max.bmp`) เปรียบเทียบกับ Default
   - คืน registry เดิม, คืน `playfe.service` + governors, ลบ `/roms/ports/refrozen_pgo_*`, อัปเดต `R36H_KNOWLEDGE.md` + `CHANGELOG.md`, Auto-Learn (ถ้ามี gotcha ใหม่ sync เข้า `/mnt/d/Project/my-skill`), และ commit locally บน `r36h` อย่างเดียว (ไม่ต้อง `git push` และไม่ต้องปิดเครื่อง) แล้วหยุดสรุปผล

---

## 3. Starter Prompt สำหรับเปิด Session ใหม่ (Copy-Paste ได้ทันที)

```text
ใช้ skill r36h-gles-perf และอ่าน AGENTS_R36H.md, R36H_KNOWLEDGE.md (ช่วง Phase 17–18), HANDOFF_PHASE19.md, Top 35 ของ game/pgo/p18_loading_funcs.txt และ Top 25 ของ game/pgo/p18_all_funcs.txt แล้วลุยทำ Phase 19 (Loading < 60s + Gameplay ชนเพดาน Mali-G31 + Max Settings A/B) รอบเดียวจบครบทุกขั้นตอนบน R36H (render_scale=1.0 Native 640x480, Online-Ready 100% bit-exact, โฟกัสเฉพาะ Loading กับ Gameplay ไม่ต้องสนใจ Main Menu):

1) Track 19A (Wall-Clock Audit + Loading Hotspots):
   - เก็บ live gdb wall-clock sampling (~120 samples, single-session attach/detach + </dev/null) ระหว่างโหลด DotA AI บน R36H เพื่อดูว่าเวลาที่เหลือ ~69s อยู่ที่ไหนจริง
   - แทนที่ Top Unreplaced Loading Hotspots ที่มี ROI สูงใน src/replaced.cpp + manifests (selective re-lift ลง /tmp/p19_lift คัดลอกเฉพาะ gen_*.cpp ที่เปลี่ยน, ห้ามแตะ lifted.h/x87.h/ctx.h) โดยเฉพาะ #8 f_6F74CC90 (2.25%), #17 Storm f_1503EEB0 (0.89% huft_build), #18 f_6F4D23E0 (0.77%), #20 msvcr80 f_78144ED0 (0.69%), #21 f_6F6D98E0 (0.62%), #22 Storm f_1500D240 (0.62%), #24 f_6F7523C0 (0.61%)
   - เร่ง inner loop ของฟังก์ชันที่ติด Top 5 ทั้ง Loading + Gameplay: f_1503F630 (inflate_fast 4.51% ld + 0.64% gp — 64-bit bit-buffer refill) และ FastSStrHash / f_150348A0 / f_6F706B40 (รวม 14.0% ld + 1.84% gp)

2) Track 19B (Gameplay FPS Push จาก p18_all_funcs.txt):
   - แทนที่ Top Unreplaced Gameplay Hotspots: #5 f_6F7B5F20_lifted (1.69% — ทำ miss path ให้ native 100%), #8 Mss32 f_21120FC0 (1.32%), #10 f_6F4D4100 (1.30%), #11 f_6F47DB20 (1.24%), #16 f_6F7B6DC0 (0.88%)
   - Shadow-Verify 100% บน R36H (REFROZEN_VERIFY_REPLACED=1 ต้อง 0 MISMATCH ทุกฟังก์ชันใหม่/ที่ปรับ)

3) Track 19C (3:1 Weighted PGO + Pass 2 + A/B Default Settings):
   - เก็บ PGO ใหม่บน /roms/ports/refrozen_pgo_gen/ (load_lt, gp_lt, load_dota, gp_dota), merge 3:1 -> game/pgo/r36h_weighted_p19.profdata, อัปเดต config/r36h_hot_tus.cmake (Top 68 GP + Top 15 Loading-only) และ config/r36h_hot_order.txt (Gameplay-only Top 450 ล้วน)
   - Rebuild Pass 2 (0 hash mismatch ใน lifted/replaced/hot runtime), deploy atomic ด้วย zstd -9 -T0 + scp -q, วัด A/B จริงบน R36H เฉพาะ (4)LostTemple.w3x และ DotA AI v6.90G (เวลาโหลด + Gameplay FPS + screenshots lt.bmp/dota.bmp + err=0x0 + VmSwap=0)

4) Track 19D (Default vs Max Settings A/B เฉพาะ render_scale=1.0 Native):
   - Backup registry file บน R36H ไว้ก่อนและคืนค่าเดิมอัตโนมัติใน trap เสมอหลังวัดเสร็จ
   - ปรับ WC3 Video Options เป็น Max Settings (High Model/Anim/Texture/Particles/Lights/Spells + Unit Shadows On + Occlusion On) แล้ววัดเทียบ Load Time, Gameplay FPS (med/peak), GPU rt, VmRSS, VmSwap, err=0x0 และตรวจ screenshots (lt_max.bmp, dota_max.bmp) บนทั้ง LostTemple และ DotA AI ที่ render_scale=1.0

เป้าหมาย: ดัน DotA AI Load Time จาก 68.94s ลงต่ำกว่า 60s, LostTemple เหลือ ~36–38s, ดัน Gameplay FPS ชนเพดาน Mali-G31 (LostTemple >= 43–45 FPS, DotA AI >= 28.5–30 FPS), และได้ผลเปรียบเทียบ Default vs Max Settings พร้อมภาพครบ จากนั้นคืน registry เดิม + playfe.service + governors, ลบ /roms/ports/refrozen_pgo_*, อัปเดต R36H_KNOWLEDGE.md + CHANGELOG.md, Auto-Learn (ถ้ามี gotcha ใหม่ sync เข้า /mnt/d/Project/my-skill), และ commit locally บน branch r36h อย่างเดียว (ไม่ต้อง git push และไม่ต้องปิดเครื่อง) แล้วหยุดสรุปผลครับ
```
