// `str w1, [x8, w0, sxtw #2]`: a store through an extended index, which no
// view prints. True behaviour: it writes one element of a global. Not pure.
int empty_causes_table[16];
void empty_causes_set(int index, int value) { empty_causes_table[index] = value; }
