// Game functions reFrozen replaces (config/game.manifest, "replace"). The lifter keeps
// each one's translated body as f_<address>_lifted; the replacement runs it except
// where noted.
#include "runtime/lifted.h"
#include "runtime/log.h"

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <vector>

namespace recomp::gen {
using namespace ::recomp::lift;

void f_6F40B6C0_lifted(::recomp::Ctx& c);
void f_6F26FC10_lifted(::recomp::Ctx& c);
void f_6F533A50_lifted(::recomp::Ctx& c);
void f_6F533BB0_lifted(::recomp::Ctx& c);

namespace {

bool FastHotspotsEnabled() {
  static const bool enabled = []() {
    const char* v = std::getenv("REFROZEN_FAST_FP");
    return v && v[0] == '1';
  }();
  return enabled;
}

bool VerifyReplacedEnabled() {
  static const bool enabled = []() {
    const char* v = std::getenv("REFROZEN_VERIFY_REPLACED");
    return v && v[0] == '1';
  }();
  return enabled;
}

// Event response helpers (attack and damage events). A trigger that reads one after a
// wait can find the event's data gone (ecx 0). Instead of a fault, the helper takes its
// own path for a unit that has left the game, so the response is "no unit".
void NoUnit(::recomp::Ctx& c, uint32_t link) {
  LIFT_ENTER
  (void)B;
  eax = Logic<4>(F, 0xFFFFFFFFu & 0xFFFFFFFFu);
  ecx = Add<4>(F, ecx, link);
  (void)Sub<4>(F, eax, 0xFFFFFFFFu);
  eax = Logic<4>(F, eax ^ eax);
  esp += 4u;
  LIFT_SPILL
}

}  // namespace

void f_6F40B6C0(::recomp::Ctx& c) {
  if (c.ecx == 0) return NoUnit(c, 0x38u);
  LIFT_MUSTTAIL return f_6F40B6C0_lifted(c);
}

void f_6F26FC10(::recomp::Ctx& c) {
  if (c.ecx == 0) return NoUnit(c, 0x2Cu);
  LIFT_MUSTTAIL return f_6F26FC10_lifted(c);
}

// Vec3 * Mat3x4 affine transform (__fastcall: ecx=in_vec3, edx=mat3x4, [esp+4]=out_vec3, ret 4).
void f_6F533A50(::recomp::Ctx& c) {
  if (!FastHotspotsEnabled()) {
    LIFT_MUSTTAIL return f_6F533A50_lifted(c);
  }
  uint8_t* const B = ::recomp::g_guest_base;
  const uint32_t out_va = Rd<uint32_t>(B, c.esp + 4u);
  float m[12], v[3];
  std::memcpy(m, B + c.edx, sizeof(m));
  std::memcpy(v, B + c.ecx, sizeof(v));
  const float ox = m[0] * v[0] + m[3] * v[1] + m[6] * v[2] + m[9];
  const float oy = m[1] * v[0] + m[4] * v[1] + m[7] * v[2] + m[10];
  const float oz = m[2] * v[0] + m[5] * v[1] + m[8] * v[2] + m[11];

  if (VerifyReplacedEnabled()) {
    static int checks = 0;
    if (checks < 20) {
      ++checks;
      ::recomp::Ctx ref = c;
      f_6F533A50_lifted(ref);
      float ro[3];
      std::memcpy(ro, B + out_va, sizeof(ro));
      const float err = std::fmax(std::fabs(ox - ro[0]),
                                  std::fmax(std::fabs(oy - ro[1]), std::fabs(oz - ro[2])));
      if (err > 1e-4f || ref.eax != out_va || ref.esp != c.esp + 8u) {
        ::recomp::WarnF("verify f_6F533A50 MISMATCH #%d: err=%g eax=%08X/%08X esp=%08X/%08X\n",
                        checks, err, out_va, ref.eax, c.esp + 8u, ref.esp);
      } else if (checks == 20) {
        ::recomp::WarnF("verify f_6F533A50: 20/20 PASS (max_err=%g)\n", err);
      }
      c = ref;
      return;
    }
  }

  float out[3] = {ox, oy, oz};
  std::memcpy(B + out_va, out, sizeof(out));
  c.eax = out_va;
  c.esp += 8u;
}

// CPU skeletal skinning loop + OpenGL vertex/normal/texcoord array setup (__thiscall: ecx=this).
void f_6F533BB0(::recomp::Ctx& c) {
  if (!FastHotspotsEnabled()) {
    LIFT_MUSTTAIL return f_6F533BB0_lifted(c);
  }
  uint8_t* const B = ::recomp::g_guest_base;
  const uint32_t self = c.ecx;
  const uint32_t mode = Rd<uint32_t>(B, self + 0x224u);
  const uint32_t count = Rd<uint32_t>(B, 0x6FACC8B0u);
  if (mode != 1u || count == 0u) {
    LIFT_MUSTTAIL return f_6F533BB0_lifted(c);
  }

  const uint32_t out_pos_base = Rd<uint32_t>(B, self + 0xB8Cu);
  const uint32_t out_nrm_base = Rd<uint32_t>(B, self + 0xB98u);
  const uint32_t mat_base = Rd<uint32_t>(B, self + 0x19Cu);
  uint32_t idx_ptr = Rd<uint32_t>(B, 0x6FACC894u);
  const uint32_t idx_stride = Rd<uint32_t>(B, 0x6FACC890u);
  uint32_t pos_ptr = Rd<uint32_t>(B, 0x6FACC8ACu);
  const uint32_t pos_stride = Rd<uint32_t>(B, 0x6FACC8A8u);
  uint32_t nrm_ptr = Rd<uint32_t>(B, 0x6FACC8A4u);
  const uint32_t nrm_stride = Rd<uint32_t>(B, 0x6FACC8A0u);

  if (VerifyReplacedEnabled()) {
    static int checks = 0;
    if (checks < 10) {
      ++checks;
      // Save initial global pointers and run lifted version first as reference.
      const uint32_t orig_idx = idx_ptr, orig_pos = pos_ptr, orig_nrm = nrm_ptr;
      ::recomp::Ctx ref = c;
      f_6F533BB0_lifted(ref);
      const uint32_t ref_idx = Rd<uint32_t>(B, 0x6FACC894u);
      const uint32_t ref_pos = Rd<uint32_t>(B, 0x6FACC8ACu);
      const uint32_t ref_nrm = Rd<uint32_t>(B, 0x6FACC8A4u);
      std::vector<float> ref_p(count * 3), ref_n(count * 3);
      std::memcpy(ref_p.data(), B + out_pos_base, count * 12u);
      std::memcpy(ref_n.data(), B + out_nrm_base, count * 12u);

      // Run native skinning on the same inputs and compare.
      uint32_t ti = orig_idx, tp = orig_pos, tn = orig_nrm;
      float max_err = 0.0f;
      for (uint32_t i = 0; i < count; ++i) {
        const uint32_t bone = Rd<uint8_t>(B, ti);
        ti += idx_stride;
        float m[12], ip[3], in[3];
        std::memcpy(m, B + mat_base + bone * 48u, sizeof(m));
        std::memcpy(ip, B + tp, sizeof(ip));
        tp += pos_stride;
        std::memcpy(in, B + tn, sizeof(in));
        tn += nrm_stride;
        const float op[3] = {
            m[0] * ip[0] + m[3] * ip[1] + m[6] * ip[2] + m[9],
            m[1] * ip[0] + m[4] * ip[1] + m[7] * ip[2] + m[10],
            m[2] * ip[0] + m[5] * ip[1] + m[8] * ip[2] + m[11],
        };
        const float on[3] = {
            m[0] * in[0] + m[3] * in[1] + m[6] * in[2],
            m[1] * in[0] + m[4] * in[1] + m[7] * in[2],
            m[2] * in[0] + m[5] * in[1] + m[8] * in[2],
        };
        for (int k = 0; k < 3; ++k) {
          max_err = std::fmax(max_err, std::fabs(op[k] - ref_p[i * 3 + k]));
          max_err = std::fmax(max_err, std::fabs(on[k] - ref_n[i * 3 + k]));
        }
      }
      if (max_err > 1e-4f || ti != ref_idx || tp != ref_pos || tn != ref_nrm) {
        ::recomp::WarnF("verify f_6F533BB0 MISMATCH #%d (count=%u): err=%g ptrs=(%08X/%08X %08X/%08X %08X/%08X)\n",
                        checks, count, max_err, ti, ref_idx, tp, ref_pos, tn, ref_nrm);
      } else if (checks == 10) {
        ::recomp::WarnF("verify f_6F533BB0: 10/10 PASS (count=%u max_err=%g)\n", count, max_err);
      }
      c = ref;
      return;
    }
  }

  float* __restrict out_pos = reinterpret_cast<float*>(B + out_pos_base);
  float* __restrict out_nrm = reinterpret_cast<float*>(B + out_nrm_base);
  const uint8_t* __restrict mats = B + mat_base;
  for (uint32_t i = 0; i < count; ++i) {
    const uint32_t bone = B[idx_ptr];
    idx_ptr += idx_stride;
    const float* __restrict m = reinterpret_cast<const float*>(mats + bone * 48u);
    const float* __restrict ip = reinterpret_cast<const float*>(B + pos_ptr);
    pos_ptr += pos_stride;
    const float px = ip[0], py = ip[1], pz = ip[2];
    out_pos[0] = m[0] * px + m[3] * py + m[6] * pz + m[9];
    out_pos[1] = m[1] * px + m[4] * py + m[7] * pz + m[10];
    out_pos[2] = m[2] * px + m[5] * py + m[8] * pz + m[11];
    out_pos += 3;

    const float* __restrict in = reinterpret_cast<const float*>(B + nrm_ptr);
    nrm_ptr += nrm_stride;
    const float nx = in[0], ny = in[1], nz = in[2];
    out_nrm[0] = m[0] * nx + m[3] * ny + m[6] * nz;
    out_nrm[1] = m[1] * nx + m[4] * ny + m[7] * nz;
    out_nrm[2] = m[2] * nx + m[5] * ny + m[8] * nz;
    out_nrm += 3;
  }

  Wr<uint32_t>(B, 0x6FACC894u, idx_ptr);
  Wr<uint32_t>(B, 0x6FACC8ACu, pos_ptr);
  Wr<uint32_t>(B, 0x6FACC8A4u, nrm_ptr);
  // Let lifted body set GL pointers and run L_6F533D4B texcoord switch while skipping the loop.
  Wr<uint32_t>(B, 0x6FACC8B0u, 0u);
  f_6F533BB0_lifted(c);
  Wr<uint32_t>(B, 0x6FACC8B0u, count);
}

}  // namespace recomp::gen
