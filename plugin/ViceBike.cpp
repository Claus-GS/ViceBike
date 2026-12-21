// ViceBike.asi: the native half of the Vice Bike mod for GTA VI, for ViceHook 0.24.0 or newer.
// https://github.com/Claus-GS/ViceBike (MIT licence). Vice Bike's own: it needs nothing of Vice Shift's. It began as
// a copy of Vice Shift's plugin (the same author, MIT), with its own names on the event bus.
//
// The Lua mod (scripts\vice-bike\main.lua) decides everything. This plugin does the one thing a Lua mod can't:
// it keeps the mod's buttons (the hop, the menu's while it is open) from the game while they are the mod's, so
// they don't do their usual job too. (Up to 0.8.0 it also set a speed cap for the mod's gears: gone with them.) It filters what the game reads from SDL_GetGamepadButton. The filter
// The filter sits after ViceHook's own hook there, so ViceHook (and the Lua mod) still see the buttons.
//
// Messages on ViceHook's event bus:
//   Lua -> plugin  "vicebike:state"  {"hide": SDL_GamepadButton bits}, a few times a second and on every change.
//                                        When they stop (the game paused, the mod off or failed), the buttons come
//                                        back after 0.4 s. (A "cap" in it is ignored.)
//   Lua -> plugin  "vicebike:hello"  {} : asks for the next message.
//   plugin -> Lua  "vicebike:plugin" {"version": 2, "build": "1.3.0", "hooked": bool}
#define PSAPI_VERSION 2
#include <windows.h>
#ifdef _WIN32
#include <psapi.h>  // K32EnumProcessModules (in KERNEL32.dll; PSAPI_VERSION 2)
#endif

#include <atomic>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "version.h"

