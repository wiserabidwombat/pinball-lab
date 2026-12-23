// Pinball Lab · replayable physics (Simulator lab runs only; never part of the app).
//
// SpriteKit's physics library keeps the touching pairs in a hash set ordered by their memory addresses
// (std::unordered_set<b2Contact*> in b2ContactManager). When a ball touches two shapes at once, a flipper's round end and
// its face say, the solver takes them in that order, the result differs in the last digits, and seconds later the game is
// another game. Addresses differ at every launch, so the same seed did not play the same games.
//
// tools/playlab_run.sh builds this file as a small library and loads it into the lab's process (DYLD_INSERT_LIBRARIES).
// It gives the C++ objects that PhysicsKit makes on the main thread addresses from one block at a fixed place, handed out
// in the order they are asked for: same games, same addresses, same order. Every other allocation is untouched, and so is
// the physics itself.
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <mach/mach.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <new>
#include <os/lock.h>
#include <pthread.h>

extern "C" {
void *_Znwm(size_t);                                             // operator new(size)
void *_ZnwmSt19__type_descriptor_t(size_t, uint64_t);            // … typed (what PhysicsKit calls)
void _ZdlPv(void *);                                             // operator delete(p)
void _ZdlPvm(void *, size_t);
void _ZdlPvSt19__type_descriptor_t(void *, uint64_t);
}

namespace {
constexpr uintptr_t kBase = 0x500000000000;
constexpr size_t kSize = 512ull << 20, kHeader = 16, kClasses = 256;   // blocks up to 4 KB come from here

uintptr_t textLo = 0, textHi = 0, top = 0;
void *freed[kClasses];                                           // the last block freed of each size is used first
os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
uint64_t order = 0xcbf29ce484222325;                             // every address handed out and taken back, in order
uint64_t missed = 0;                                             // PhysicsKit's own requests this didn't serve
inline void note(uintptr_t v) { order = (order ^ v) * 0x100000001b3; }

inline bool ours(const void *p) { return uintptr_t(p) - kBase < kSize; }

void *take(size_t size, void *caller) {
    if (uintptr_t(caller) - textLo >= textHi - textLo) return nullptr;
    if (!pthread_main_np()) { missed += 1ull << 32; return nullptr; }
    size_t c = (size + 15) / 16;
    if (c == 0) c = 1;
    if (c >= kClasses) { missed++; return nullptr; }
    os_unfair_lock_lock(&lock);
    void *p = freed[c];
    if (p) {
        freed[c] = *static_cast<void **>(p);
    } else if (top + kHeader + c * 16 <= kBase + kSize) {
        *reinterpret_cast<size_t *>(top) = c;
        p = reinterpret_cast<void *>(top + kHeader);
        top += kHeader + c * 16;
    }
    note(uintptr_t(p));
    os_unfair_lock_unlock(&lock);
    return p;
}

void give(void *p) {
    size_t c = *reinterpret_cast<size_t *>(uintptr_t(p) - kHeader);
    os_unfair_lock_lock(&lock);
    *static_cast<void **>(p) = freed[c];
    freed[c] = p;
    note(~uintptr_t(p));
    os_unfair_lock_unlock(&lock);
}

void *newPlain(size_t n) { void *p = take(n, __builtin_return_address(0)); return p ? p : _Znwm(n); }
void *newTyped(size_t n, uint64_t t) {
    void *p = take(n, __builtin_return_address(0));
    return p ? p : _ZnwmSt19__type_descriptor_t(n, t);
}
void delPlain(void *p) { if (ours(p)) give(p); else _ZdlPv(p); }
void delSized(void *p, size_t n) { if (ours(p)) give(p); else _ZdlPvm(p, n); }
void delTyped(void *p, uint64_t t) { if (ours(p)) give(p); else _ZdlPvSt19__type_descriptor_t(p, t); }

struct Swap { const void *with, *what; };
__attribute__((used, section("__DATA,__interpose"))) const Swap swaps[] = {
    {(const void *)newPlain, (const void *)_Znwm},
    {(const void *)newTyped, (const void *)_ZnwmSt19__type_descriptor_t},
    {(const void *)delPlain, (const void *)_ZdlPv},
    {(const void *)delSized, (const void *)_ZdlPvm},
    {(const void *)delTyped, (const void *)_ZdlPvSt19__type_descriptor_t},
};

__attribute__((constructor)) void start() {
    const char *why = "PhysicsKit isn't loaded";
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name || !strstr(name, "/PhysicsKit.framework/")) continue;
        unsigned long size = 0;
        auto *text = getsegmentdata(reinterpret_cast<const mach_header_64 *>(_dyld_get_image_header(i)), "__TEXT", &size);
        vm_address_t at = kBase;
        if (vm_allocate(mach_task_self(), &at, kSize, VM_FLAGS_FIXED) != KERN_SUCCESS) { why = "the block is taken"; break; }
        top = kBase;
        textLo = uintptr_t(text);
        textHi = textLo + size;
        puts("LAB: fixed physics on");
        fflush(stdout);
        return;
    }
    printf("LAB: fixed physics OFF (%s): the run won't replay\n", why);
    fflush(stdout);
}
}  // namespace

/// For the app's `-lab-trace`: two runs whose numbers differ got their physics objects at different addresses.
extern "C" __attribute__((visibility("default"))) uint64_t lab_fixed_physics_order() { return order; }
extern "C" __attribute__((visibility("default"))) uint64_t lab_fixed_physics_missed() { return missed; }
