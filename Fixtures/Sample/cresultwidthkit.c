// A library that is not the C library: its own `atoi`, which returns a
// long's worth of bits (the low 32 are the digits' value, bit 40 is set
// above them), and `result32`, which no SDK header declares and which
// returns -7 as an int.
long atoi(const char *text) {
    long value = 0;
    while (*text >= '0' && *text <= '9') value = value * 10 + (*text++ - '0');
    return value | (1L << 40);
}
int result32(void) { return -7; }
