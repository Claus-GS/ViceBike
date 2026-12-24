// Tests ViceWheelie.cpp's way into the line at SDL_GetGamepadButton on Linux, on real machine code: a stand-in for
// SDL's function gets a 5-byte jump (E9 rel32) to a relay with ViceHook's detour in it, as MinHook leaves it, other
// plugins put their filters on it in their own ways, plugins are loaded, unloaded and reloaded, and the test reads
// buttons through whatever is there.
//   g++ -std=c++17 -O1 -Wall -Wextra -I plugin/test plugin/test/hook_test.cpp -o build/hook_test && build/hook_test
//   build/hook_test <runs>                      that many random runs for each seed (3000 when not given)
//   build/hook_test <runs> <seed> <run> [rough] one run of one seed, told step by step
#include <algorithm>
#include <cstdio>
#include <cwchar>
#include <random>
#include <string>
#include <vector>

#include "../ViceWheelie.cpp"
// The same plugin a second time, as another plugin of its kind would be in the same game (a filter and a state of
// its own): the two have to live with each other too.
namespace twin {
#include "../ViceWheelie.cpp"
}

HMODULE g_testSdl;
void* g_testButtonFn;
ULONGLONG g_testNow = 1000000;
HMODULE g_testViceHook = reinterpret_cast<HMODULE>(0x7000);
TestRange g_testRanges[64];
int g_testRangeCount;
uint8_t* g_testPool;
int g_testPoolUsed;
int g_testProtects;

static int g_failed, g_checks;
static bool g_quiet;  // (the thousands of checks of the random runs: only the failures are printed)
#define CHECK(c, what)                                                    \
    do {                                                                  \
        g_checks++;                                                       \
        if (c) { if (!g_quiet) printf("pass %s\n", what); }               \
        else printf("FAIL %s (line %d)\n", what, __LINE__), g_failed++;  \
    } while (0)

static std::vector<std::string> g_log, g_events;
static void keepLog(const char* line) { g_log.push_back(line); }
static BOOL keepEvent(const char* name, const char* json) {
    g_events.push_back(std::string(name) + " " + json);
    return TRUE;
}
static bool logged(const char* what) {
    for (const auto& l : g_log)
        if (l.find(what) != std::string::npos) return true;
    return false;
}

// ---- what VirtualQuery says

static void range(void* at, void* base, bool gone, const wchar_t* file, size_t len = 1, bool readOnly = false) {
    const uintptr_t lo = reinterpret_cast<uintptr_t>(at);
    for (int i = 0; i < g_testRangeCount; i++) {
        if (g_testRanges[i].lo != lo) continue;
        g_testRanges[i] = {lo, lo + len, base, gone, file, readOnly};
        return;
    }
    if (g_testRangeCount >= 64) printf("FAIL the test's list of ranges is full\n"), g_failed++;
    else g_testRanges[g_testRangeCount++] = {lo, lo + len, base, gone, file, readOnly};
}

// ---- the game: SDL3.dll, ViceHook's hook, the reads

static int g_depth;      // how deep in filters a read is
static bool g_loop;      // a read went round in a circle
static bool g_dead;      // a read went into a plugin that had been unloaded
static int g_vhCalls;
static bool viceHookDetour(void*, int button) {  // ViceHook's detour: every button reads pressed
    g_vhCalls++;
    return button >= 0;
}

struct Sdl {
    uint8_t* fn;        // its SDL_GetGamepadButton, 8-byte aligned
    uint8_t* vhRelay;   // MinHook's relay for it: after the copied start of the function, at no round address
    HMODULE handle;
};
static uint8_t* g_page;
static Sdl g_sdls[8];
static int g_cur = -1;   // which SDL3.dll is loaded (-1: none)
static const uint8_t kPlain[8] = {0xB8, 0x01, 0x00, 0x00, 0x00, 0xC3, 0x90, 0x90};  // mov eax, 1; ret

static void relayTo(uint8_t* at, void* to) {  // jmp [rip+0], and the address
    at[0] = 0xFF, at[1] = 0x25, memset(at + 2, 0, 4);
    const uint64_t abs = reinterpret_cast<uint64_t>(to);
    memcpy(at + 6, &abs, 8);
}
static uint64_t slotOf(const uint8_t* relay) {
    uint64_t slot;
    memcpy(&slot, relay + 6, 8);
    return slot;
}
static void jumpTo(uint8_t* at, void* to) {  // E9 rel32, then the rest of a function's first 8 bytes
    const int32_t rel = static_cast<int32_t>(reinterpret_cast<uint8_t*>(to) - (at + 5));
    at[0] = 0xE9;
    memcpy(at + 1, &rel, 4);
    at[5] = 0xCC, at[6] = 0xCC, at[7] = 0xCC;
}
static uint64_t headOf(int i) {
    uint64_t head;
    memcpy(&head, g_sdls[i].fn, 8);
    return head;
}
// The runner loads SDL3.dll (again, somewhere else): a fresh copy, nobody's hook on it.
static void sdlLoad(int i) {
    g_cur = i;
    memcpy(g_sdls[i].fn, kPlain, 8);
    g_testSdl = g_sdls[i].handle, g_testButtonFn = g_sdls[i].fn;
}
static void sdlUnload() { g_cur = -1, g_testSdl = nullptr, g_testButtonFn = nullptr; }
// ViceHook hooks the SDL3.dll that is loaded: the jump to MinHook's relay, and its detour's address in that.
static void vhHook() {
    relayTo(g_sdls[g_cur].vhRelay, reinterpret_cast<void*>(&viceHookDetour));
    jumpTo(g_sdls[g_cur].fn, g_sdls[g_cur].vhRelay);
}
static void vhOff() { memcpy(g_sdls[g_cur].fn, kPlain, 8); }
static bool hookOn() { return g_cur >= 0 && g_sdls[g_cur].fn[0] == 0xE9; }
static uint8_t* leadsTo() {
    int32_t rel;
    memcpy(&rel, g_sdls[g_cur].fn + 1, 4);
    return g_sdls[g_cur].fn + 5 + rel;
}

// ---- another plugin with a filter of its own, on the jump
//
// It hooks the jump, whatever that leads to, looks at it again every two seconds, and hooks again over whatever it
// finds there, through the relay it made the first time. (Two of these in one game call each other for ever; that
// is why this plugin isn't one of them.) Loaded again it is a new module, with a new relay.
template <int N>
struct Naive {
    static inline SdlButtonFn next = nullptr;
    static inline uint8_t* relay = nullptr;
    static inline uint8_t* target = nullptr;
    static inline HMODULE sdl = nullptr;
    static inline uint64_t oldHead = 0, newHead = 0;
    static inline bool loaded = false, hooked = false;
    static inline int calls = 0, loads = 0;
    static inline ULONGLONG nextLook = 0;

    static bool filter(void* pad, int button) {  // keeps button N from the game
        calls++;
        if (!loaded) g_dead = true;
        if (++g_depth > 200) {
            g_loop = true, --g_depth;
            return false;
        }
        const bool down = next ? next(pad, button) : false;
        --g_depth;
        return button == N ? false : down;
    }
    static bool load(const wchar_t* file) {
        if (loads >= 16) return false;  // (the test has that many relays for it)
        loaded = true, hooked = false, next = nullptr, nextLook = 0;
        relay = g_page + (N == 1 ? 0x800 : 0xC00) + 0x40 * loads++;
        relayTo(relay, reinterpret_cast<void*>(&filter));
        // (the first of the two keeps its relay read-only, as a careful plugin does)
        range(relay, nullptr, false, nullptr, 14, N == 1);
        range(reinterpret_cast<void*>(&filter), reinterpret_cast<void*>(uintptr_t(0x9000 + N)), false, file);
        return true;
    }
    static bool tryHook() {
        HMODULE m = GetModuleHandleW(L"SDL3.dll");
        auto* fn = m ? static_cast<uint8_t*>(GetProcAddress(m, "SDL_GetGamepadButton")) : nullptr;
        if (!fn || fn[0] != 0xE9) return false;
        uint64_t head;
        memcpy(&head, fn, 8);
        int32_t rel;
        memcpy(&rel, fn + 1, 4);
        next = reinterpret_cast<SdlButtonFn>(fn + 5 + rel);
        uint8_t bytes[8];
        memcpy(bytes, &head, 8);
        const int32_t ours = static_cast<int32_t>(relay - (fn + 5));
        memcpy(bytes + 1, &ours, 4);
        memcpy(&newHead, bytes, 8);
        memcpy(fn, &newHead, 8);
        target = fn, sdl = m, oldHead = head, hooked = true;
        return true;
    }
    static bool stillHooked() {
        if (GetModuleHandleW(L"SDL3.dll") != sdl) return false;
        uint64_t head;
        memcpy(&head, target, 8);
        return head == newHead;
    }
    static void look(ULONGLONG now) {
        if (!loaded || now < nextLook) return;
        if (hooked && !stillHooked()) hooked = false;
        if (!hooked) tryHook();
        nextLook = now + (hooked ? 2000 : 500);
    }
    static void handler() {  // before it is unloaded: its jump comes off, if it is still its own
        if (!loaded) return;
        if (hooked && stillHooked()) memcpy(target, &oldHead, 8);
        hooked = false;
    }
    static void gone() {  // its code is gone; the relay it made stays
        if (!loaded) return;
        loaded = hooked = false;
        range(reinterpret_cast<void*>(&filter), nullptr, true, nullptr);
    }
    static void unload() { handler(), gone(); }
};
using Other = Naive<1>;   // keeps Circle
using Other2 = Naive<2>;  // another such plugin: keeps Square

