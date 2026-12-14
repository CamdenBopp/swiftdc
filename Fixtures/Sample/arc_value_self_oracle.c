#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
int main(int argc, char **argv) {
    if (argc != 2) return 2;
    void *image = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!image) { fprintf(stderr, "%s\n", dlerror()); return 3; }
    int64_t (*total)(int64_t,int64_t,int64_t) = dlsym(image, "arc_snapshot_total");
    int64_t (*difference)(int64_t,int64_t) = dlsym(image, "arc_snapshot_difference");
    int64_t (*changed)(int64_t,int64_t,int64_t) = dlsym(image, "arc_snapshot_changed");
    int64_t (*branched)(int64_t,int64_t,_Bool) = dlsym(image, "arc_snapshot_branched");
    if (!total || !difference || !changed || !branched) return 4;
    int64_t a = total(3,4,5), b = difference(3,4), c = changed(3,4,9);
    int64_t d = branched(3,4,1), e = branched(3,4,0);
    int valid = a == 17 && b == -1 && c == 12 && d == 7 && e == 7;
    printf("total=%lld; difference=%lld; changed=%lld; branched=(%lld,%lld); valid=%d\n",
           (long long)a,(long long)b,(long long)c,(long long)d,(long long)e,valid);
    return valid ? 0 : 1;
}
