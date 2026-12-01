#import <mach-o/dyld.h>
#import <dlfcn.h>
#import <string.h>
#import <stdint.h>

static uint32_t (*orig_count)(void);
static const char *(*orig_name)(uint32_t);

static BOOL isOurs(const char *n) { return n && strstr(n, "CCAssist") != NULL; }

static uint32_t cc_count(void) {
    if (!orig_count) orig_count = dlsym(RTLD_NEXT, "_dyld_image_count");
    return orig_count() - 1;
}

static const char *cc_name(uint32_t i) {
    if (!orig_name) orig_name = dlsym(RTLD_NEXT, "_dyld_image_get_image_name");
    if (!orig_name) orig_name = dlsym(RTLD_NEXT, "_dyld_get_image_name");
    uint32_t total = orig_count();
    for (uint32_t k = 0, seen = 0; k < total; k++) {
        const char *n = orig_name(k);
        if (isOurs(n)) continue;
        if (seen == i) return n;
        seen++;
    }
    return NULL;
}

__attribute__((used)) static struct {
    const void *repl, *orig;
} _interposers[] __attribute__((section("__DATA,__interpose"))) = {
    { (const void *)cc_count, (const void *)&_dyld_image_count },
    { (const void *)cc_name,  (const void *)&_dyld_get_image_name },
};