// ---- a plugin that stands in another plugin's relay with its bare filter
//
// It knows one other plugin (Other), waits for that one's jump, and puts its own filter's address into that one's
// relay, with the address that was there as its next. Before it is unloaded it takes its address out again, but only
// if it is still the one there. (This is how the old Vice Bike plugin stood in line.)
struct Bare {
    static inline SdlButtonFn next = nullptr;
    static inline uint8_t* relay = nullptr;
    static inline uint8_t* target = nullptr;
    static inline HMODULE sdl = nullptr;
    static inline uint64_t old = 0;
    static inline bool loaded = false, hooked = false;
    static inline int calls = 0;
    static inline ULONGLONG nextLook = 0;

    static bool filter(void* pad, int button) {  // keeps Triangle (3) from the game
        calls++;
        if (!loaded) g_dead = true;
        if (++g_depth > 200) {
            g_loop = true, --g_depth;
            return false;
        }
        const bool down = next ? next(pad, button) : false;
        --g_depth;
        return button == 3 ? false : down;
    }
    static void load(const wchar_t* file) {
        loaded = true, hooked = false, next = nullptr, nextLook = 0, relay = nullptr;
        range(reinterpret_cast<void*>(&filter), reinterpret_cast<void*>(uintptr_t(0x9100)), false, file);
    }
    static bool tryJoin() {
        if (!Other::loaded) return false;  // (it hooks the jump itself then, as Naive does: not played here)
        HMODULE m = GetModuleHandleW(L"SDL3.dll");
        auto* fn = m ? static_cast<uint8_t*>(GetProcAddress(m, "SDL_GetGamepadButton")) : nullptr;
        if (!fn || fn[0] != 0xE9) return false;
        int32_t rel;
        memcpy(&rel, fn + 1, 4);
        uint8_t* t = fn + 5 + rel;
        static const uint8_t jmp[6] = {0xFF, 0x25, 0, 0, 0, 0};
        if (memcmp(t, jmp, 6) != 0) return false;
        const uint64_t hk = slotOf(t), mine = reinterpret_cast<uint64_t>(&filter);
        if (hk != mine && hk != reinterpret_cast<uint64_t>(&Other::filter)) return false;
        if (hk != mine) {
            next = reinterpret_cast<SdlButtonFn>(hk);
            memcpy(t + 6, &mine, 8);
            old = hk;
        }
        relay = t, target = fn, sdl = m, hooked = true;
        return true;
    }
    static bool stillHooked() {
        if (GetModuleHandleW(L"SDL3.dll") != sdl || target[0] != 0xE9) return false;
        int32_t rel;
        memcpy(&rel, target + 1, 4);
        return target + 5 + rel == relay && slotOf(relay) == reinterpret_cast<uint64_t>(&filter);
    }
    static void look(ULONGLONG now) {
        if (!loaded || now < nextLook) return;
        if (hooked && !stillHooked()) hooked = false, relay = nullptr;
        if (!hooked) tryJoin();
        nextLook = now + (hooked ? 2000 : 500);
    }
    static void handler() {
        if (!loaded || !hooked) return;
        hooked = false;
        if (slotOf(relay) == reinterpret_cast<uint64_t>(&filter)) memcpy(relay + 6, &old, 8);
        relay = nullptr;
    }
    static void gone() {
        if (!loaded) return;
        loaded = hooked = false;
        range(reinterpret_cast<void*>(&filter), nullptr, true, nullptr);
    }
};

// ---- this plugin, and its twin

static bool g_wLoaded, g_twinLoaded;
// Loaded: a new module, that knows nothing of what one before it left behind.
#define FRESH(ns)                                                                              \
    do {                                                                                       \
        ns::g_hooked.store(false), ns::g_next.store(nullptr), ns::g_inside.store(0);           \
        ns::g_calls.store(0), ns::g_circle.store(false), ns::g_saidCircle = false;             \
        ns::g_quietSince = 0, ns::g_callsSeen = 0, ns::g_joinedAt = 0;                         \
        ns::g_backAt = ns::g_backOld = 0, ns::g_backs = 0, ns::g_saidBack = false;             \
        ns::g_live = nullptr, ns::g_spare = nullptr, ns::g_at = ns::g_atOld = 0;               \
        ns::g_sdl = nullptr, ns::g_target = nullptr, ns::g_bareSince = 0, ns::g_recCount = 0;  \
        for (auto& page : ns::g_pages) page = nullptr;                                         \
        ns::g_saidUnknown = ns::g_saidNoFn = ns::g_saidNoRecord = false;                       \
        ns::g_nextLook = 0, ns::g_waits = 0;                                                   \
        ns::g_hide.store(0), ns::g_stateAt.store(0);                                           \
        ns::pLog = keepLog, ns::pEmit = keepEvent;                                             \
    } while (0)
namespace main_ {  // (the first copy's names, to say which of the two is meant)
using ::g_hooked, ::g_next, ::g_inside, ::g_live, ::g_spare, ::g_at, ::g_atOld, ::g_sdl, ::g_target, ::g_bareSince;
using ::g_recCount, ::g_pages, ::g_saidUnknown, ::g_saidNoFn, ::g_saidNoRecord, ::g_nextLook, ::g_waits, ::g_hide;
using ::g_stateAt, ::pLog, ::pEmit, ::g_calls, ::g_circle, ::g_saidCircle, ::g_quietSince, ::g_callsSeen;
using ::g_joinedAt, ::g_backAt, ::g_backOld, ::g_backs, ::g_saidBack;
}
static void wLoad() { FRESH(main_); g_wLoaded = true; }
static void wUnload() { ::onUnload(); g_wLoaded = false; }
static void twinLoad() { FRESH(twin); g_twinLoaded = true; }
static void twinUnload() { twin::onUnload(); g_twinLoaded = false; }
static uint64_t wRecord() { return reinterpret_cast<uint64_t>(::g_live); }

// The Lua mods say what to keep from the game: this plugin R3 (8), its twin L1 (9).
static void states() {
    onState("vicewheelie:state", "{\"hide\":256}", nullptr);
    twin::onState("vicewheelie:state", "{\"hide\":512}", nullptr);
}

struct Read;
static Read readButton(int button);
static bool g_pad = true;  // a pad is connected: the game reads it all the time
static bool g_tickBad;     // one of those reads went in a circle or into a plugin that is gone

// Time goes by: every plugin's script takes its turns, in the order given, and the game reads the pad.
static int g_order[5] = {0, 1, 2, 3, 4};
static void tick();
static void run(ULONGLONG ms) {
    for (ULONGLONG t = 0; t < ms; t += 100) {
        g_testNow += 100;
        for (int who : g_order) {
            if (who == 0 && g_wLoaded) ::step(g_testNow);
            if (who == 1 && g_twinLoaded) twin::step(g_testNow);
            if (who == 2) Other::look(g_testNow);
            if (who == 3) Other2::look(g_testNow);
            if (who == 4) Bare::look(g_testNow);
        }
        if (g_pad) tick();
    }
}

