// Tests ViceBike.cpp's SDL_GetGamepadButton hook on Linux, on real machine code: a stand-in for SDL's function is
// a 5-byte jump (E9 rel32) to a stand-in for ViceHook's detour, as MinHook leaves it, and the test calls through it.
//   g++ -std=c++17 -I plugin/test plugin/test/hook_test.cpp -o build/hook_test && build/hook_test
#include <cwchar>
#include <cstdio>
#include "../ViceBike.cpp"

HMODULE g_testSdl;
void* g_testButtonFn;
ULONGLONG g_testNow = 1000000;
HMODULE g_testViceShift;

static int g_viceHookCalls;
static bool viceHookDetour(void*, int button) {  // ViceHook's detour: every button reads pressed
    g_viceHookCalls++;
    return button >= 0;
}
static bool otherDetour(void*, int) { return true; }
static int g_vsCalls;
static bool vsFilter(void* pad, int button) {  // ViceShift.asi's filter: keeps Circle (1) from the game
    g_vsCalls++;
    const bool down = viceHookDetour(pad, button);
    return button == 1 ? false : down;
}

static int g_failed;
#define CHECK(c, what)                                                    \
    do {                                                                  \
        if (c) printf("pass %s\n", what);                                 \
        else printf("FAIL %s (line %d)\n", what, __LINE__), g_failed++;  \
    } while (0)

// An executable page within 2 GB of the test's code, holding SDL's stand-in at an 8-byte aligned address.
static uint8_t* sdlNear(void* code) {
    const uintptr_t base = reinterpret_cast<uintptr_t>(code) & ~uintptr_t(0xFFFF);
    for (uintptr_t i = 64; i < 0x7000; i++) {
        void* p = VirtualAlloc(reinterpret_cast<void*>(base + i * 0x10000), 4096, MEM_RESERVE | MEM_COMMIT,
                               PAGE_EXECUTE_READWRITE);
        if (p) return static_cast<uint8_t*>(p);
    }
    return nullptr;
}

static void jumpTo(uint8_t* at, void* to) {  // E9 rel32, then the rest of a function's first 8 bytes
    const int32_t rel = static_cast<int32_t>(reinterpret_cast<uint8_t*>(to) - (at + 5));
    at[0] = 0xE9;
    memcpy(at + 1, &rel, 4);
    at[5] = 0xCC, at[6] = 0xCC, at[7] = 0xCC;
}

static void state(const char* json) { onState("vicebike:state", json, nullptr); }

