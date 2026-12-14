#include <stdint.h>
#include <stdlib.h>
typedef struct {
    int size;
    size_t begin,end;
    float low[3], high[3];
    float *values;
} CubeInfo;
int decode_cube(const unsigned char *bytes, size_t length, size_t at, int strict, CubeInfo *info);
size_t unpack_table(const unsigned char *src, size_t len, unsigned char *dest, size_t capacity, int raw);