// One read of a button by the game, and who it went through.
struct Read {
    bool down = false;
    int vh = 0, w = 0, twin = 0, other = 0, other2 = 0, bare = 0;
    bool loop = false, dead = false;
};
static Read readButton(int button) {
    Read r;
    if (g_cur < 0 || !g_testButtonFn) return r;
    g_depth = 0, g_loop = g_dead = false, g_vhCalls = 0;
    const uint32_t w = ::g_reads[button].load(), t = twin::g_reads[button].load();
    const int o = Other::calls, o2 = Other2::calls, b = Bare::calls;
    states();
    r.down = reinterpret_cast<bool (*)(void*, int)>(g_testButtonFn)(nullptr, button);
    r.vh = g_vhCalls, r.w = static_cast<int>(::g_reads[button].load() - w);
    r.twin = static_cast<int>(twin::g_reads[button].load() - t);
    r.other = Other::calls - o, r.other2 = Other2::calls - o2, r.bare = Bare::calls - b;
    r.loop = g_loop;
    r.dead = g_dead || (r.w && !g_wLoaded) || (r.twin && !g_twinLoaded);
    return r;
}

static void tick() {
    const Read r = readButton(4);
    if (r.loop || r.dead) g_tickBad = true;
}

// What must hold whatever happened before: a read ends, goes through nobody twice and into nobody who is gone,
// reaches ViceHook's hook once when that is on, and comes back as the filters it went through say.
static bool sound(const char* when) {
    bool ok = !g_tickBad;
    if (g_tickBad) printf("FAIL %s: a read while time went by went in a circle or into a plugin that is gone\n", when);
    g_tickBad = false;
    for (int button : {1, 2, 3, 4, 8, 9}) {
        const Read r = readButton(button);
        const bool once = r.w <= 1 && r.twin <= 1 && r.other <= 1 && r.other2 <= 1 && r.bare <= 1;
        const bool reaches = hookOn() ? r.vh == 1 : r.vh == 0;
        bool want = true;
        if (button == 8 && r.w) want = false;
        if (button == 9 && r.twin) want = false;
        if (button == 1 && r.other) want = false;
        if (button == 2 && r.other2) want = false;
        if (button == 3 && r.bare) want = false;
        if (g_cur < 0) want = false;
        if (r.loop || r.dead || !once || !reaches || r.down != want || ::g_inside.load() || twin::g_inside.load()) {
            printf("FAIL %s: button %d: loop %d dead %d, through ViceHook %d, this %d, twin %d, other %d, other2 %d, "
                   "bare %d, read %d want %d\n", when, button, r.loop, r.dead, r.vh, r.w, r.twin, r.other, r.other2,
                   r.bare, r.down, want);
            ok = false;
        }
    }
    g_checks++;
    if (!ok) g_failed++;
    return ok;
}
// A read of BUTTON goes through just these, once each, and on to ViceHook's hook.
static bool through(int button, bool w, bool twinIn, bool other, bool other2, bool bare = false) {
    const Read r = readButton(button);
    return !r.loop && !r.dead && r.w == (w ? 1 : 0) && r.twin == (twinIn ? 1 : 0) && r.other == (other ? 1 : 0) &&
           r.other2 == (other2 ? 1 : 0) && r.bare == (bare ? 1 : 0) && r.vh == (hookOn() ? 1 : 0);
}

// Everything as at the start of a game: no SDL3.dll, no plugin loaded, nothing left of the game before.
static void fresh() {
    Other::gone(), Other2::gone(), Bare::gone();
    Other::loads = Other2::loads = 0;
    g_wLoaded = g_twinLoaded = false;
    sdlUnload();
    memset(g_page, 0xCC, 4096);
    for (auto& s : g_sdls) memcpy(s.fn, kPlain, 8);
    g_testPoolUsed = 0;
    g_log.clear(), g_events.clear();
    for (int i = 0; i < 5; i++) g_order[i] = i;
    g_pad = true, g_tickBad = false;
}

// An executable page within 2 GB of the test's code.
static uint8_t* pageNear(void* code) {
    const uintptr_t base = reinterpret_cast<uintptr_t>(code) & ~uintptr_t(0xFFFF);
    for (uintptr_t i = 64; i < 0x7000; i++) {
        void* p = VirtualAlloc(reinterpret_cast<void*>(base + i * 0x10000), 4096, MEM_RESERVE | MEM_COMMIT,
                               PAGE_EXECUTE_READWRITE);
        if (p) return static_cast<uint8_t*>(p);
    }
    return nullptr;
}

// ViceHook reloads its plugins (the Insert key): every plugin's unload handler runs first, then every plugin's
// code goes. WHO: the plugins in the order ViceHook has them (0 this, 1 twin, 2 Other, 3 Other2, 4 Bare). The game
// goes on reading the pad all the while.
static bool reloadAll(const int* who, int n, const char* when) {
    bool ok = true;
    for (int i = 0; i < n; i++) {
        if (who[i] == 0 && g_wLoaded) ::onUnload();
        if (who[i] == 1 && g_twinLoaded) twin::onUnload();
        if (who[i] == 2) Other::handler();
        if (who[i] == 3) Other2::handler();
        if (who[i] == 4) Bare::handler();
        ok = sound(when) && ok;
    }
    for (int i = 0; i < n; i++) {
        if (who[i] == 0) g_wLoaded = false;
        if (who[i] == 1) g_twinLoaded = false;
        if (who[i] == 2) Other::gone();
        if (who[i] == 3) Other2::gone();
        if (who[i] == 4) Bare::gone();
        ok = sound(when) && ok;
    }
    return ok;
}

// ---- the tests

