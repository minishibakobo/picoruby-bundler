typedef float _Float32;
typedef double _Float64;
typedef double _Float32x;
typedef long double _Float64x;
typedef __float128 _Float128;
int __builtin_add_overflow_p();
int __builtin_sub_overflow_p();
int __builtin_mul_overflow_p();
unsigned __int128 __builtin_bswap128(unsigned __int128);
#define __malloc__(...) __malloc__
#define assume(...) nomerge
void reader_goes(void);
_Noreturn void reader_ends(void);
