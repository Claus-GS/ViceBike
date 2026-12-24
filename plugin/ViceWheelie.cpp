// ViceWheelie.asi: the native half of the Vice Wheelie mod for GTA VI, for ViceHook 0.24.0 or newer.
// https://github.com/Claus-GS/ViceWheelie (MIT licence).
//
// The Lua mod (scripts\vice-wheelie\main.lua) decides everything. This plugin does the one thing a Lua mod can't:
// it keeps the mod's buttons (the hop, the menu's while it is open) from the game while they are the mod's, so
// they don't do their usual job too: with a hop on R3 the game would also look behind the bike. It filters what
// the game reads from SDL_GetGamepadButton. The filter stands in front of ViceHook's own hook there, so ViceHook
// (and the Lua mod) still see the buttons. It changes no code, the game's or anyone's: one address in a relay.
// The mod works without this plugin; then those buttons also do their usual job.
//
// And one thing more on the same reads. The pause menu and the map hold the game's scripts, so ViceHook runs no mod
// while one is up and goes on showing the last picture a mod drew. A mod can only take its picture away before such
// a screen comes. So while the mod has something on screen, a press of Options (the pause menu), Share or the
// touchpad (the map) is held back from the game until the mod says its picture is gone, which takes a frame or two,
// and never longer than a quarter of a second. A press let go meanwhile still reaches the game, as a tap. A button
// the game already has stays the game's.
//
// Messages on ViceHook's event bus:
//   Lua -> plugin  "vicewheelie:state"  {"hide": SDL_GamepadButton bits}, a few times a second and on every
//                                       change. When they stop (the game paused, the mod off or failed), the
//                                       buttons come back after 0.4 s.
//   Lua -> plugin  "vicewheelie:hello"  {} : asks for the next message.
//   Lua -> plugin  "vicewheelie:shown"  {"on": 1 = the mod drew something this frame}, on every change and a few
//                                       times a second while on. Not gone by after 0.4 s of silence.
//   plugin -> Lua  "vicewheelie:plugin" {"version": 2, "build": "1.5.0", "hooked": bool,
//                                       "pad": 0 none yet, 1 Xbox, 2 PlayStation, 3 another,
//                                       "gradient": bool, "styled": bool: what this ViceHook can draw}, asked for,
//                                       and on a change.
//   plugin -> Lua  "vicewheelie:hold"   {"buttons": SDL_GamepadButton bits}: a press is being held back.
#include <windows.h>

#include <atomic>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "version.h"

