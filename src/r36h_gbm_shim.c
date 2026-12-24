// Single-plane GBM shim for libmali-bifrost-g31-rxp0-gbm.so (R36H playOS).
// Provides the 5 GBM multi-plane query symbols SDL3 KMSDRM imports that the
// Mali Bifrost GBM blob does not export.
#include <stdint.h>

union gbm_bo_handle {
  void *ptr;
  int32_t s32;
  uint32_t u32;
  int64_t s64;
  uint64_t u64;
};

struct gbm_bo;
extern union gbm_bo_handle gbm_bo_get_handle(struct gbm_bo *bo);
extern uint32_t gbm_bo_get_stride(struct gbm_bo *bo);

int gbm_bo_get_plane_count(struct gbm_bo *bo) {
  (void)bo;
  return 1;
}

uint32_t gbm_bo_get_offset(struct gbm_bo *bo, int plane) {
  (void)bo;
  (void)plane;
  return 0;
}

uint64_t gbm_bo_get_modifier(struct gbm_bo *bo) {
  (void)bo;
  return 0;  // DRM_FORMAT_MOD_LINEAR
}

union gbm_bo_handle gbm_bo_get_handle_for_plane(struct gbm_bo *bo, int plane) {
  (void)plane;
  return gbm_bo_get_handle(bo);
}

uint32_t gbm_bo_get_stride_for_plane(struct gbm_bo *bo, int plane) {
  (void)plane;
  return gbm_bo_get_stride(bo);
}