namespace {

#pragma pack(push, 1)
struct Ent {  // a script entity: two 8-byte cells in GTA VI
    uint64_t a, b;
    bool valid() const { return a || b; }
    bool operator==(const Ent& o) const { return a == o.a && b == o.b; }
    bool operator!=(const Ent& o) const { return !(*this == o); }
};
#pragma pack(pop)
static_assert(sizeof(Ent) == 16, "a script entity is 16 bytes");

using ScriptRegisterFn = void (*)(HMODULE, void (*)());
using ScriptUnregisterFn = void (*)(HMODULE);
using ScriptWaitFn = void (*)(DWORD);
using NativeInitFn = void (*)(uint64_t);
using NativePushFn = void (*)(uint64_t);
using NativeCallFn = uint64_t* (*)();
using EventHandler = void (*)(const char*, const char*, void*);
using EventSubscribeFn = int (*)(HMODULE, const char*, EventHandler, void*);
using EventEmitFn = BOOL (*)(const char*, const char*);
using LogLineFn = void (*)(const char*);
using UnloadHandlerRegisterFn = void (*)(HMODULE, void (*)());
using HookVersionFn = uint32_t (*)();

ScriptRegisterFn pScriptRegister;
ScriptUnregisterFn pScriptUnregister;
ScriptWaitFn pWait;
NativeInitFn pInit;
NativePushFn pPush;
NativeCallFn pCall;
EventSubscribeFn pSubscribe;
EventEmitFn pEmit;
LogLineFn pLog;
UnloadHandlerRegisterFn pUnloadHandlerRegister;
HookVersionFn pHookVersion;

HMODULE g_module;
constexpr int kProtocol = 2;                 // the version in "vicebike:plugin"

void log(const char* fmt, ...) {
    if (!pLog) return;
    char line[512] = "ViceBike.asi: ";
    const size_t n = strlen(line);
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(line + n, sizeof(line) - n, fmt, ap);
    va_end(ap);
    pLog(line);
}

// ---- what the Lua mod asked for. Written on the script thread, read by the game's input threads too.

std::atomic<uint32_t> g_hide{0};        // SDL_GamepadButton bits
std::atomic<ULONGLONG> g_stateAt{0};    // when the mod last said so (GetTickCount64)

// ---- keeping buttons from the game: SDL_GetGamepadButton
//
// ViceHook hooks SDL_GetGamepadButton with MinHook, which puts a 5-byte jump (E9 rel32) at its start. This plugin
// points that jump at a small relay of its own, which jumps to hkButton, and hkButton calls where the jump went
// before (ViceHook's detour). The change is one atomic 8-byte compare-and-swap, so a thread running through the jump
// at that moment sees either the old target or the new one. Every two seconds the plugin looks again: if ViceHook
// hooked a new SDL3.dll, or took its hook off, the jump isn't ours any more and the plugin hooks again.

using SdlButtonFn = bool (*)(void*, int);
std::atomic<SdlButtonFn> g_next{nullptr};  // where the jump went before us: ViceHook's detour
uint8_t* g_target;                         // SDL_GetGamepadButton
HMODULE g_sdl;                             // the SDL3.dll it's in
uint64_t g_oldHead;                        // its first 8 bytes before us
uint64_t g_newHead;                        // and with our jump
uint8_t* g_relay;                          // the relay page; kept for the life of the process
std::atomic<bool> g_hooked{false};

bool hiding(int button) {
    if (button < 0 || button > 31) return false;
    if (!(g_hide.load(std::memory_order_relaxed) & (1u << button))) return false;
    return GetTickCount64() - g_stateAt.load(std::memory_order_relaxed) < 400;
}

// What the game read, for ViceHook.log: each button's reads, and the reads where a held button was kept from it.
std::atomic<uint32_t> g_reads[32];
std::atomic<uint32_t> g_kept[32];

bool hkButton(void* pad, int button) {
    const SdlButtonFn next = g_next.load(std::memory_order_acquire);
    const bool down = next ? next(pad, button) : false;
    if (button < 0 || button > 31) return down;
    g_reads[button].fetch_add(1, std::memory_order_relaxed);
    if (down && hiding(button)) {
        g_kept[button].fetch_add(1, std::memory_order_relaxed);
        return false;
    }
    return down;
}

const char* buttonName(int b) {
    static const char* const names[] = {"Cross", "Circle", "Square", "Triangle", "Share", "PS", "Options", "L3", "R3",
                                        "L1", "R1", "D-pad up", "D-pad down", "D-pad left", "D-pad right"};
    return b >= 0 && b < 15 ? names[b] : "a button";
}

// Once a second: says in ViceHook.log that the game reads the pad here, the first time each hidden button was
// pressed and kept from the game, and when the game doesn't read a button that should be hidden.
void reportReads(ULONGLONG now) {
    static ULONGLONG at, hiddenMs;
    static uint32_t reads[32], kept[32];
    static bool saidReads, saidKept[32], saidMissing;
    if (now - at < 1000) return;
    const ULONGLONG span = at ? now - at : 0;
    at = now;
    const uint32_t mask = now - g_stateAt.load(std::memory_order_relaxed) < 400 ? g_hide.load() : 0u;
    uint32_t total = 0, hiddenReads = 0;
    for (int b = 0; b < 32; b++) {
        const uint32_t r = g_reads[b].load(std::memory_order_relaxed), k = g_kept[b].load(std::memory_order_relaxed);
        const uint32_t dr = r - reads[b], dk = k - kept[b];
        reads[b] = r, kept[b] = k;
        total += dr;
        if (mask & (1u << b)) hiddenReads += dr;
        if (dk && !saidKept[b]) {
            saidKept[b] = true;
            log("%s pressed: kept from the game (it read %s %u times in the last second)", buttonName(b),
                buttonName(b), dr);
        }
    }
    if (!span) return;
    // the totals for the buttons being hidden, for the Lua mod: it compares them with the presses it saw
    static ULONGLONG emitAt;
    if (mask && now - emitAt >= 2000 && pEmit) {
        emitAt = now;
        uint32_t r = 0, k = 0;
        for (int b = 0; b < 32; b++)
            if (mask & (1u << b)) r += reads[b], k += kept[b];
        char json[64];
        snprintf(json, sizeof(json), "{\"reads\":%u,\"kept\":%u}", r, k);
        pEmit("vicebike:buttons", json);
    }
    if (total && !saidReads) {
        saidReads = true;
        log("the game reads the pad through SDL_GetGamepadButton, about %u times a second",
            static_cast<unsigned>(total * 1000ull / span));
    }
    if (mask && g_hooked.load()) {
        hiddenMs = hiddenReads ? 0 : hiddenMs + span;
        if (hiddenMs > 15000 && !saidMissing) {
            saidMissing = true;
            log("for 15 s the game hasn't read the hidden buttons through SDL_GetGamepadButton: it reads them some "
                "other way here, so they can't be kept from it");
        }
    }
}

// A page within 2 GB of TARGET with a jump to hkButton in it, for a 5-byte jump at TARGET to reach. The one made
// before is used again while it is in reach.
uint8_t* relayNear(uint8_t* target) {
    auto reach = [&](const uint8_t* p) {
        const intptr_t d = reinterpret_cast<intptr_t>(p) - reinterpret_cast<intptr_t>(target + 5);
        return d < INT32_MAX - 64 && d > INT32_MIN + 64;
    };
    if (g_relay && reach(g_relay)) return g_relay;
    SYSTEM_INFO si;
    GetSystemInfo(&si);
    const uintptr_t gran = si.dwAllocationGranularity;
    const uintptr_t base = reinterpret_cast<uintptr_t>(target) & ~(gran - 1);
    for (uintptr_t i = 1; i < 0x7000; i++) {
        for (int side = 0; side < 2; side++) {
            const uintptr_t at = side ? base + i * gran : base - i * gran;
            if (side == 0 && at > base) continue;  // wrapped below zero
            auto* p = static_cast<uint8_t*>(
                VirtualAlloc(reinterpret_cast<void*>(at), 64, MEM_RESERVE | MEM_COMMIT, PAGE_EXECUTE_READWRITE));
            if (!p) continue;
            if (!reach(p)) {
                VirtualFree(p, 0, MEM_RELEASE);
                continue;
            }
            p[0] = 0xFF, p[1] = 0x25, memset(p + 2, 0, 4);  // jmp [rip+0]
            const uint64_t abs = reinterpret_cast<uint64_t>(&hkButton);
            memcpy(p + 6, &abs, 8);
            DWORD was;
            VirtualProtect(p, 64, PAGE_EXECUTE_READ, &was);
            FlushInstructionCache(GetCurrentProcess(), p, 14);
            g_relay = p;
            return p;
        }
    }
    return nullptr;
}

bool swapHead(uint8_t* fn, uint64_t want, uint64_t have) {
    DWORD was;
    if (!VirtualProtect(fn, 8, PAGE_EXECUTE_READWRITE, &was)) return false;
    const LONG64 seen = InterlockedCompareExchange64(reinterpret_cast<volatile LONG64*>(fn), static_cast<LONG64>(want),
                                                     static_cast<LONG64>(have));
    DWORD tmp;
    VirtualProtect(fn, 8, was, &tmp);
    FlushInstructionCache(GetCurrentProcess(), fn, 8);
    return static_cast<uint64_t>(seen) == have;
}

// ---- living with ViceShift.asi
//
// Vice Shift's plugin hooks the same jump the same way, and looks again every two seconds: finding the jump changed,
// it hooks again over whatever is there. Two such filters each over the other would call each other for ever. So with
// ViceShift.asi loaded this plugin never hooks over a jump, and once its own has been hooked over (by ViceShift.asi,
// loaded after it) it stays as it is, still in the chain, and doesn't hook again: ViceShift.asi's filter calls this
// one's, and this one ViceHook's.
bool viceShiftHere() { return GetModuleHandleW(L"ViceShift.asi") != nullptr; }

enum HookResult { HOOK_DONE, HOOK_WAIT, HOOK_NO };

// With ViceShift.asi there, the filter goes in the import tables instead (since 0.9.1). Each module that imports
// SDL_GetGamepadButton from SDL3.dll calls it through a pointer in its import table; pointing that at hkButton,
// which calls SDL_GetGamepadButton itself (so ViceHook's hook and ViceShift.asi's filter still run first), puts
// this filter on its own, outside the jump the other two share. Without that the hop button R3 also worked the
// game's look-back camera ("when you bunny hop, it's not looking backwards"). It finds nothing if the game looks
// SDL_GetGamepadButton up by name instead: then reportReads says the game read no button through it.
std::atomic<int> g_iatCount{0};
#ifdef _WIN32
struct IatSlot {
    void** at;
    void* was;
};
IatSlot g_iat[32];

bool skipModule(HMODULE m) {
    return m == g_module || m == GetModuleHandleW(L"SDL3.dll") || m == GetModuleHandleW(L"ViceHook.dll") ||
           m == GetModuleHandleW(L"ViceShift.asi");
}

int patchImports(void* fn) {
    HMODULE mods[1024];
    DWORD need = 0;
    if (!K32EnumProcessModules(GetCurrentProcess(), mods, sizeof(mods), &need)) return 0;
    const int n = static_cast<int>(need / sizeof(HMODULE));
    int done = 0;
    for (int i = 0; i < n && i < 1024; i++) {
        if (skipModule(mods[i])) continue;
        auto* base = reinterpret_cast<uint8_t*>(mods[i]);
        auto* dos = reinterpret_cast<IMAGE_DOS_HEADER*>(base);
        if (dos->e_magic != IMAGE_DOS_SIGNATURE) continue;
        auto* nt = reinterpret_cast<IMAGE_NT_HEADERS64*>(base + dos->e_lfanew);
        if (nt->Signature != IMAGE_NT_SIGNATURE || nt->OptionalHeader.Magic != IMAGE_NT_OPTIONAL_HDR64_MAGIC) continue;
        const IMAGE_DATA_DIRECTORY& dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
        if (!dir.VirtualAddress || !dir.Size) continue;
        for (auto* imp = reinterpret_cast<IMAGE_IMPORT_DESCRIPTOR*>(base + dir.VirtualAddress); imp->Name; imp++) {
            if (_stricmp(reinterpret_cast<const char*>(base + imp->Name), "SDL3.dll") != 0) continue;
            for (auto* t = reinterpret_cast<IMAGE_THUNK_DATA64*>(base + imp->FirstThunk); t->u1.Function; t++) {
                void** slot = reinterpret_cast<void**>(&t->u1.Function);
                if (*slot != fn || g_iatCount.load() >= 32) continue;
                DWORD was;
                if (!VirtualProtect(slot, sizeof(void*), PAGE_READWRITE, &was)) continue;
                g_iat[g_iatCount.load()] = {slot, fn};
                InterlockedExchangePointer(slot, reinterpret_cast<void*>(&hkButton));
                DWORD tmp;
                VirtualProtect(slot, sizeof(void*), was, &tmp);
                g_iatCount.fetch_add(1);
                done++;
            }
        }
    }
    return done;
}

void unpatchImports() {
    for (int i = 0; i < g_iatCount.load(); i++) {
        DWORD was;
        if (!VirtualProtect(g_iat[i].at, sizeof(void*), PAGE_READWRITE, &was)) continue;
        if (*g_iat[i].at == reinterpret_cast<void*>(&hkButton)) InterlockedExchangePointer(g_iat[i].at, g_iat[i].was);
        DWORD tmp;
        VirtualProtect(g_iat[i].at, sizeof(void*), was, &tmp);
    }
    g_iatCount.store(0);
}
#else
int patchImports(void*) { return 0; }  // (the Linux hook test has no import tables)
void unpatchImports() {}
#endif

// The import-table way, with ViceShift.asi loaded.
HookResult tryImports() {
    HMODULE sdl = GetModuleHandleW(L"SDL3.dll");
    if (!sdl) return HOOK_WAIT;
    auto* fn = reinterpret_cast<void*>(GetProcAddress(sdl, "SDL_GetGamepadButton"));
    if (!fn) return HOOK_NO;
    g_next.store(reinterpret_cast<SdlButtonFn>(fn), std::memory_order_release);  // before any slot points here
    const int n = patchImports(fn);
    if (!n) {
        log("ViceShift.asi filters SDL_GetGamepadButton's jump, and no module imports it by table: Vice Bike's "
            "buttons can't be kept from the game");
        return HOOK_NO;
    }
    g_sdl = sdl;
    g_hooked.store(true);
    log("ViceShift.asi is loaded too: the mod's buttons are kept from the game through %d import table%s "
        "(SDL_GetGamepadButton, after ViceShift.asi's filter)", n, n == 1 ? "" : "s");
    return HOOK_DONE;
}

// Only over a 5-byte jump that is already there (ViceHook's hook), and only with one atomic 8-byte write.
HookResult tryHook() {
    if (viceShiftHere()) return tryImports();  // two filters on one jump would call each other
    HMODULE sdl = GetModuleHandleW(L"SDL3.dll");
    if (!sdl) return HOOK_WAIT;  // the runner hasn't loaded SDL 3 (yet)
    auto* fn = reinterpret_cast<uint8_t*>(GetProcAddress(sdl, "SDL_GetGamepadButton"));
    if (!fn) {
        log("SDL3.dll has no SDL_GetGamepadButton: the mod's buttons can't be kept from the game");
        return HOOK_NO;
    }
    if (reinterpret_cast<uintptr_t>(fn) & 7) {
        log("SDL_GetGamepadButton isn't 8-byte aligned: not hooked");
        return HOOK_NO;
    }
    uint64_t head;
    memcpy(&head, fn, 8);
    if ((head & 0xFF) != 0xE9) return HOOK_WAIT;  // ViceHook hasn't hooked it yet
    int32_t rel;
    memcpy(&rel, fn + 1, 4);
    uint8_t* next = fn + 5 + rel;
    uint8_t* relay = relayNear(fn);
    if (!relay) {
        log("no memory near SDL3.dll for a jump: the mod's buttons can't be kept from the game");
        return HOOK_NO;
    }
    uint8_t bytes[8];
    memcpy(bytes, &head, 8);
    const int32_t ours = static_cast<int32_t>(relay - (fn + 5));
    memcpy(bytes + 1, &ours, 4);
    uint64_t mine;
    memcpy(&mine, bytes, 8);
    g_next.store(reinterpret_cast<SdlButtonFn>(next), std::memory_order_release);  // before the jump goes live
    if (!swapHead(fn, mine, head)) return HOOK_WAIT;  // it changed under us: next time
    g_target = fn, g_sdl = sdl, g_oldHead = head, g_newHead = mine;
    g_hooked.store(true);
    log("the mod's buttons are kept from the game while it uses them (SDL_GetGamepadButton, after ViceHook's hook)");
    return HOOK_DONE;
}

// Is our jump still the one at SDL_GetGamepadButton?
bool stillHooked() {
    if (GetModuleHandleW(L"SDL3.dll") != g_sdl) return false;
    if (g_iatCount.load()) return true;  // the import-table way: nobody else moves those  // SDL3.dll was loaded again: ViceHook hooks the new one
    uint64_t head;
    memcpy(&head, g_target, 8);
    return head == g_newHead;
}

void unhook() {
    if (!g_hooked.exchange(false)) return;
    if (g_iatCount.load()) return unpatchImports();
    if (GetModuleHandleW(L"SDL3.dll") == g_sdl) swapHead(g_target, g_oldHead, g_newHead);  // only if it's still ours
    // The relay page stays, pointing at this module: a thread may be on its way through it. After an unload the
    // jump no longer leads there, as the swap above put ViceHook's own target back.
}

// ---- events

void sayHello() {
    char json[128];
    snprintf(json, sizeof(json), "{\"version\":%d,\"build\":\"%s\",\"hooked\":%s}", kProtocol, MG_VERSION_STR,
             g_hooked.load() ? "true" : "false");
    if (pEmit) pEmit("vicebike:plugin", json);
}

double field(const char* json, const char* key, double fallback) {
    char k[32];
    snprintf(k, sizeof(k), "\"%s\":", key);
    const char* p = strstr(json, k);
    if (!p) return fallback;
    char* end = nullptr;
    const double v = strtod(p + strlen(k), &end);
    return end != p + strlen(k) ? v : fallback;
}

void onState(const char*, const char* json, void*) {
    if (!json) return;
    const double hide = field(json, "hide", 0);
    g_hide.store(hide >= 0 && hide < 4294967296.0 ? static_cast<uint32_t>(hide) : 0u, std::memory_order_relaxed);
    g_stateAt.store(GetTickCount64(), std::memory_order_relaxed);
}
void onHello(const char*, const char*, void*) { sayHello(); }

// ---- the script: keeps the hook in place

// Runs on the script thread just before a plugin reload unloads this module.
void onUnload() {
    unhook();
}

void scriptMain() {
    if (pSubscribe) {
        pSubscribe(g_module, "vicebike:state", onState, nullptr);
        pSubscribe(g_module, "vicebike:hello", onHello, nullptr);
    }
    if (pUnloadHandlerRegister) pUnloadHandlerRegister(g_module, onUnload);
    const uint32_t hv = pHookVersion ? pHookVersion() : 0;
    log("%s loaded, under ViceHook %u.%u.%u", MG_VERSION_STR, (hv >> 16) & 0xFF, (hv >> 8) & 0xFF, hv & 0xFF);
    sayHello();
    ULONGLONG nextLook = 0;
    int waits = 0;
    bool gaveUp = false;
    for (;;) {
        const ULONGLONG now = GetTickCount64();
        if (now >= nextLook) {
            nextLook = now + (g_hooked.load() ? 2000 : 500);
            if (g_hooked.load() && !stillHooked() && viceShiftHere() && GetModuleHandleW(L"SDL3.dll") == g_sdl) {
                // hooked over by ViceShift.asi: still in the chain, behind it. Nothing to do.
            } else if (g_hooked.load() && !stillHooked()) {
                g_hooked.store(false);  // ViceHook moved its hook: ours went with it
                gaveUp = false, waits = 0;
                log("SDL_GetGamepadButton was hooked again by ViceHook: looking again");
            }
            if (!g_hooked.load() && !gaveUp) {
                const HookResult r = tryHook();
                if (r == HOOK_DONE) {
                    sayHello();
                } else if (r == HOOK_NO || ++waits > 240) {  // 2 minutes
                    gaveUp = true;
                    if (r != HOOK_NO)
                        log("SDL_GetGamepadButton never got ViceHook's hook: the mod's buttons can't be kept from "
                            "the game (this runner may not read pads through SDL 3)");
                    sayHello();
                }
            }
        }

        if (g_hooked.load()) reportReads(now);
        pWait(0);
    }
}

bool resolve() {
    HMODULE vh = GetModuleHandleW(L"ViceHook.dll");
    if (!vh) return false;
    auto get = [&](const char* n) { return reinterpret_cast<void*>(GetProcAddress(vh, n)); };
    pLog = reinterpret_cast<LogLineFn>(get("logLine"));
    pScriptRegister = reinterpret_cast<ScriptRegisterFn>(get("scriptRegister"));
    pScriptUnregister = reinterpret_cast<ScriptUnregisterFn>(get("scriptUnregister"));
    pWait = reinterpret_cast<ScriptWaitFn>(get("scriptWait"));
    pInit = reinterpret_cast<NativeInitFn>(get("nativeInit"));
    pPush = reinterpret_cast<NativePushFn>(get("nativePush64"));
    pCall = reinterpret_cast<NativeCallFn>(get("nativeCall"));
    pSubscribe = reinterpret_cast<EventSubscribeFn>(get("eventSubscribe"));
    pEmit = reinterpret_cast<EventEmitFn>(get("eventEmit"));
    pUnloadHandlerRegister = reinterpret_cast<UnloadHandlerRegisterFn>(get("unloadHandlerRegister"));
    pHookVersion = reinterpret_cast<HookVersionFn>(get("getHookVersion"));
    if (!pScriptRegister || !pWait || !pInit || !pPush || !pCall || !pSubscribe || !pEmit) {
        log("this ViceHook.dll lacks what the plugin needs (0.24.0 or newer): not started");
        return false;
    }
    return true;
}

}  // namespace

BOOL APIENTRY DllMain(HMODULE module, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        g_module = module;
        DisableThreadLibraryCalls(module);
        if (resolve()) pScriptRegister(module, scriptMain);
    } else if (reason == DLL_PROCESS_DETACH) {
        unhook();  // in case the unload handler didn't run (an older ViceHook)
        if (pScriptUnregister) pScriptUnregister(module);
    }
    return TRUE;
}