int main() {
    uint8_t* page = sdlNear(reinterpret_cast<void*>(&viceHookDetour));
    if (!page) return printf("FAIL no memory near the code\n"), 1;
    uint8_t* sdl = page + 64;
    auto button = reinterpret_cast<bool (*)(void*, int)>(sdl);
    g_testSdl = reinterpret_cast<HMODULE>(0x1234);
    g_testButtonFn = sdl;

    // SDL3.dll not hooked by ViceHook yet: the plugin waits
    memcpy(sdl, "\x48\x89\x5C\x24\x08\x57\x48\x83", 8);  // an ordinary function start
    CHECK(tryHook() == HOOK_WAIT, "waits while ViceHook hasn't hooked SDL_GetGamepadButton");
    g_testSdl = nullptr;
    CHECK(tryHook() == HOOK_WAIT, "waits while SDL3.dll isn't loaded");
    g_testSdl = reinterpret_cast<HMODULE>(0x1234);

    // ViceHook's hook: the jump to its detour
    jumpTo(sdl, reinterpret_cast<void*>(&viceHookDetour));
    CHECK(button(nullptr, 1) == true, "before: ViceHook's detour answers through the jump");
    CHECK(tryHook() == HOOK_DONE, "hooks over ViceHook's jump");
    CHECK(g_hooked.load(), "says it's hooked");
    CHECK(sdl[0] == 0xE9 && memcmp(sdl + 5, "\xCC\xCC\xCC", 3) == 0, "still a 5-byte jump; the bytes after it kept");

    g_viceHookCalls = 0;
    CHECK(button(nullptr, 1) == true && g_viceHookCalls == 1, "nothing hidden yet: ViceHook still sees and answers");
    state("{\"cap\":12.5,\"hide\":6}");
    g_viceHookCalls = 0;
    CHECK(button(nullptr, 1) == false, "Circle (bit 1) hidden from the game");
    CHECK(button(nullptr, 2) == false, "Square (bit 2) hidden from the game");
    CHECK(button(nullptr, 0) == true, "Cross still reaches the game");
    CHECK(g_viceHookCalls == 3, "ViceHook's detour still ran for each read");
    CHECK(g_kept[1].load() == 1 && g_kept[2].load() == 1 && g_kept[0].load() == 0, "the kept presses are counted");
    CHECK(g_reads[0].load() >= 1 && g_reads[1].load() >= 2, "the reads are counted");
    g_testNow += 399;
    CHECK(button(nullptr, 1) == false, "still hidden 0.4 s after the last state");
    g_testNow += 2;
    CHECK(button(nullptr, 1) == true, "back to the game once the states stop");
    state("{\"cap\":0,\"hide\":0}");
    CHECK(button(nullptr, 1) == true, "manual off: nothing hidden");

    state("{\"cap\":-3,\"hide\":-1}");
    CHECK(g_hide.load() == 0u, "bad values are ignored");
    state("{\"hide\":\"x\"}");
    CHECK(g_hide.load() == 0u, "text where a number should be is ignored");
    state("{\"cap\":1e9,\"hide\":2}");
    CHECK(g_hide.load() == 2u, "a cap in the message is ignored");
    state("garbage");
    CHECK(g_hide.load() == 0u, "not JSON: nothing hidden");

    CHECK(stillHooked(), "its jump is still there");
    // ViceHook hooks again (SDL3.dll reloaded, or its hook taken off and put back): the jump isn't ours
    jumpTo(sdl, reinterpret_cast<void*>(&otherDetour));
    CHECK(!stillHooked(), "sees that the jump changed");
    g_hooked.store(false);
    CHECK(tryHook() == HOOK_DONE, "hooks the new jump");
    state("{\"cap\":0,\"hide\":4}");
    CHECK(button(nullptr, 2) == false && button(nullptr, 3) == true, "and filters through it");
    g_testSdl = reinterpret_cast<HMODULE>(0x5678);
    CHECK(!stillHooked(), "a different SDL3.dll handle: not ours any more");
    g_testSdl = reinterpret_cast<HMODULE>(0x1234);

    // unhook puts ViceHook's jump back
    uint64_t before;
    memcpy(&before, sdl, 8);
    unhook();
    uint64_t after;
    memcpy(&after, sdl, 8);
    CHECK(!g_hooked.load(), "unhooked");
    CHECK(after != before && sdl[0] == 0xE9, "the jump goes back to ViceHook's detour");
    CHECK(button(nullptr, 2) == true, "nothing filtered after unhooking");
    unhook();
    CHECK(true, "a second unhook is harmless");

    // unhook leaves a jump alone that isn't ours
    CHECK(tryHook() == HOOK_DONE, "hooked again");
    jumpTo(sdl, reinterpret_cast<void*>(&viceHookDetour));
    memcpy(&before, sdl, 8);
    unhook();
    memcpy(&after, sdl, 8);
    CHECK(after == before, "someone else's jump is left as it is");

    CHECK(g_relay != nullptr, "one relay page, used again: no new page per hook");

    // ViceShift.asi loaded too: never a hook over a jump, so the two filters can't call each other
    unhook();
    jumpTo(sdl, reinterpret_cast<void*>(&viceHookDetour));
    g_testViceShift = reinterpret_cast<HMODULE>(0x9999);
    memcpy(&before, sdl, 8);
    CHECK(tryHook() == HOOK_WAIT, "with ViceShift.asi loaded and its filter not on the jump yet, it waits");
    memcpy(&after, sdl, 8);
    CHECK(after == before, "and the jump is left as it was");

    // ViceShift.asi's filter on the jump, through its relay: this plugin joins it in the relay
    uint8_t* vsRelay = page + 512;
    vsRelay[0] = 0xFF, vsRelay[1] = 0x25, memset(vsRelay + 2, 0, 4);
    const uint64_t vsAbs = reinterpret_cast<uint64_t>(&vsFilter);
    memcpy(vsRelay + 6, &vsAbs, 8);
    jumpTo(sdl, vsRelay);
    memcpy(&before, sdl, 8);
    CHECK(tryHook() == HOOK_DONE, "joins ViceShift.asi's relay");
    memcpy(&after, sdl, 8);
    CHECK(after == before, "the jump itself untouched");
    state("{\"hide\":256}");  // R3
    g_vsCalls = 0;
    CHECK(button(nullptr, 8) == false, "R3 kept from the game");
    CHECK(button(nullptr, 1) == false, "ViceShift.asi still keeps its Circle");
    CHECK(button(nullptr, 3) == true, "the rest read as they are");
    CHECK(g_vsCalls == 3, "every read went through ViceShift.asi's filter too, once");
    CHECK(stillHooked(), "still in");
    jumpTo(sdl, vsRelay);  // ViceShift.asi hooking again, through the same relay
    CHECK(stillHooked(), "still in after ViceShift.asi hooks again");
    unhook();
    uint64_t back;
    memcpy(&back, vsRelay + 6, 8);
    CHECK(back == vsAbs, "unhook gives ViceShift.asi its relay back");
    CHECK(button(nullptr, 8) == true && button(nullptr, 1) == false, "and only its filter is left");
    g_testViceShift = nullptr;
    printf("%s: %d failed\n", g_failed ? "FAIL" : "PASS", g_failed);
    return g_failed ? 1 : 0;
}