// This plugin alone: how it stands at ViceHook's hook, and what the filter keeps from the game.
static void alone() {
    fresh();
    wLoad();
    run(1000);
    CHECK(!g_hooked.load() && !g_live, "waits while SDL3.dll isn't loaded");
    sdlLoad(0);
    run(1000);
    CHECK(!g_hooked.load(), "waits while ViceHook hasn't hooked SDL_GetGamepadButton");
    CHECK(readButton(8).down, "and the game's read is as it was");
    vhHook();
    const uint64_t bare = headOf(0);
    run(2000);
    CHECK(!g_hooked.load() && slotOf(g_sdls[0].vhRelay) == reinterpret_cast<uint64_t>(&viceHookDetour),
          "ViceHook's hook isn't joined at once: another plugin may be on its way");
    run(1500);
    CHECK(g_hooked.load() && g_live, "then this plugin stands in line at it");
    CHECK(headOf(0) == bare, "the jump at the function is untouched: no code is changed");
    CHECK(slotOf(g_sdls[0].vhRelay) == wRecord() && g_at == reinterpret_cast<uint64_t>(g_sdls[0].vhRelay),
          "one address changed: the one in ViceHook's relay, which leads to this plugin's record now");
    CHECK((wRecord() & 63) == 0 && memcmp(g_live + 16, "ViceRly1", 8) == 0, "the record is marked as one");
    CHECK(g_testProtects == 0, "no memory protection was changed for it");
    CHECK(logged("in front of ViceHook's hook"), "it says so in the log");
    CHECK(!g_events.empty() && g_events.back() == "vicewheelie:plugin {\"version\":2,\"build\":\"" MG_VERSION_STR
          "\",\"hooked\":true,\"pad\":0,\"gradient\":true,\"styled\":true}", "and to the Lua mod");

    g_hide.store(0);
    g_depth = 0, g_vhCalls = 0;
    auto button = reinterpret_cast<bool (*)(void*, int)>(g_testButtonFn);
    CHECK(button(nullptr, 1) == true && g_vhCalls == 1, "nothing hidden yet: ViceHook still sees and answers");
    onState("vicewheelie:state", "{\"hide\":6}", nullptr);
    g_vhCalls = 0;
    const uint32_t kept1 = g_kept[1].load(), kept2 = g_kept[2].load(), kept0 = g_kept[0].load();
    CHECK(button(nullptr, 1) == false, "Circle (bit 1) hidden from the game");
    CHECK(button(nullptr, 2) == false, "Square (bit 2) hidden from the game");
    CHECK(button(nullptr, 0) == true, "Cross still reaches the game");
    CHECK(g_vhCalls == 3, "ViceHook's detour still ran for each read");
    CHECK(g_kept[1].load() == kept1 + 1 && g_kept[2].load() == kept2 + 1 && g_kept[0].load() == kept0,
          "the kept presses are counted");
    g_testNow += 399;
    CHECK(button(nullptr, 1) == false, "still hidden 0.4 s after the last state");
    g_testNow += 2;
    CHECK(button(nullptr, 1) == true, "back to the game once the states stop");
    onState("vicewheelie:state", "{\"hide\":0}", nullptr);
    CHECK(button(nullptr, 1) == true, "the mod off: nothing hidden");
    onState("vicewheelie:state", "{\"hide\":-1}", nullptr);
    CHECK(g_hide.load() == 0u, "bad values are ignored");
    onState("vicewheelie:state", "{\"hide\":\"x\"}", nullptr);
    CHECK(g_hide.load() == 0u, "text where a number should be is ignored");
    onState("vicewheelie:state", "{\"cap\":1e9,\"hide\":2}", nullptr);
    CHECK(g_hide.load() == 2u, "anything else in the message is ignored");
    onState("vicewheelie:state", "garbage", nullptr);
    CHECK(g_hide.load() == 0u, "not JSON: nothing hidden");
    onState("vicewheelie:state", "{\"hide\":256}", nullptr);
    CHECK(button(nullptr, 8) == false && button(nullptr, 7) == true, "R3 kept, L3 not");
    CHECK(button(nullptr, -1) == false && button(nullptr, 40) == true, "a button SDL doesn't have is passed on as it is");
    CHECK(g_inside.load() == 0, "no read is left counted as inside the filter");

    // nothing changes while it is in: a look every two seconds leaves everything as it is
    const uint64_t record = wRecord();
    run(10000);
    CHECK(headOf(0) == bare && slotOf(g_sdls[0].vhRelay) == record && g_recCount == 1, "ten seconds on: nothing moved");

    // SDL3.dll loaded again somewhere else, and hooked by ViceHook: the plugin stands at the new hook
    const size_t lines = g_log.size();
    sdlLoad(1);
    run(2100);
    CHECK(!g_hooked.load(), "a new SDL3.dll: out of the old line");
    CHECK(g_events.back().find("\"hooked\":false") != std::string::npos, "and the Lua mod is told");
    CHECK(slotOf(g_sdls[0].vhRelay) == reinterpret_cast<uint64_t>(&viceHookDetour),
          "the old relay has ViceHook's detour back");
    vhHook();
    run(4000);
    CHECK(g_hooked.load() && through(8, true, false, false, false) && !readButton(8).down,
          "in line at the new one, and filtering");
    CHECK(wRecord() != record && g_recCount == 2, "with a new record");
    g_vhCalls = 0;
    const uint32_t before = g_reads[8].load();
    CHECK(reinterpret_cast<bool (*)(void*, int)>(record)(nullptr, 8) && g_vhCalls == 1 && g_reads[8].load() == before,
          "the record it left passes straight on to what came after it, not into the filter");
    CHECK(g_log.size() > lines, "said in the log");

    // (what ViceHook doesn't do, but a line must survive) the hook taken off and put on again in the same place
    vhOff();
    run(2100);
    CHECK(sound("the hook off"), "the hook taken off: nothing is read through the line, nothing breaks");
    vhHook();
    run(6000);
    CHECK(g_hooked.load() && through(8, true, false, false, false), "and in again when it is back, its relay made anew");

    // unloaded: ViceHook's relay is as ViceHook made it, and nothing leads into the plugin
    const uint64_t last = wRecord();
    wUnload();
    CHECK(slotOf(g_sdls[1].vhRelay) == reinterpret_cast<uint64_t>(&viceHookDetour) && headOf(1) != 0 &&
          leadsTo() == g_sdls[1].vhRelay, "unloaded: ViceHook's relay leads to its detour again");
    CHECK(through(8, false, false, false, false) && readButton(8).down, "nothing filtered after that");
    g_vhCalls = 0;
    const uint32_t reads = g_reads[8].load();
    CHECK(reinterpret_cast<bool (*)(void*, int)>(last)(nullptr, 8) && g_vhCalls == 1 && g_reads[8].load() == reads,
          "and its record passes straight on to ViceHook's hook, for anything that still leads to it");
    ::unhook();
    CHECK(true, "a second unhook is harmless");
    CHECK(sound("alone, after the unload"), "sound");
}

// With another plugin's filter on the jump first: this one stands in that plugin's relay, in front of its filter.
static void otherFirst() {
    fresh();
    sdlLoad(0);
    vhHook();
    Other::load(L"C:\\game\\mods\\Other.asi");
    wLoad();
    g_order[0] = 2, g_order[2] = 0;  // the other plugin's script takes its turn first
    const int protects = g_testProtects;
    run(100);
    CHECK(Other::hooked, "the other plugin has hooked the jump");
    const uint64_t head = headOf(0);
    run(600);
    CHECK(g_hooked.load() && g_at == reinterpret_cast<uint64_t>(Other::relay), "this plugin stands in its relay");
    CHECK(headOf(0) == head && leadsTo() == Other::relay, "the jump itself untouched");
    CHECK(slotOf(Other::relay) == wRecord() && g_atOld == reinterpret_cast<uint64_t>(&Other::filter),
          "its relay leads to this plugin's record, and this filter's next is its filter");
    CHECK(g_testProtects == protects + 2, "its relay is read-only: made writable for the one write, and set back");
    CHECK(logged("Other.asi has its filter on SDL_GetGamepadButton"), "the log names the plugin it found");
    CHECK(through(8, true, false, true, false), "a read goes through both filters, once each");
    CHECK(!readButton(8).down && !readButton(1).down && readButton(4).down, "R3 kept, the other's Circle kept, the rest read");
    run(20000);
    CHECK(g_recCount == 1 && Other::hooked && sound("in the other's relay, 20 s on"), "and it stays so");

    // ViceHook hooks a new SDL3.dll, and the other plugin hooks that through the same relay
    sdlLoad(1);
    vhHook();
    run(8000);
    CHECK(Other::hooked && leadsTo() == Other::relay, "the other plugin hooks a new SDL3.dll through its relay");
    CHECK(g_hooked.load() && through(8, true, false, true, false), "and this plugin is in that line too");
    CHECK(sound("after the new SDL3.dll"), "sound");

    // this plugin unloaded: the other's relay is its own again
    wUnload();
    CHECK(slotOf(Other::relay) == reinterpret_cast<uint64_t>(&Other::filter),
          "unloaded: the other plugin's relay has its filter back");
    CHECK(through(1, false, false, true, false) && readButton(8).down, "and only its filter is left");
    CHECK(sound("after this plugin's unload"), "sound");
}

// This plugin at ViceHook's hook first, and another plugin that hooks over it later: it stays in the line, behind.
static void otherLater() {
    fresh();
    sdlLoad(0);
    vhHook();
    wLoad();
    run(4000);
    CHECK(g_hooked.load() && g_at == reinterpret_cast<uint64_t>(g_sdls[0].vhRelay), "alone, it stands at ViceHook's hook");
    Other::load(L"C:\\game\\mods\\Other.asi");
    run(600);
    CHECK(Other::hooked && leadsTo() == Other::relay, "another plugin hooks the jump over it");
    run(30000);
    CHECK(g_hooked.load() && g_recCount == 1 && g_at == reinterpret_cast<uint64_t>(g_sdls[0].vhRelay),
          "this plugin does nothing about it");
    CHECK(Other::hooked && leadsTo() == Other::relay, "so the other plugin's jump stays, and nobody hooks again");
    CHECK(through(8, true, false, true, false), "a read goes through both, once each");
    CHECK(sound("hooked over, 30 s on"), "sound");
    // no pad is read: it can't tell hooked over from left out, and moves to the front after ten quiet seconds
    g_pad = false;
    run(9000);
    CHECK(g_recCount == 1, "no read for nine seconds: still where it was");
    run(4000);
    CHECK(g_hooked.load() && g_recCount == 2 && g_at == reinterpret_cast<uint64_t>(Other::relay) &&
          slotOf(g_sdls[0].vhRelay) == reinterpret_cast<uint64_t>(&viceHookDetour),
          "no read for ten seconds: it moves to the front, into the other plugin's relay");
    CHECK(through(8, true, false, true, false) && sound("moved to the front"), "a read still goes through both, once each");
    CHECK(logged("no read has come through this filter for ten seconds"), "and the log says why");
    run(30000);
    CHECK(g_recCount == 2, "there it stays");
    g_pad = true;

    // a new SDL3.dll: both get in again, whoever is first
    for (int first = 0; first < 2; first++) {
        g_order[0] = first ? 2 : 0, g_order[2] = first ? 0 : 2;
        sdlLoad(2 + first);
        vhHook();
        run(12000);
        CHECK(g_hooked.load() && Other::hooked && through(8, true, false, true, false),
              first ? "a new SDL3.dll, the other plugin's turn first: both in"
                    : "a new SDL3.dll, this plugin's turn first: both in");
        CHECK(sound("after a new SDL3.dll"), "sound");
    }

    // the other plugin unloaded while it is over this one: its jump comes off, this one is where it was
    fresh();
    sdlLoad(0);
    vhHook();
    wLoad();
    run(4000);
    Other::load(L"C:\\game\\mods\\Other.asi");
    run(3000);
    Other::unload();
    CHECK(through(8, true, false, false, false), "the other plugin gone: this one is still at ViceHook's hook");
    run(5000);
    CHECK(g_hooked.load() && g_recCount == 1 && sound("after the other plugin's unload"), "and has not moved");
    // this plugin unloaded while the other is over it: the other's reads still reach ViceHook
    Other::load(L"C:\\game\\mods\\Other.asi");
    run(3000);
    CHECK(through(8, true, false, true, false), "over it again");
    wUnload();
    CHECK(through(1, false, false, true, false) && readButton(8).down && !readButton(1).down,
          "this plugin unloaded under the other: the other's reads still reach ViceHook");
    run(5000);
    CHECK(sound("after this plugin's unload"), "sound");
}

