#include <stddef.h>
void* calloc(size_t, size_t); void free(void*);
static inline int abs(int v) { return v < 0 ? -v : v; }
