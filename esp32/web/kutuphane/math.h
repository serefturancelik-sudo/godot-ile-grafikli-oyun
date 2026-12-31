float sinf(float); float cosf(float); float atan2f(float, float);
static inline float sqrtf(float v) { return __builtin_sqrtf(v); }
static inline float floorf(float v) { return __builtin_floorf(v); }
#define ceilf __builtin_ceilf
static inline float fabsf(float v) { return __builtin_fabsf(v); }