// The plugin this one stands in front of leaves: unloaded, or loaded again as a new module with a new relay.
static void otherLeaves() {
    fresh();
    sdlLoad(0);
    vhHook();
    Other::load(L"C:\\game\\mods\\Other.asi");
    wLoad();
    g_order[0] = 2, g_order[2] = 0;
    run(2000);
    CHECK(g_at == reinterpret_cast<uint64_t>(Other::relay), "in the other plugin's relay");
    // unloaded: its jump comes off, the jump is ViceHook's own again
    Other::unload();
    CHECK(through(8, false, false, false, false), "the other plugin unloaded: nothing in the line for now");
    run(6000);
    CHECK(g_hooked.load() && g_at == reinterpret_cast<uint64_t>(g_sdls[0].vhRelay) &&
          through(8, true, false, false, false), "this plugin stands at ViceHook's hook itself then");
    CHECK(logged("what came after this filter in the line is gone"), "and says why it moved");
    CHECK(sound("after the other plugin left"), "sound");

    // such a plugin loaded again, a new module with a new relay: this one stands in that
    fresh();
    sdlLoad(0);
    vhHook();
    Other::load(L"C:\\game\\mods\\Other.asi");
    wLoad();
    g_order[0] = 2, g_order[2] = 0;
    run(2000);
    Other::unload();
    Other2::load(L"C:\\game\\mods\\Other.asi");
    run(600);
    CHECK(Other2::hooked, "the other plugin loaded again, on the jump with a new relay");
    run(2100);
    CHECK(g_hooked.load() && g_at == reinterpret_cast<uint64_t>(Other2::relay) &&
          through(8, true, false, false, true), "this plugin leaves the old relay and stands in the new one");
    CHECK(sound("after the other plugin's reload"), "sound");
}

// A plugin that stands in another's relay with its bare filter (the old Vice Bike plugin's way), and ViceHook's
// plugin reload with all of them loaded.
static void bareJoiner() {
    static const int orders[6][3] = {{0, 2, 4}, {0, 4, 2}, {2, 0, 4}, {2, 4, 0}, {4, 0, 2}, {4, 2, 0}};
    // it is there first: this plugin stands in front of it
    fresh();
    sdlLoad(0);
    vhHook();
    Other::load(L"C:\\game\\mods\\Other.asi");
    Bare::load(L"C:\\game\\mods\\Bare.asi");
    run(1500);
    CHECK(Other::hooked && Bare::hooked && through(4, false, false, true, false, true),
          "a plugin with its bare filter in the other plugin's relay");
    wLoad();
    run(1500);
    CHECK(g_hooked.load() && through(8, true, false, true, false, true),
          "this plugin stands in front of it: a read goes through all three, once each");
    CHECK(!readButton(8).down && !readButton(3).down && !readButton(1).down && readButton(4).down,
          "and each still keeps its own button from the game");
    CHECK(logged("Bare.asi has its filter on SDL_GetGamepadButton"), "the log names it");
    run(130000);
    CHECK(sound("with the bare filter, two minutes on") && through(8, true, false, true, false, true) &&
          g_recCount == 1, "two minutes on: the same, and nobody has moved");

    // ViceHook's plugin reload, in every order of its plugin list, with the game reading the pad all the while
    int good = 0;
    for (const auto& o : orders) {
        fresh();
        sdlLoad(0);
        vhHook();
        Other::load(L"C:\\game\\mods\\Other.asi");
        Bare::load(L"C:\\game\\mods\\Bare.asi");
        run(1500);
        wLoad();
        run(3000);
        bool ok = through(8, true, false, true, false, true);
        ok = reloadAll(o, 3, "a plugin reload with the bare filter") && ok;
        ok = through(4, false, false, false, false) && ok;  // only ViceHook's hook is left
        // and they come back, as new modules
        for (int k = 0; k < 3; k++) {
            if (o[k] == 0) wLoad();
            if (o[k] == 2) Other::load(L"C:\\game\\mods\\Other.asi");
            if (o[k] == 4) Bare::load(L"C:\\game\\mods\\Bare.asi");
        }
        run(10000);
        ok = sound("after the plugin reload") && g_hooked.load() && Other::hooked && ok;
        ok = readButton(8).w == 1 && readButton(1).other == 1 && ok;
        if (ok) good++;
        else printf("     (order %d %d %d)\n", o[0], o[1], o[2]);
    }
    CHECK(good == 6, "ViceHook's plugin reload with all three loaded: no read goes wrong at any step, in every order, "
                     "and they are back in the line after it");

    // this plugin is there first: the bare one waits (the relay doesn't hold the filter it knows), and nothing breaks
    fresh();
    sdlLoad(0);
    vhHook();
    Other::load(L"C:\\game\\mods\\Other.asi");
    wLoad();
    run(3000);
    Bare::load(L"C:\\game\\mods\\Bare.asi");
    run(20000);
    CHECK(!Bare::hooked && through(8, true, false, true, false, false) && sound("the bare filter second"),
          "this plugin first: the bare one stays out, and the line is as it was");
    static const int all[3] = {4, 2, 0};
    CHECK(reloadAll(all, 3, "a plugin reload, the bare filter out"), "and a plugin reload is sound then too");
}

// Another plugin puts itself both in front of this filter and behind it: the line is a circle. The read is cut
// short in this filter, not left to use up the stack.
static void circle() {
    fresh();
    sdlLoad(0);
    vhHook();
    Other::load(L"C:\\game\\mods\\Other.asi");
    wLoad();
    g_order[0] = 2, g_order[2] = 0;
    g_pad = false;
    run(2000);
    CHECK(g_at == reinterpret_cast<uint64_t>(Other::relay) && through(8, true, false, true, false),
          "in front of the other plugin's filter");
    // (as if the other plugin had put its filter in front again, with what it found there as its next)
    Other::next = reinterpret_cast<SdlButtonFn>(wRecord());
    uint64_t filter = reinterpret_cast<uint64_t>(&Other::filter);
    memcpy(Other::relay + 6, &filter, 8);
    const Read r = readButton(4);
    CHECK(!r.loop && !r.down && r.vh == 0 && r.other == kTooDeep + 1 && g_inside.load() == 0,
          "the circle is cut after 64 turns, in this filter: the read comes back");
    CHECK(g_circle.load(), "and it is noted");
    const uint64_t record = wRecord();
    run(30000);
    CHECK(logged("a circle through this filter"), "the log says so, and what to do");
    CHECK(wRecord() == record && g_recCount == 1, "this filter stays exactly where it is");
    const Read again = readButton(4);
    CHECK(!again.loop && g_inside.load() == 0, "and every later read comes back too");
    wUnload();
    const Read after = readButton(4);
    CHECK(!after.loop && !after.dead && after.w == 0 && after.other == 1 && !after.down,
          "unloaded: its record says 'not pressed' and returns, so the other plugin doesn't call itself for ever");
}