namespace {

using ScriptRegisterFn = void (*)(HMODULE, void (*)());
using ScriptUnregisterFn = void (*)(HMODULE);
using ScriptWaitFn = void (*)(DWORD);
using EventHandler = void (*)(const char*, const char*, void*);
using EventSubscribeFn = int (*)(HMODULE, const char*, EventHandler, void*);
using EventEmitFn = BOOL (*)(const char*, const char*);
using LogLineFn = void (*)(const char*);
using UnloadHandlerRegisterFn = void (*)(HMODULE, void (*)());
using HookVersionFn = uint32_t (*)();
using PadKindFn = int (*)();

ScriptRegisterFn pScriptRegister;
ScriptUnregisterFn pScriptUnregister;
ScriptWaitFn pWait;
EventSubscribeFn pSubscribe;
EventEmitFn pEmit;
LogLineFn pLog;
UnloadHandlerRegisterFn pUnloadHandlerRegister;
HookVersionFn pHookVersion;
PadKindFn pPadKind;          // the pad used last: 1 Xbox, 2 PlayStation, 3 another, 0 none yet (ViceHook 0.12)
int g_padKind;               // as last told the Lua mod (script thread)
bool g_gradient = true;      // has this ViceHook drawGradient and drawTextStyled? (VISE's stand-in may not, and
bool g_styled = true;        // Lua's vh.has can't tell)

HMODULE g_module;
constexpr int kProtocol = 2;                 // the version in "vicewheelie:plugin"

void log(const char* fmt, ...) {
    if (!pLog) return;
    char line[512] = "ViceWheelie.asi: ";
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

// ---- the filter

using SdlButtonFn = bool (*)(void*, int);
std::atomic<SdlButtonFn> g_next{nullptr};  // what the filter calls: the next in the line (in the end ViceHook's hook)
std::atomic<bool> g_hooked{false};         // the filter is in the line

bool hiding(int button) {
    if (button < 0 || button > 31) return false;
    if (!(g_hide.load(std::memory_order_relaxed) & (1u << button))) return false;
    return GetTickCount64() - g_stateAt.load(std::memory_order_relaxed) < 400;
}

// ---- the pause menu and the map: their buttons held back until the mod's picture is off the screen
//
// A gated button is the game's at once (PASS) unless the mod has something on screen when it goes down. Then the
// game doesn't get it (HELD) until the mod says its picture is gone, or stops talking, or kGateMaxMs are over. From
// then it is the game's while it is down (PASS), or for kTapMs when it was let go meanwhile (TAP), so a short tap
// still opens the screen. A button that is PASS stays so until it is let go: one the game already has (the press
// that closed the pause menu, still down as the mod draws again) is never taken away and handed back.
constexpr uint32_t kGated = (1u << 4) | (1u << 6) | (1u << 20);  // Share, Options, the touchpad
constexpr ULONGLONG kGateMaxMs = 250;
constexpr ULONGLONG kTapMs = 100;
enum : int { GATE_IDLE, GATE_PASS, GATE_HELD, GATE_TAP };
struct Gate {
    std::atomic<int> state{GATE_IDLE};
    std::atomic<ULONGLONG> at{0};  // HELD: since when. TAP: until when
};
Gate g_gate[32];
std::atomic<bool> g_shown{false};       // the mod has something on screen
std::atomic<ULONGLONG> g_shownAt{0};    // when it last said so (GetTickCount64)
std::atomic<uint32_t> g_gateAsk{0};     // buttons held back that the mod hasn't been told of yet
std::atomic<uint32_t> g_gateHeld{0};    // presses held back and then given to the game, so far
std::atomic<uint32_t> g_gateLate{0};    // of them, those the mod didn't answer in time
std::atomic<uint32_t> g_gateWaited{0};  // ms the last one was held back

bool gateArmed(ULONGLONG now) {
    return g_shown.load(std::memory_order_relaxed) && now - g_shownAt.load(std::memory_order_relaxed) < 400;
}

// What the game gets for a gated button that reads DOWN (or up) now.
bool gate(int button, bool down, ULONGLONG now) {
    Gate& g = g_gate[button];
    switch (g.state.load(std::memory_order_relaxed)) {
    case GATE_PASS:
        if (!down) g.state.store(GATE_IDLE, std::memory_order_relaxed);
        return down;
    case GATE_HELD: {
        const ULONGLONG waited = now - g.at.load(std::memory_order_relaxed);
        const bool armed = gateArmed(now);
        if (armed && waited < kGateMaxMs) return false;
        g_gateWaited.store(static_cast<uint32_t>(waited), std::memory_order_relaxed);
        g_gateHeld.fetch_add(1, std::memory_order_relaxed);
        if (armed) g_gateLate.fetch_add(1, std::memory_order_relaxed);
        if (!down) g.at.store(now + kTapMs, std::memory_order_relaxed);
        g.state.store(down ? GATE_PASS : GATE_TAP, std::memory_order_relaxed);
        return true;
    }
    case GATE_TAP:
        if (now < g.at.load(std::memory_order_relaxed)) return true;
        g.state.store(down ? GATE_PASS : GATE_IDLE, std::memory_order_relaxed);
        return down;
    default:
        if (!down) return false;
        if (!gateArmed(now)) {
            g.state.store(GATE_PASS, std::memory_order_relaxed);
            return true;
        }
        g.at.store(now, std::memory_order_relaxed);
        g.state.store(GATE_HELD, std::memory_order_relaxed);
        g_gateAsk.fetch_or(1u << button, std::memory_order_relaxed);
        return false;
    }
}

// What the game read, for ViceHook.log: each button's reads, and the reads where a held button was kept from it.
std::atomic<uint32_t> g_reads[32];
std::atomic<uint32_t> g_kept[32];

std::atomic<int> g_inside{0};      // reads that are in the filter now (an unload waits for them to leave)
std::atomic<uint32_t> g_calls{0};  // reads that have come through it
std::atomic<bool> g_circle{false}; // a read came back into the filter again and again
constexpr int kTooDeep = 64;       // more reads inside at once than any game's threads make: one going in a circle

bool hkButton(void* pad, int button) {
    // A plugin that puts itself both in front of this filter and behind it makes the line a circle. The read is
    // cut short here then, not left to run until the stack is used up.
    if (g_inside.fetch_add(1, std::memory_order_acq_rel) >= kTooDeep) {
        g_circle.store(true, std::memory_order_relaxed);
        g_inside.fetch_sub(1, std::memory_order_acq_rel);
        return false;
    }
    g_calls.fetch_add(1, std::memory_order_relaxed);
    const SdlButtonFn next = g_next.load(std::memory_order_acquire);
    bool down = next ? next(pad, button) : false;
    if (button >= 0 && button <= 31) {
        g_reads[button].fetch_add(1, std::memory_order_relaxed);
        if (down && hiding(button)) {
            g_kept[button].fetch_add(1, std::memory_order_relaxed);
            down = false;
        } else if (kGated & (1u << button)) {
            down = gate(button, down, GetTickCount64());
        }
    }
    g_inside.fetch_sub(1, std::memory_order_acq_rel);
    return down;
}

const char* buttonName(int b) {
    static const char* const names[] = {"Cross", "Circle", "Square", "Triangle", "Share", "PS", "Options", "L3", "R3",
                                        "L1", "R1", "D-pad up", "D-pad down", "D-pad left", "D-pad right"};
    return b >= 0 && b < 15 ? names[b] : b == 20 ? "the touchpad" : "a button";
}

// On the script thread, every frame: tells the mod of a press being held back, and ViceHook.log of the first one
// that was held back and of the first few the mod didn't answer in time.
void gateTick() {
    static uint32_t late;
    static bool said;
    if (const uint32_t ask = g_gateAsk.exchange(0, std::memory_order_relaxed)) {
        char json[48];
        snprintf(json, sizeof(json), "{\"buttons\":%u}", static_cast<unsigned>(ask));
        if (pEmit) pEmit("vicewheelie:hold", json);
    }
    const unsigned waited = static_cast<unsigned>(g_gateWaited.load(std::memory_order_relaxed));
    const uint32_t l = g_gateLate.load(std::memory_order_relaxed);
    if (l != late) {
        late = l;
        if (l <= 5)
            log("a pause or map press went to the game after %u ms with the mod's picture still up: the mod didn't "
                "answer in time",
                waited);
    } else if (!said && g_gateHeld.load(std::memory_order_relaxed) > l) {
        said = true;
        log("a pause or map press was held back %u ms, until the mod's menu and dial were off the screen", waited);
    }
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

// ---- getting into the line at SDL_GetGamepadButton
//
// ViceHook hooks SDL_GetGamepadButton with MinHook: a 5-byte jump (E9 rel32) at its start leads to a relay,
// "jmp [rip+0]" with an address after it, and that address is ViceHook's detour. Another plugin may have put a jump
// of its own there since, to a relay of its own with its filter's address in it.
//
// This plugin never changes the jump, or any other code. It gets into the line by changing one address: the one in
// the relay the jump leads to, ViceHook's or another plugin's. That address is pointed at a relay of this plugin's
// own (a record, below), and the address that was there becomes this filter's next. The game's read then goes: the
// jump, that relay, this filter, whatever the relay led to before (another plugin's filter, ViceHook's detour), SDL.
// It is one 8-byte compare-and-swap of data that lies in one cache line: a thread on its way through reads the old
// address or the new one, never half of each.
//
// A record is 64 bytes: a relay, a mark, the address this filter calls next from there, and the filter's own. While
// the record is in the line its relay leads to hkButton. When this plugin leaves that place (the line changed, or
// the plugin is unloaded) the relay is pointed at the record's next instead, and stays so for the life of the
// process: whatever still leads to it goes on past, never into a place this plugin has left or into a module that
// is gone. A new place gets a new record. So this filter is in a line at most once, and nothing it left behind can
// make a circle.
//
// It looks at the line every two seconds (every half second while out of it) and moves when it is out: the relay
// it stands in was set back or is gone, what came after it is gone, ViceHook hooked a fresh SDL3.dll, or the line
// can be read to its end and this filter isn't in it. When another plugin's code stands in front and the line
// can't be read past it, this filter stays where it is: hooked over, it is still in the line, behind. Only if no
// read comes through it for ten seconds then does it take that for being left out, and moves to the front.
//
// Other plugins can stand in the same line the same way, in front of this one or behind it. One that keeps records
// like these (the mark at +16, its next at +24, its filter at +32) is read through, so each knows where it stands.
//
// Two things another plugin could do are met with care. One that sets its relay back each time this filter stands
// in it is left alone after three tries. One that puts its own filter in front of this one again while it is also
// this one's next has made the line a circle: hkButton cuts such a read short, and this filter then stays exactly
// where it is, as anything it left behind would hand the circle on to that plugin alone.

constexpr uint8_t kJmp[6] = {0xFF, 0x25, 0, 0, 0, 0};  // jmp [rip+0]: to the address after it
constexpr char kMark[9] = "ViceRly1";
constexpr int kRecSize = 64, kRecMark = 16, kRecNext = 24, kRecHk = 32, kRecEnd = 40;
constexpr uint8_t kEnd[3] = {0x31, 0xC0, 0xC3};  // xor eax, eax; ret: "not pressed", for a record left in a circle
constexpr int kRecsPerPage = 64, kPages = 4;
constexpr ULONGLONG kSettleMs = 2500;  // ViceHook's own hook is joined only after it has stood alone this long

uint8_t* g_pages[kPages];  // this plugin's records; kept for the life of the process
int g_recCount;            // how many have been handed out
uint8_t* g_spare;          // one that was made and never got into a line: used first
uint8_t* g_live;           // the record that is in the line (nullptr: this filter is out of it)
uint64_t g_at;             // the relay it stands in
uint64_t g_atOld;          // what that relay led to before: this filter's next
HMODULE g_sdl;             // the SDL3.dll of that line
uint8_t* g_target;         // and its SDL_GetGamepadButton
ULONGLONG g_bareSince;     // since when the jump has led to ViceHook's own hook and nothing else (0: it doesn't)
ULONGLONG g_quietSince;    // since when no read has come through, with a hook in front that can't be read past (0: n/a)
uint32_t g_callsSeen;      // g_calls at that look
constexpr ULONGLONG kQuietMs = 10000;
ULONGLONG g_joinedAt;      // when this filter got into the line
uint64_t g_backAt;         // the relay that was set back under this filter last,
uint64_t g_backOld;        //   what it was set back to,
int g_backs;               //   and how many times in a row
constexpr int kBacks = 3;
constexpr ULONGLONG kStoodMs = 60000;  // a place that has held this long was not set back "in a row"
bool g_saidUnknown, g_saidNoFn, g_saidNoRecord, g_saidCircle, g_saidBack;

// N bytes at AT, if they can be read (memory another module owns may be gone at any time).
bool peek(uint64_t at, void* out, size_t n) {
    SIZE_T got = 0;
    return at && ReadProcessMemory(GetCurrentProcess(), reinterpret_cast<const void*>(at), out, n, &got) && got == n;
}

// What is at P: is there memory, is it code, can it be written, and which module's it is.
struct Mem {
    bool ok = false;
    bool code = false;
    bool writable = false;
    void* base = nullptr;
    bool image = false;
};
Mem query(uint64_t at) {
    Mem m;
    MEMORY_BASIC_INFORMATION mbi;
    if (!at || !VirtualQuery(reinterpret_cast<const void*>(at), &mbi, sizeof(mbi))) return m;
    if (mbi.State != MEM_COMMIT || (mbi.Protect & (PAGE_NOACCESS | PAGE_GUARD))) return m;
    m.ok = true;
    m.code = (mbi.Protect & (PAGE_EXECUTE | PAGE_EXECUTE_READ | PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY)) != 0;
    m.writable = (mbi.Protect & (PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY)) != 0;
    m.base = mbi.AllocationBase;
    m.image = mbi.Type == MEM_IMAGE;
    return m;
}

// Is A inside ViceHook.dll? (the address in ViceHook's own relay is: its detour)
bool inViceHook(uint64_t a) {
    HMODULE vh = GetModuleHandleW(L"ViceHook.dll");
    if (!vh) return false;
    const Mem m = query(a);
    return m.ok && m.base == static_cast<void*>(vh);
}

// Is there still code at A? (a plugin that was unloaded leaves none)
bool alive(uint64_t a) {
    const Mem m = query(a);
    return m.ok && m.code;
}

// The file name of the module A is in, for the log ("another plugin" when it can't be told).
void ownerName(uint64_t a, char* out, size_t n) {
    snprintf(out, n, "another plugin");
    const Mem m = query(a);
    if (!m.ok || !m.image || !m.base) return;
    wchar_t path[MAX_PATH];
    const DWORD len = GetModuleFileNameW(static_cast<HMODULE>(m.base), path, MAX_PATH);
    if (!len || len >= MAX_PATH) return;
    const wchar_t* name = path;
    for (const wchar_t* p = path; *p; p++)
        if (*p == L'\\' || *p == L'/') name = p + 1;
    if (!*name) return;
    size_t i = 0;
    for (; name[i] && i + 1 < n; i++) out[i] = name[i] >= 32 && name[i] < 127 ? static_cast<char>(name[i]) : '?';
    out[i] = 0;
}

// The address in the relay at T, if there is a relay there. ONE: it lies in one cache line, so it can be changed
// in one go.
bool relayAt(uint64_t t, uint64_t* slot, bool* one = nullptr) {
    uint8_t b[14];
    if (!peek(t, b, sizeof(b)) || memcmp(b, kJmp, 6) != 0) return false;
    memcpy(slot, b + 6, 8);
    if (one) *one = ((t + 6) & 63) <= 56;
    return true;
}

// The record at X, if there is one: where its relay leads, its next, and its filter.
struct Record {
    uint64_t slot, next, hk;
};
bool recordAt(uint64_t x, Record* r) {
    uint8_t b[kRecHk + 8];
    if ((x & (kRecSize - 1)) || !peek(x, b, sizeof(b))) return false;
    if (memcmp(b, kJmp, 6) != 0 || memcmp(b + kRecMark, kMark, 8) != 0) return false;
    memcpy(&r->slot, b + 6, 8), memcpy(&r->next, b + kRecNext, 8), memcpy(&r->hk, b + kRecHk, 8);
    return true;
}

// Points the relay at T at WANT, if it leads to HAVE now: the one write that changes a line.
bool swapSlot(uint64_t t, uint64_t have, uint64_t want) {
    const uint64_t at = t + 6;
    const Mem m = query(at);
    if (!m.ok) return false;
    auto* p = reinterpret_cast<void*>(at);
    DWORD was = 0;
    if (!m.writable && !VirtualProtect(p, 8, PAGE_EXECUTE_READWRITE, &was)) return false;
    const LONG64 seen = InterlockedCompareExchange64(static_cast<volatile LONG64*>(p), static_cast<LONG64>(want),
                                                     static_cast<LONG64>(have));
    DWORD tmp;
    if (!m.writable) VirtualProtect(p, 8, was, &tmp);
    return static_cast<uint64_t>(seen) == have;
}

// A fresh record whose relay leads to hkButton, with NEXT as what the filter calls from there.
uint8_t* newRecord(uint64_t next) {
    uint8_t* r = g_spare;
    g_spare = nullptr;
    if (!r) {
        if (g_recCount >= kPages * kRecsPerPage) return nullptr;
        uint8_t*& page = g_pages[g_recCount / kRecsPerPage];
        if (!page)
            page = static_cast<uint8_t*>(
                VirtualAlloc(nullptr, kRecSize * kRecsPerPage, MEM_RESERVE | MEM_COMMIT, PAGE_EXECUTE_READWRITE));
        if (!page) return nullptr;
        r = page + (g_recCount % kRecsPerPage) * kRecSize;
        g_recCount++;
    }
    const uint64_t hk = reinterpret_cast<uint64_t>(&hkButton);
    memset(r, 0, kRecSize);
    memcpy(r, kJmp, 6), memcpy(r + 6, &hk, 8);
    r[14] = r[15] = 0xCC;
    memcpy(r + kRecMark, kMark, 8), memcpy(r + kRecNext, &next, 8), memcpy(r + kRecHk, &hk, 8);
    memcpy(r + kRecEnd, kEnd, sizeof(kEnd));
    FlushInstructionCache(GetCurrentProcess(), r, kRecSize);
    return r;
}

// Follows the line from X, an address it jumps to, as far as it can be read: through relays and records.
enum Walk {
    WALK_HERE,     // it comes to this filter's record
    WALK_PAST,     // it comes to what stood behind this filter, without having come through it
    WALK_END,      // it comes to ViceHook's detour, the end of the line
    WALK_FOREIGN,  // it comes to another plugin's code (CODE), and can't be read further
    WALK_DEAD,     // it comes to a place where no code is
};
Walk walk(uint64_t x, uint64_t* code = nullptr, bool behind = false) {
    for (int hop = 0; hop < 64; hop++) {
        if (g_live && !behind) {  // (BEHIND: the walk starts behind this filter, at its next)
            if (x == reinterpret_cast<uint64_t>(g_live)) return WALK_HERE;
            if (x == g_atOld) return WALK_PAST;
        }
        if (inViceHook(x)) return WALK_END;
        Record r;
        uint64_t slot;
        if (recordAt(x, &r)) {  // in a line: on to its filter's next. Left: its relay passes on
            if (r.slot == r.hk && !alive(r.hk)) return WALK_DEAD;
            x = r.slot == r.hk ? r.next : r.slot;
        } else if (relayAt(x, &slot)) {
            x = slot;
        } else {
            if (!alive(x)) return WALK_DEAD;
            if (code) *code = x;
            return WALK_FOREIGN;
        }
    }
    return WALK_FOREIGN;  // (a line this long isn't one this plugin can read)
}

// Where the jump at SDL_GetGamepadButton leads.
struct Seen {
    HMODULE sdl = nullptr;  // SDL3.dll, if the runner has it loaded
    uint8_t* fn = nullptr;  // its SDL_GetGamepadButton
    bool jump = false;      // which starts with a jump: ViceHook's hook is on
    uint64_t relay = 0;     // where the jump leads
    bool isRelay = false;   // a relay is there
    bool one = false;       // whose address can be changed in one go
    uint64_t slot = 0;      // that address
};
Seen see() {
    Seen s;
    s.sdl = GetModuleHandleW(L"SDL3.dll");
    if (!s.sdl) return s;
    s.fn = reinterpret_cast<uint8_t*>(GetProcAddress(s.sdl, "SDL_GetGamepadButton"));
    uint8_t head[5];
    if (!s.fn || !peek(reinterpret_cast<uint64_t>(s.fn), head, sizeof(head)) || head[0] != 0xE9) return s;
    int32_t rel;
    memcpy(&rel, head + 1, 4);
    s.jump = true;
    s.relay = reinterpret_cast<uint64_t>(s.fn) + 5 + static_cast<int64_t>(rel);
    s.isRelay = relayAt(s.relay, &s.slot, &s.one);
    return s;
}

enum HookResult { HOOK_DONE, HOOK_WAIT, HOOK_NO };

// Out of the line. The record passes on from now, and the relay it stood in gets back what it led to before, if it
// still leads to the record (a plugin that joined in front of this one keeps the record as its next).
void leave(const char* why) {
    if (g_live) {
        const uint64_t me = reinterpret_cast<uint64_t>(g_live);
        // (in a circle another plugin made, what came after this filter leads back here: the record then says
        // "not pressed" and returns, so that plugin isn't left calling itself for ever)
        const uint64_t on = g_circle.load(std::memory_order_relaxed) ? me + kRecEnd : g_atOld;
        swapSlot(me, reinterpret_cast<uint64_t>(&hkButton), on);
        uint64_t slot;
        if (relayAt(g_at, &slot) && slot == me) swapSlot(g_at, me, g_atOld);
    }
    g_live = nullptr, g_at = 0;
    g_hooked.store(false);
    g_bareSince = g_quietSince = 0;
    if (why) log("%s: looking again", why);
}

// Into the relay the jump leads to, in front of what is there. CODE: the other plugin's code that is, if any.
HookResult join(const Seen& s, uint64_t code, bool others) {
    uint8_t* rec = newRecord(s.slot);
    if (!rec) {
        if (!g_saidNoRecord)
            log("no memory for a place in the line at SDL_GetGamepadButton: the mod's buttons can't be kept from the "
                "game");
        g_saidNoRecord = true;
        return HOOK_NO;
    }
    g_next.store(reinterpret_cast<SdlButtonFn>(s.slot), std::memory_order_release);  // before the relay leads here
    if (!swapSlot(s.relay, s.slot, reinterpret_cast<uint64_t>(rec))) {
        g_spare = rec;  // it changed under us: next time (the record never got into the line)
        return HOOK_WAIT;
    }
    g_live = rec, g_at = s.relay, g_atOld = s.slot, g_sdl = s.sdl, g_target = s.fn;
    g_quietSince = 0, g_joinedAt = GetTickCount64();
    g_hooked.store(true);
    if (code) {
        char who[64];
        ownerName(code, who, sizeof(who));
        log("%s has its filter on SDL_GetGamepadButton: this plugin's is put in line in front of it (the game's read "
            "goes through this one, then that one, then ViceHook's hook)", who);
    } else {
        log("the mod's buttons are kept from the game while it uses them (SDL_GetGamepadButton, in front of %s)",
            others ? "the filters that stand at ViceHook's hook already" : "ViceHook's hook");
    }
    return HOOK_DONE;
}

// Another plugin's code stands in front, and the line can't be read past it: hooked over, this filter is still in
// the line, behind. As long as reads come through it that is sure. When none has come for a while it may as well
// have been left out (or no pad is read at all): then it moves to the front, which does no harm either way.
const char* unsure(ULONGLONG now) {
    const uint32_t calls = g_calls.load(std::memory_order_relaxed);
    if (!g_quietSince || calls != g_callsSeen) {
        g_callsSeen = calls, g_quietSince = now ? now : 1;
        return nullptr;
    }
    return now - g_quietSince < kQuietMs ? nullptr : "no read has come through this filter for ten seconds, with "
                                                     "another plugin's hook in front of it";
}

// Why this filter is out of the line; nullptr while it is in it, or may be.
const char* lost(const Seen& s, ULONGLONG now) {
    const uint64_t me = reinterpret_cast<uint64_t>(g_live);
    if (g_circle.load(std::memory_order_relaxed)) return nullptr;  // in a circle: it stays exactly where it is
    if (walk(g_atOld, nullptr, true) == WALK_DEAD) return "what came after this filter in the line is gone";
    uint64_t slot;
    if (!relayAt(g_at, &slot)) return "the relay this filter stood in is gone";
    if (slot == g_atOld) {
        if (g_backs && g_at == g_backAt && g_atOld == g_backOld && now - g_joinedAt < kStoodMs) g_backs++;
        else g_backAt = g_at, g_backOld = g_atOld, g_backs = 1;
        return "the relay this filter stood in was set back";
    }
    if (s.jump && s.relay == g_at) {  // the jump leads to that relay
        if (slot == me) return g_quietSince = 0, nullptr;
        // another plugin's filter is in the relay now: in front of this one, or in its place?
        const Walk w = walk(slot);
        if (w == WALK_HERE) return g_quietSince = 0, nullptr;
        return w == WALK_FOREIGN ? unsure(now) : "another filter was put in this one's place";
    }
    if (s.sdl != g_sdl || s.fn != g_target) return "SDL3.dll was loaded afresh";
    if (!s.jump) return g_quietSince = 0, nullptr;  // (ViceHook's hook is off for now: nothing is read)
    if (!s.isRelay) return unsure(now);             // (hooked over in a way this plugin can't read)
    switch (walk(s.relay)) {
        case WALK_HERE: return g_quietSince = 0, nullptr;
        case WALK_PAST: return "the filter this one stood in front of moved to another relay";
        case WALK_END: return "ViceHook's hook stands without this filter";
        default: return unsure(now);  // hooked over by another plugin
    }
}

// Looks at the jump, and does what there is to do: nothing while this filter is in the line, the way in when it
// isn't. HOOK_DONE: in the line. HOOK_WAIT: not yet. HOOK_NO: it can't be done here.
HookResult look(ULONGLONG now) {
    const Seen s = see();
    if (g_live) {
        const char* why = lost(s, now);
        if (!why) {
            if (s.jump && s.relay == g_at) g_sdl = s.sdl, g_target = s.fn;  // (the same line on a new SDL3.dll)
            return HOOK_DONE;
        }
        leave(why);
    }
    if (s.sdl && !s.fn) {
        if (!g_saidNoFn) log("SDL3.dll has no SDL_GetGamepadButton: the mod's buttons can't be kept from the game");
        g_saidNoFn = true;
        return HOOK_NO;
    }
    if (!s.jump) {  // the runner hasn't loaded SDL 3, or ViceHook hasn't hooked it (yet)
        g_bareSince = 0;
        return HOOK_WAIT;
    }
    if (s.isRelay && s.one) {
        if (inViceHook(s.slot)) {  // ViceHook's own hook, and nobody else's: another plugin on its way goes first
            if (!g_bareSince) g_bareSince = now ? now : 1;
            if (now - g_bareSince < kSettleMs) return HOOK_WAIT;
            return join(s, 0, false);
        }
        g_bareSince = 0;
        if (g_backs >= kBacks && s.relay == g_backAt && s.slot == g_backOld) {
            if (!g_saidBack)
                log("the plugin whose relay SDL_GetGamepadButton's jump leads to sets it back each time this filter "
                    "stands in it: left alone, so the mod's buttons aren't kept from the game");
            g_saidBack = true;
            return HOOK_WAIT;
        }
        uint64_t code = 0;
        const Walk w = walk(s.slot, &code);
        if (w == WALK_END) return join(s, 0, true);
        if (w == WALK_FOREIGN) return join(s, code, true);
    }
    g_bareSince = 0;
    if (!g_saidUnknown)
        log("SDL_GetGamepadButton is hooked in a way this plugin doesn't know (no relay after its jump, or one that "
            "leads nowhere): left alone");
    g_saidUnknown = true;
    return HOOK_WAIT;
}

// Out of the line for good (the plugin is being unloaded), and a moment for a read that was in the filter already
// to leave it, before this module's code goes.
void unhook() {
    const bool was = g_live != nullptr;
    leave(nullptr);
    if (!was) return;
    Sleep(1);
    for (int i = 0; i < 250 && g_inside.load(std::memory_order_acquire) > 0; i++) Sleep(1);
}

// ---- events

void sayHello() {
    char json[192];
    snprintf(json, sizeof(json),
             "{\"version\":%d,\"build\":\"%s\",\"hooked\":%s,\"pad\":%d,\"gradient\":%s,\"styled\":%s}", kProtocol,
             MG_VERSION_STR, g_hooked.load() ? "true" : "false", g_padKind, g_gradient ? "true" : "false",
             g_styled ? "true" : "false");
    if (pEmit) pEmit("vicewheelie:plugin", json);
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
void onShown(const char*, const char* json, void*) {
    if (!json) return;
    g_shown.store(field(json, "on", 0) > 0, std::memory_order_relaxed);
    g_shownAt.store(GetTickCount64(), std::memory_order_relaxed);
}
void onHello(const char*, const char*, void*) { sayHello(); }

// ---- the script: gets into the line and looks after it

// Runs on the script thread just before a plugin reload unloads this module.
void onUnload() {
    unhook();
}

// One turn of the script: a look every half second while out of the line, every two seconds while in it. After two
// minutes out it says so once, and goes on looking every two seconds: a line it knows may still come.
ULONGLONG g_nextLook;
ULONGLONG g_nextPad;
int g_waits;
constexpr int kWaits = 240;
void step(ULONGLONG now) {
    if (pPadKind && now >= g_nextPad) {
        g_nextPad = now + 1000;
        const int kind = pPadKind();
        if (kind != g_padKind) g_padKind = kind, sayHello();
    }
    if (now >= g_nextLook) {
        const bool was = g_hooked.load();
        const HookResult r = look(now);
        bool say = g_hooked.load() != was;
        if (g_hooked.load()) {
            g_waits = 0;
        } else if (g_waits < kWaits && (r == HOOK_NO || ++g_waits == kWaits)) {
            g_waits = kWaits, say = true;
            if (r != HOOK_NO)
                log("SDL_GetGamepadButton has no hook this plugin can join: the mod's buttons can't be kept from the "
                    "game (this runner may not read pads through SDL 3)");
        }
        if (say) sayHello();
        g_nextLook = now + (g_hooked.load() || g_waits >= kWaits ? 2000 : 500);
        if (g_circle.load(std::memory_order_relaxed) && !g_saidCircle) {
            g_saidCircle = true;
            log("another plugin has made the line at SDL_GetGamepadButton a circle through this filter: the reads "
                "are cut short there, so the pad's buttons may not reach the game. Take that plugin out.");
        }
    }
    gateTick();
    if (g_hooked.load()) reportReads(now);
}

void scriptMain() {
    if (pSubscribe) {
        pSubscribe(g_module, "vicewheelie:state", onState, nullptr);
        pSubscribe(g_module, "vicewheelie:shown", onShown, nullptr);
        pSubscribe(g_module, "vicewheelie:hello", onHello, nullptr);
    }
    if (pUnloadHandlerRegister) pUnloadHandlerRegister(g_module, onUnload);
    const uint32_t hv = pHookVersion ? pHookVersion() : 0;
    log("%s loaded, under ViceHook %u.%u.%u", MG_VERSION_STR, (hv >> 16) & 0xFF, (hv >> 8) & 0xFF, hv & 0xFF);
    sayHello();
    for (;;) {
        step(GetTickCount64());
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
    pSubscribe = reinterpret_cast<EventSubscribeFn>(get("eventSubscribe"));
    pEmit = reinterpret_cast<EventEmitFn>(get("eventEmit"));
    pUnloadHandlerRegister = reinterpret_cast<UnloadHandlerRegisterFn>(get("unloadHandlerRegister"));
    pHookVersion = reinterpret_cast<HookVersionFn>(get("getHookVersion"));
    pPadKind = reinterpret_cast<PadKindFn>(get("getPadKind"));
    g_gradient = get("drawGradient") != nullptr;
    g_styled = get("drawTextStyled") != nullptr;
    if (!pScriptRegister || !pWait || !pSubscribe || !pEmit) {
        log("this ViceHook.dll lacks what the plugin needs (0.24.0 or newer): not started");
        return false;
    }
    return true;
}

}  // namespace

BOOL APIENTRY DllMain(HMODULE module, DWORD reason, LPVOID reserved) {
    if (reason == DLL_PROCESS_ATTACH) {
        g_module = module;
        DisableThreadLibraryCalls(module);
        if (resolve()) pScriptRegister(module, scriptMain);
    } else if (reason == DLL_PROCESS_DETACH) {
        if (reserved) return TRUE;  // the game is closing: nothing reads the pad any more, nothing is touched
        unhook();                   // in case the unload handler didn't run (an older ViceHook)
        if (pScriptUnregister) pScriptUnregister(module);
    }
    return TRUE;
}
