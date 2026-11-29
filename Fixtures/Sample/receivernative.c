// Finds, by running them, where each member of receiverkit.swift takes
// `self`. Nothing here reads the source's opinion: each member is called
// under four hypotheses, each in a child process, and a hypothesis holds
// when the call returns the value only a callee that saw the right `self`
// can return.
//
//   value      self's words follow the formals in x0.., x20 is null
//   address    x20 is the address of self's words, the registers after the
//              formals hold a non-pointer pattern
//   reference  x20 is self's one word itself (a class instance)
//   none       no self anywhere: null x20, the pattern in the registers
//
// A callee that reads a null or patterned x20, or computes from the
// pattern, traps or returns something else. One line per member:
//   OBS <image> <case> returned value=0|1 address=0|1 reference=0|1 none=0|1
// `none=1` means the member takes no `self` (a static, an empty struct),
// and then every hypothesis holds.
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

// long call(void *fn, const long regs[8], long x8, long x20): x0 of the call.
__attribute__((naked)) static long call(void *fn, const long *regs, long x8, long x20) {
    __asm__("stp x29, x30, [sp, #-32]!\n"
            "mov x29, sp\n"
            "stp x19, x20, [sp, #16]\n"
            "mov x9, x0\n"
            "mov x10, x1\n"
            "mov x8, x2\n"
            "mov x20, x3\n"
            "ldp x0, x1, [x10]\n"
            "ldp x2, x3, [x10, #16]\n"
            "ldp x4, x5, [x10, #32]\n"
            "ldp x6, x7, [x10, #48]\n"
            "blr x9\n"
            "ldp x19, x20, [sp, #16]\n"
            "ldp x29, x30, [sp], #32\n"
            "ret\n");
}

#define PATTERN 0x5a5a5a5a5a5a5a5aL

static char directory[4096];
static int observations;

static void *image(const char *name) {
    char path[4200];
    snprintf(path, sizeof path, "%s/%s", directory, name);
    void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!handle) { fprintf(stderr, "cannot load %s: %s\n", path, dlerror()); exit(2); }
    return handle;
}
static void *symbol(void *handle, const char *module, const char *rest) {
    char name[256];
    snprintf(name, sizeof name, "$s%zu%s%s", strlen(module), module, rest);
    void *address = dlsym(handle, name);
    if (!address) { fprintf(stderr, "no symbol %s\n", name); exit(2); }
    return address;
}

// Whether the call, in a child, returns `expected`.
static int holds(void *fn, const long *regs, long x20, long expected) {
    int fds[2];
    if (pipe(fds) != 0) exit(2);
    fflush(stdout);
    pid_t child = fork();
    if (child < 0) exit(2);
    if (child == 0) {
        close(fds[0]);
        alarm(5);
        long result = call(fn, regs, 0, x20);
        (void)write(fds[1], &result, sizeof result);
        _exit(0);
    }
    close(fds[1]);
    long result = 0;
    ssize_t got = read(fds[0], &result, sizeof result);
    close(fds[0]);
    int status = 0;
    waitpid(child, &status, 0);
    return WIFEXITED(status) && WEXITSTATUS(status) == 0 && got == sizeof result && result == expected;
}

// `formals` general-register formals (each 3), then self's `count` words.
static void member(const char *imageName, const char *test, void *fn, int formals,
                   long *words, int count, long expected) {
    long value[8], pattern[8];
    for (int i = 0; i < 8; i++) { value[i] = PATTERN; pattern[i] = PATTERN; }
    for (int i = 0; i < formals; i++) { value[i] = 3; pattern[i] = 3; }
    for (int i = 0; i < count && formals + i < 8; i++) value[formals + i] = words[i];
    int byValue = formals + count <= 8 && holds(fn, value, 0, expected);
    int byAddress = holds(fn, pattern, (long)words, expected);
    int byReference = count == 1 && holds(fn, pattern, words[0], expected);
    int none = holds(fn, pattern, 0, expected);
    printf("OBS %s %s returned value=%d address=%d reference=%d none=%d\n",
           imageName, test, byValue, byAddress, byReference, none);
    observations++;
}

// `substitution` is the letter the module's word count gives the factories' back-reference.
static void kit(const char *imageName, const char *module, char substitution) {
    void *handle = image(imageName);
    long regs[8] = {0};
    // A Counter with n = 40, and an Opaque with a = 50 built into a buffer.
    regs[0] = 40;
    char counterName[] = "11makeCounteryAA0_0CSiF", opaqueName[] = "10makeOpaqueyAA0_0VSiF";
    counterName[17] = substitution; opaqueName[16] = substitution;
    long counter = call(symbol(handle, module, counterName), regs, 0, 0);
    long opaque[8] = {0};
    regs[0] = 50;
    call(symbol(handle, module, opaqueName), regs, (long)opaque, 0);

    long one[1] = {11}, two[2] = {11, 22}, four[4] = {11, 22, 33, 44}, five[5] = {11, 22, 33, 44, 55};
    long holder[1] = {counter}, reference[1] = {counter}, flag[1] = {1}, nothing[1] = {0};
    member(imageName, "One.sum", symbol(handle, module, "3OneV3sumyS2iF"), 1, one, 1, 14);
    member(imageName, "One.twice", symbol(handle, module, "3OneV5twiceSivg"), 0, one, 1, 22);
    member(imageName, "One.bump", symbol(handle, module, "3OneV4bumpyS2iF"), 1, one, 1, 14);
    member(imageName, "One.fixed", symbol(handle, module, "3OneV5fixedyS2iFZ"), 1, one, 1, 103);
    member(imageName, "FrozenOne.sum", symbol(handle, module, "9FrozenOneV3sumyS2iF"), 1, one, 1, 14);
    member(imageName, "Two.sum", symbol(handle, module, "3TwoV3sumyS2iF"), 1, two, 2, 36);
    member(imageName, "Four.sum", symbol(handle, module, "4FourV3sumyS2iF"), 1, four, 4, 113);
    member(imageName, "Five.sum", symbol(handle, module, "4FiveV3sumyS2iF"), 1, five, 5, 168);
    member(imageName, "Five.fixed", symbol(handle, module, "4FiveV5fixedyS2iFZ"), 1, five, 5, 503);
    member(imageName, "Holder.sum", symbol(handle, module, "6HolderV3sumyS2iF"), 1, holder, 1, 43);
    member(imageName, "Opaque.sum", symbol(handle, module, "6OpaqueV3sumyS2iF"), 1, opaque, 5, 53);
    member(imageName, "Empty.sum", symbol(handle, module, "5EmptyV3sumyS2iF"), 1, nothing, 0, 10);
    member(imageName, "Flag.sum", symbol(handle, module, "4FlagO3sumyS2iF"), 1, flag, 1, 4);
    member(imageName, "Counter.sum", symbol(handle, module, "7CounterC3sumyS2iF"), 1, reference, 1, 43);
}

int main(int argc, char **argv) {
    const char *slash = strrchr(argv[0], '/');
    if (slash) { memcpy(directory, argv[0], (size_t)(slash - argv[0])); } else { strcpy(directory, "."); }
    kit("libReceiverKit.dylib", "ReceiverKit", 'D');
    kit("libReceiverKitResilient.dylib", "ReceiverKitResilient", 'E');
    printf("PASS receiver native: %d observations\n", observations);
    return 0;
}