// A plugin that sets its relay back each time this filter stands in it: left alone after three tries.
static void setBack() {
    fresh();
    sdlLoad(0);
    vhHook();
    Other::load(L"C:\\game\\mods\\Other.asi");
    wLoad();
    g_order[0] = 2, g_order[2] = 0;
    run(2000);
    CHECK(g_at == reinterpret_cast<uint64_t>(Other::relay), "in the other plugin's relay");
    int joins = 1;
    for (int i = 0; i < 6; i++) {
        relayTo(Other::relay, reinterpret_cast<void*>(&Other::filter));  // (it writes its relay anew)
        run(4000);
        if (g_hooked.load()) joins++;
    }
    CHECK(joins == 3 && !g_hooked.load() && g_recCount == 3, "set back each time: three tries, then it is left alone");
    CHECK(logged("sets it back each time") && sound("set back"), "said in the log, and the line is sound");
    CHECK(g_events.back().find("\"hooked\":false") != std::string::npos, "and the Lua mod knows");
    run(120000);
    CHECK(g_recCount == 3, "and it stays left alone");
    // the line changes: a new SDL3.dll, hooked by ViceHook and by the other plugin through the same relay
    sdlLoad(1);
    vhHook();
    run(8000);
    CHECK(!g_hooked.load(), "the same relay with the same filter in it: still left alone");
    Other::unload();
    run(6000);
    CHECK(g_hooked.load() && through(8, true, false, false, false), "the other plugin gone: in line at ViceHook's hook");
    // a relay set back once in a while is stood in again each time
    fresh();
    sdlLoad(0);
    vhHook();
    Other::load(L"C:\\game\\mods\\Other.asi");
    wLoad();
    g_order[0] = 2, g_order[2] = 0;
    run(2000);
    bool ok = true;
    for (int i = 0; i < 6; i++) {
        run(70000);
        relayTo(Other::relay, reinterpret_cast<void*>(&Other::filter));
        run(4000);
        ok = ok && g_hooked.load() && through(8, true, false, true, false);
    }
    CHECK(ok && g_recCount == 7, "set back once in a while (more than a minute apart): it stands in again each time");
}

// What it doesn't know it leaves alone.
static void unknown() {
    fresh();
    sdlLoad(0);
    static const uint8_t stub[6] = {0xB8, 0x01, 0x00, 0x00, 0x00, 0xC3};  // somebody's hook that isn't a relay
    memcpy(g_page + 0x900, stub, 6);
    jumpTo(g_sdls[0].fn, g_page + 0x900);
    wLoad();
    const uint64_t head = headOf(0);
    run(10000);
    CHECK(!g_hooked.load() && headOf(0) == head, "a jump that leads to no relay is left alone");
    CHECK(logged("in a way this plugin doesn't know"), "and the log says so");
    run(125000);
    CHECK(logged("has no hook this plugin can join") && g_events.back().find("\"hooked\":false") != std::string::npos,
          "after two minutes it says so, and tells the Lua mod");
    const size_t events = g_events.size();
    run(60000);
    CHECK(g_events.size() == events && !g_hooked.load(), "and says no more about it");
    vhHook();
    run(6000);
    CHECK(g_hooked.load() && through(8, true, false, false, false),
          "it goes on looking: when ViceHook's hook is there after all, it stands in line");

    // a relay that leads nowhere
    fresh();
    g_pad = false;  // (a read through it would be the game's end, with or without this plugin)
    sdlLoad(0);
    relayTo(g_page + 0xA00, reinterpret_cast<void*>(&Other::filter));  // (a plugin that is gone)
    jumpTo(g_sdls[0].fn, g_page + 0xA00);
    wLoad();
    run(10000);
    CHECK(!g_hooked.load() && slotOf(g_page + 0xA00) == reinterpret_cast<uint64_t>(&Other::filter),
          "a relay whose plugin is gone isn't joined");

    // a relay whose address lies across two cache lines: it can't be changed in one go
    fresh();
    sdlLoad(0);
    Other::load(L"C:\\game\\mods\\Other.asi");
    uint8_t* split = g_page + 0x9B5;
    relayTo(split, reinterpret_cast<void*>(&Other::filter));
    Other::next = reinterpret_cast<SdlButtonFn>(&viceHookDetour);
    jumpTo(g_sdls[0].fn, split);
    wLoad();
    g_order[0] = 0, g_order[2] = 9;  // (the other plugin's own script stays out of this one)
    run(10000);
    CHECK(!g_hooked.load() && slotOf(split) == reinterpret_cast<uint64_t>(&Other::filter),
          "a relay whose address lies across two cache lines is left alone");

    // SDL3.dll without the function
    fresh();
    sdlLoad(0);
    g_testButtonFn = nullptr;
    wLoad();
    run(1000);
    CHECK(logged("SDL3.dll has no SDL_GetGamepadButton") && g_events.back().find("\"hooked\":false") != std::string::npos,
          "no SDL_GetGamepadButton: said, and the Lua mod told");
}

// Two plugins of this kind and one that hooks over everything: every order of arriving.
static void threeWay() {
    static const int orders[6][3] = {{0, 1, 2}, {0, 2, 1}, {1, 0, 2}, {1, 2, 0}, {2, 0, 1}, {2, 1, 0}};
    int good = 0;
    for (const auto& o : orders) {
        for (int gap = 0; gap < 3; gap++) {  // all at once, a second apart, five seconds apart
            fresh();
            sdlLoad(0);
            vhHook();
            for (int k = 0; k < 3; k++) {
                if (o[k] == 0) wLoad();
                if (o[k] == 1) twinLoad();
                if (o[k] == 2) Other::load(L"C:\\game\\mods\\Other.asi");
                run(gap == 0 ? 0 : gap == 1 ? 1000 : 5000);
            }
            run(15000);
            bool ok = sound("three plugins") && through(8, true, true, true, false);
            // a new SDL3.dll, then each of them unloaded in turn
            sdlLoad(1);
            vhHook();
            run(15000);
            ok = ok && sound("three plugins, a new SDL3.dll") && through(8, true, true, true, false);
            for (int k = 0; k < 3; k++) {
                if (o[k] == 0) wUnload();
                if (o[k] == 1) twinUnload();
                if (o[k] == 2) Other::unload();
                ok = ok && sound("three plugins, one unloaded");
                run(15000);
                ok = ok && sound("three plugins, one unloaded, 15 s on");
                const Read r = readButton(4);
                ok = ok && r.w == (g_wLoaded ? 1 : 0) && r.twin == (g_twinLoaded ? 1 : 0) &&
                     r.other == (Other::loaded ? 1 : 0);
            }
            if (ok) good++;
            else printf("     (order %d %d %d, gap %d)\n", o[0], o[1], o[2], gap);
        }
    }
    CHECK(good == 18, "this plugin, its twin and a plugin that hooks over everything: all in the line once each, "
                      "in every order of arriving and leaving");
}

// A new place takes a new record, and there are only so many: after that the plugin stays out, and says so.
static void records() {
    fresh();
    sdlLoad(0);
    vhHook();
    wLoad();
    run(4000);
    std::vector<uint64_t> left;
    bool ok = g_hooked.load();
    for (int i = 0; i < 255 && ok; i++) {  // (SDL3.dll loaded afresh each time: the plugin stands at the new hook)
        left.push_back(wRecord());
        sdlLoad(i & 1 ? 0 : 1);
        vhHook();
        run(6000);
        ok = g_hooked.load() && wRecord() != left.back() && sound("moved");
    }
    CHECK(ok && g_recCount == 256, "255 moves: a new record each time, in line after every one");
    bool pass = true;
    for (uint64_t record : left) {
        g_vhCalls = 0;
        const uint32_t reads = g_reads[8].load();
        pass = pass && reinterpret_cast<bool (*)(void*, int)>(record)(nullptr, 8) && g_vhCalls == 1 &&
               g_reads[8].load() == reads;
    }
    CHECK(pass, "every record it left passes straight on to ViceHook's hook");
    sdlLoad(1);
    vhHook();
    run(6000);
    CHECK(!g_hooked.load() && logged("no memory for a place in the line") && sound("out of records"),
          "no record left: it stays out, says so, and nothing breaks");
    CHECK(g_events.back().find("\"hooked\":false") != std::string::npos, "and the Lua mod is told");
}

// Things happening in any order: the line is never a circle and never leads into a plugin that is gone, and when
// things have been quiet for a while everybody is in the line, and nobody moves any more. ROUGH: what ViceHook
// doesn't do is done too (one plugin unloaded on its own, SDL3.dll loaded again where it was before, the hook taken
// off and put on again).
static void tell(const char* what) {
    const Read read = readButton(4);
    auto where = [](bool loaded, uint64_t at, bool live) {
        static char text[4][40];
        static int n;
        char* t = text[n++ & 3];
        if (!loaded) snprintf(t, 40, "unloaded");
        else if (!live) snprintf(t, 40, "out");
        else if (g_cur >= 0 && at == reinterpret_cast<uint64_t>(g_sdls[g_cur].vhRelay)) snprintf(t, 40, "at ViceHook");
        else if (at == reinterpret_cast<uint64_t>(Other::relay)) snprintf(t, 40, "in other's");
        else if (at == reinterpret_cast<uint64_t>(Other2::relay)) snprintf(t, 40, "in other2's");
        else snprintf(t, 40, "in an old relay");
        return t;
    };
    printf("%-22s this %s, twin %s, other %d/%d, other2 %d/%d, bare %d/%d | a read: this %d twin %d other %d other2 "
           "%d bare %d ViceHook %d\n", what, where(g_wLoaded, ::g_at, ::g_live != nullptr),
           where(g_twinLoaded, twin::g_at, twin::g_live != nullptr), Other::hooked, Other::loaded, Other2::hooked,
           Other2::loaded, Bare::hooked, Bare::loaded, read.w, read.twin, read.other, read.other2, read.bare, read.vh);
}
static void anyOrder(unsigned seed, int runs, bool rough, int show = -1) {
    std::mt19937 rng(seed);
    auto pick = [&](int n) { return static_cast<int>(rng() % static_cast<unsigned>(n)); };
    int bad = 0, notIn = 0, moving = 0;
    g_quiet = true;
    for (int r = 0; r < runs && bad < 5; r++) {
        fresh();
        g_pad = pick(4) != 0;  // (one game in four has no pad connected: nothing is read between the checks)
        std::string story = g_pad ? "" : "(no pad) ";
        int sdls = 0;  // how many times SDL3.dll has been loaded
        for (int e = 0; e < 40; e++) {
            char what[80] = "";
            switch (pick(rough ? 16 : 15)) {
                case 0: case 1: case 2: {
                    const int ms = 100 * (1 + pick(40));
                    run(static_cast<ULONGLONG>(ms));
                    snprintf(what, sizeof(what), "%d ms. ", ms);
                    break;
                }
                case 3:  // the runner loads SDL3.dll (again), and ViceHook hooks it, now or at its next look
                    if (rough) {
                        sdlLoad(g_cur == 0 ? 1 : 0);  // (where it was the time before last)
                    } else {
                        if (sdls >= 6) break;
                        sdlLoad(2 + sdls);            // (always somewhere new)
                    }
                    sdls++;
                    if (pick(4)) vhHook();
                    snprintf(what, sizeof(what), "SDL %d%s. ", g_cur, hookOn() ? " hooked" : "");
                    break;
                case 4:
                    if (g_cur >= 0 && !hookOn()) vhHook(), snprintf(what, sizeof(what), "ViceHook hooks. ");
                    break;
                case 5:
                    if (!g_wLoaded) wLoad(), snprintf(what, sizeof(what), "this loads. ");
                    break;
                case 6:  // (rough only: ViceHook unloads its plugins all together)
                    if (rough && g_wLoaded && !pick(3)) wUnload(), snprintf(what, sizeof(what), "this unloads. ");
                    break;
                case 7:
                    if (!g_twinLoaded) twinLoad(), snprintf(what, sizeof(what), "twin loads. ");
                    break;
                case 8:  // (rough only)
                    if (rough && g_twinLoaded && !pick(3)) twinUnload(), snprintf(what, sizeof(what), "twin unloads. ");
                    break;
                case 9:  // (one of these at a time: two of them call each other for ever, whoever else is there)
                    if (!Other::loaded && !Other2::loaded) {
                        const bool ok = pick(2) ? Other::load(L"C:\\game\\mods\\Other.asi")
                                                : Other2::load(L"C:\\game\\mods\\Other.asi");
                        if (ok) snprintf(what, sizeof(what), "%s loads. ", Other::loaded ? "other" : "other2");
                    }
                    break;
                case 10:  // (rough only; and the bare one is only ever unloaded with the rest)
                    if (rough && (Other::loaded || Other2::loaded) && !Bare::loaded && !pick(3)) {
                        Other::unload(), Other2::unload();
                        snprintf(what, sizeof(what), "other unloads. ");
                    }
                    break;
                case 11: {
                    int a = pick(5), b = pick(5);
                    std::swap(g_order[a], g_order[b]);
                    snprintf(what, sizeof(what), "order %d%d%d%d%d. ", g_order[0], g_order[1], g_order[2], g_order[3],
                             g_order[4]);
                    break;
                }
                case 12:
                    if (!Bare::loaded) Bare::load(L"C:\\game\\mods\\Bare.asi"), snprintf(what, sizeof(what), "bare loads. ");
                    break;
                case 13: case 14: {  // ViceHook's plugin reload: every handler, then every module gone, then loaded anew
                    if (pick(3)) break;
                    int who[5] = {0, 1, 2, 3, 4};
                    std::shuffle(who, who + 5, rng);
                    const bool was[5] = {g_wLoaded, g_twinLoaded, Other::loaded, Other2::loaded, Bare::loaded};
                    if (!reloadAll(who, 5, "any order, a plugin reload")) {
                        printf("     run %d of seed %u: %s(the reload)\n", r, seed, story.c_str());
                        bad++;
                        e = 99;
                        break;
                    }
                    for (int i : who) {
                        if (!was[i] || !pick(4)) continue;  // (one in four isn't there any more)
                        if (i == 0) wLoad();
                        if (i == 1) twinLoad();
                        if (i == 2) Other::load(L"C:\\game\\mods\\Other.asi");
                        if (i == 3) Other2::load(L"C:\\game\\mods\\Other.asi");
                        if (i == 4) Bare::load(L"C:\\game\\mods\\Bare.asi");
                    }
                    snprintf(what, sizeof(what), "reload %d%d%d%d%d. ", who[0], who[1], who[2], who[3], who[4]);
                    break;
                }
                case 15:  // (rough only) ViceHook's hook off, or on again in the same place
                    if (g_cur < 0) break;
                    if (hookOn() && pick(2)) vhOff(), snprintf(what, sizeof(what), "ViceHook's hook off. ");
                    else vhHook(), snprintf(what, sizeof(what), "ViceHook hooks again. ");
                    break;
            }
            if (e >= 99) break;
            story += what;
            if (r == show) tell(what);
            if (!sound("any order")) {
                printf("     run %d of seed %u: %s\n", r, seed, story.c_str());
                bad++;
                break;
            }
        }
        // quiet for half a minute: with ViceHook's hook on, every plugin that is loaded is in the line
        if (g_cur >= 0 && !hookOn()) vhHook();
        int recs = 0;
        for (int i = 0; i < 30; i++) {
            const size_t lines = g_log.size();
            run(1000);
            if (i == 14) recs = ::g_recCount + twin::g_recCount;
            if (r != show) continue;
            char what[32];
            snprintf(what, sizeof(what), "  quiet %2d s", i + 1);
            tell(what);
            for (size_t l = lines; l < g_log.size(); l++) printf("      %s\n", g_log[l].c_str());
        }
        if (!sound("any order, settled")) {
            printf("     run %d of seed %u, settled: %s\n", r, seed, story.c_str());
            bad++;
            continue;
        }
        if (g_cur < 0) continue;
        const Read read = readButton(4);
        const bool all = read.w == (g_wLoaded ? 1 : 0) && read.twin == (g_twinLoaded ? 1 : 0) &&
                         read.other == (Other::loaded ? 1 : 0) && read.other2 == (Other2::loaded ? 1 : 0) &&
                         (!Bare::hooked || read.bare == 1);
        if (!all) {
            if (notIn < 5)
                printf("     not all in the line (this %d/%d, twin %d/%d, other %d/%d, other2 %d/%d, bare %d/%d), run "
                       "%d of seed %u: %s\n", read.w, g_wLoaded, read.twin, g_twinLoaded, read.other, Other::loaded,
                       read.other2, Other2::loaded, read.bare, Bare::hooked, r, seed, story.c_str());
            notIn++;
        }
        if (::g_recCount + twin::g_recCount != recs) {
            if (moving < 5) printf("     still moving after 15 quiet seconds, run %d of seed %u: %s\n", r, seed, story.c_str());
            moving++;
        }
    }
    g_quiet = false;
    char what[200];
    snprintf(what, sizeof(what), "%d random runs (seed %u%s): no read ever goes in a circle or into a plugin that is "
             "gone", runs, seed, rough ? ", rough" : "");
    CHECK(bad == 0, what);
    snprintf(what, sizeof(what), "and after half a quiet minute every loaded plugin is in the line (%d runs weren't)",
             notIn);
    CHECK(notIn == 0, what);
    snprintf(what, sizeof(what), "and nobody moves any more (%d runs did)", moving);
    CHECK(moving == 0, what);
}

// ---- the pause menu and the map: their buttons held back until the mod's picture is off the screen

// (Straight at the filter, with a pad whose buttons the test holds: the line is the other tests' business.)
static uint32_t g_padUp;  // the buttons that are up
static bool heldPad(void*, int button) { return !(g_padUp & (1u << button)); }
static void state(const char* json) { onState("vicewheelie:state", json, nullptr); }
static bool has(const char* text, const char* part) { return strstr(text, part) != nullptr; }
static char g_holdJson[64];
static int g_holds;
static void shown(int on) { onShown("vicewheelie:shown", on ? "{\"on\":1}" : "{\"on\":0}", nullptr); }
static BOOL holdEmit(const char* name, const char* json) {
    if (strcmp(name, "vicewheelie:hold") == 0) g_holds++, snprintf(g_holdJson, sizeof(g_holdJson), "%s", json);
    return TRUE;
}

static void gateTests() {
    fresh();
    wLoad();
    bool (*const button)(void*, int) = ::hkButton;
    g_next.store(heldPad);
    constexpr int kOptions = 6, kShare = 4, kTouch = 20, kCross = 0;
    const EventEmitFn emitWas = pEmit;
    pEmit = holdEmit;
    state("{\"hide\":0}");
    g_padUp = ~0u;
    for (int b : {kOptions, kShare, kTouch}) (void)button(nullptr, b);  // all up, known to the gate

    // nothing of the mod's on screen: the game gets the press at once
    g_padUp &= ~(1u << kOptions);
    CHECK(button(nullptr, kOptions) == true, "no picture up: Options is the game's at once");
    g_padUp |= 1u << kOptions;
    CHECK(button(nullptr, kOptions) == false, "and its release");

    // the mod has its panel up: the press is held back until the mod says the picture is gone
    shown(1);
    g_padUp &= ~(1u << kOptions);
    CHECK(button(nullptr, kOptions) == false, "a picture up: Options is held back from the game");
    CHECK(button(nullptr, kCross) == false, "(other buttons read as they are: Cross up)");
    gateTick();
    CHECK(g_holds == 1 && has(g_holdJson, "\"buttons\":64"), "the mod is told a press is held back");
    g_testNow += 20;
    shown(1);  // the mod's frame before it saw the press
    CHECK(button(nullptr, kOptions) == false, "still held back a frame later");
    g_testNow += 20;
    shown(0);  // the mod's picture is gone
    CHECK(button(nullptr, kOptions) == true, "the picture gone: the game gets the press");
    g_testNow += 200;
    CHECK(button(nullptr, kOptions) == true, "for as long as it is down");
    shown(1);  // (a picture again while the button is still down: no matter)
    CHECK(button(nullptr, kOptions) == true, "a button the game has is never taken away again");
    g_padUp |= 1u << kOptions;
    CHECK(button(nullptr, kOptions) == false, "and the game sees it let go");
    gateTick();
    CHECK(g_holds == 1, "told once for the one press");

    // a short tap, let go while it was held back: the game still gets a press of a tenth of a second
    shown(1);
    g_padUp &= ~(1u << kShare);
    CHECK(button(nullptr, kShare) == false, "Share (the map) is held back the same way");
    g_testNow += 15;
    g_padUp |= 1u << kShare;  // let go already
    CHECK(button(nullptr, kShare) == false, "let go while held back: nothing yet");
    g_testNow += 15;
    shown(0);
    CHECK(button(nullptr, kShare) == true, "the picture gone: the tap reaches the game");
    g_testNow += 60;
    CHECK(button(nullptr, kShare) == true, "it lasts long enough for the game to see");
    g_testNow += 50;
    CHECK(button(nullptr, kShare) == false, "and ends");
    CHECK(button(nullptr, kShare) == false, "once");

    // the mod doesn't answer (its frames stopped, or it is an older mod): never longer than a quarter of a second
    shown(1);
    g_padUp &= ~(1u << kTouch);
    CHECK(button(nullptr, kTouch) == false, "the touchpad is held back too");
    for (int i = 0; i < 12; i++) {
        g_testNow += 20;
        shown(1);
        CHECK(button(nullptr, kTouch) == false, "held back while the mod keeps its picture up");
    }
    g_testNow += 20;
    shown(1);
    CHECK(button(nullptr, kTouch) == true, "after a quarter of a second the game gets it anyway");
    g_padUp |= 1u << kTouch;
    CHECK(button(nullptr, kTouch) == false, "and its release");

    // the mod stopped talking with a picture up (the scripts held already): not held back
    shown(1);
    g_testNow += 401;
    g_padUp &= ~(1u << kOptions);
    CHECK(button(nullptr, kOptions) == true, "the mod silent for 0.4 s: Options is the game's at once");
    g_padUp |= 1u << kOptions;
    (void)button(nullptr, kOptions);

    // the press that closed the pause menu, still down when the mod draws again: it stays the game's
    g_padUp &= ~(1u << kOptions);
    CHECK(button(nullptr, kOptions) == true, "Options closes the pause menu (no picture up)");
    shown(1);
    for (int i = 0; i < 20; i++) {
        g_testNow += 20;
        shown(1);
        if (!button(nullptr, kOptions)) {
            CHECK(false, "a held button was taken from the game when the picture came back");
            break;
        }
    }
    CHECK(button(nullptr, kOptions) == true, "it stays down for the game until it is let go");
    g_padUp |= 1u << kOptions;
    CHECK(button(nullptr, kOptions) == false, "let go");
    g_padUp &= ~(1u << kOptions);
    CHECK(button(nullptr, kOptions) == false, "and the next press is held back again");
    shown(0);
    CHECK(button(nullptr, kOptions) == true, "until the picture is gone");
    g_padUp |= 1u << kOptions;
    (void)button(nullptr, kOptions);

    // a button the mod hides is hidden first; the others are never held back
    shown(1);
    state("{\"hide\":2}");
    g_padUp = 0;
    CHECK(button(nullptr, 1) == false && button(nullptr, kCross) == true && button(nullptr, 9) == true,
          "Circle hidden as before; Cross and L1 pass with a picture up");
    state("{\"hide\":0}");
    shown(0);
    for (int b : {kOptions, kShare, kTouch}) (void)button(nullptr, b);
    g_padUp = ~0u;
    for (int b : {kOptions, kShare, kTouch}) (void)button(nullptr, b);
    g_padUp = 0;
    pEmit = emitWas;
    fresh();
    FRESH(main_);
}

int main(int argc, char** argv) {
    g_page = pageNear(reinterpret_cast<void*>(&viceHookDetour));
    if (!g_page) return printf("FAIL no memory near the code\n"), 1;
    for (int i = 0; i < 8; i++)
        g_sdls[i] = {g_page + 0x100 * i + 0x40, g_page + 0x100 * i + 0x86,
                     reinterpret_cast<HMODULE>(uintptr_t(0x10000 * (i + 1)))};
    range(reinterpret_cast<void*>(&viceHookDetour), g_testViceHook, false, L"C:\\game\\mods\\ViceHook.dll");

    if (argc > 3) {  // hook_test <runs> <seed> <run> [rough]: that one run of that seed, told step by step
        anyOrder(static_cast<unsigned>(atoi(argv[2])), atoi(argv[1]), argc > 4, atoi(argv[3]));
    } else {
        alone();
        otherFirst();
        otherLater();
        otherLeaves();
        bareJoiner();
        circle();
        setBack();
        unknown();
        threeWay();
        records();
        gateTests();
        const int runs = argc > 1 ? atoi(argv[1]) : 3000;
        for (unsigned seed = 1; seed <= 3; seed++) anyOrder(seed, runs, false);
        for (unsigned seed = 4; seed <= 6; seed++) anyOrder(seed, runs, true);
    }
    printf("%s: %d checks, %d failed\n", g_failed ? "FAIL" : "PASS", g_checks, g_failed);
    return g_failed ? 1 : 0;
}
