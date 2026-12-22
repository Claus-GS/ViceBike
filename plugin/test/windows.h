// A stand-in for <windows.h> with just what ViceWheelie.cpp uses, over POSIX, so its hook code can be tested on
// Linux (plugin/test/hook_test.cpp). Memory calls map to mmap; the rest is enough for the tests.
#pragma once
#include <stdint.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#include <wchar.h>

typedef int BOOL;
typedef unsigned long DWORD;
typedef long LONG;
typedef long long LONG64;
typedef unsigned long long ULONGLONG;
typedef size_t SIZE_T;
typedef void* LPVOID;
typedef void* HMODULE;
typedef struct { DWORD dwAllocationGranularity; } SYSTEM_INFO;
typedef struct {
    void* BaseAddress;
    void* AllocationBase;
    size_t RegionSize;
    DWORD State, Protect, Type;
} MEMORY_BASIC_INFORMATION;
#define TRUE 1
#define FALSE 0
#define APIENTRY
#define MAX_PATH 260
#define MEM_COMMIT 0x1000
#define MEM_RESERVE 0x2000
#define MEM_RELEASE 0x8000
#define MEM_FREE 0x10000
#define MEM_PRIVATE 0x20000
#define MEM_IMAGE 0x1000000
#define PAGE_NOACCESS 0x01
#define PAGE_READWRITE 0x04
#define PAGE_WRITECOPY 0x08
#define PAGE_EXECUTE 0x10
#define PAGE_EXECUTE_READ 0x20
#define PAGE_EXECUTE_READWRITE 0x40
#define PAGE_EXECUTE_WRITECOPY 0x80
#define PAGE_GUARD 0x100
#define DLL_PROCESS_ATTACH 1
#define DLL_PROCESS_DETACH 0

// set by the test
extern HMODULE g_testSdl;            // what GetModuleHandleW(L"SDL3.dll") gives
extern void* g_testButtonFn;         // what GetProcAddress(sdl, "SDL_GetGamepadButton") gives
extern ULONGLONG g_testNow;          // GetTickCount64
extern HMODULE g_testViceHook;       // what GetModuleHandleW(L"ViceHook.dll") gives
// What VirtualQuery says of an address. The test lists the addresses that are a module's code (base: the module,
// file: its path; read-only, as a module's code is) and those where nothing is any more (gone); everything else is
// the test's own memory: code that is no module's, and can be written.
struct TestRange {
    uintptr_t lo, hi;
    void* base;
    bool gone;
    const wchar_t* file;
    bool readOnly;  // memory that is no module's, and can't be written as it is
};
extern TestRange g_testRanges[64];
extern int g_testRangeCount;
// The pages VirtualAlloc hands out when it isn't told where (the plugin's records): the test gives them back at the
// start of each game it plays.
extern uint8_t* g_testPool;
extern int g_testPoolUsed;
constexpr int kTestPoolPages = 256;
extern int g_testProtects;           // how often VirtualProtect was called

inline ULONGLONG GetTickCount64() { return g_testNow; }
inline void GetSystemInfo(SYSTEM_INFO* si) { si->dwAllocationGranularity = 65536; }
inline LPVOID VirtualAlloc(LPVOID at, size_t size, DWORD, DWORD) {
    if (!at) {  // anywhere: the next page of the pool
        if (size > 4096 || g_testPoolUsed >= kTestPoolPages) return nullptr;
        if (!g_testPool) {
            void* pool = mmap(nullptr, kTestPoolPages * 4096, PROT_READ | PROT_WRITE | PROT_EXEC,
                              MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
            if (pool == MAP_FAILED) return nullptr;
            g_testPool = static_cast<uint8_t*>(pool);
        }
        uint8_t* p = g_testPool + 4096 * g_testPoolUsed++;
        memset(p, 0, 4096);
        return p;
    }
    void* p = mmap(at, size, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED_NOREPLACE,
                   -1, 0);
    return p == MAP_FAILED ? nullptr : p;
}
inline BOOL VirtualFree(LPVOID p, size_t, DWORD) { return munmap(p, 65536) == 0; }
inline BOOL VirtualProtect(LPVOID, size_t, DWORD, DWORD* was) {
    g_testProtects++;
    *was = PAGE_EXECUTE_READ;
    return TRUE;
}
inline size_t VirtualQuery(const void* p, MEMORY_BASIC_INFORMATION* mbi, size_t) {
    const uintptr_t a = reinterpret_cast<uintptr_t>(p);
    mbi->BaseAddress = reinterpret_cast<void*>(a & ~uintptr_t(0xFFF));
    mbi->RegionSize = 0x1000;
    mbi->AllocationBase = nullptr, mbi->State = MEM_COMMIT, mbi->Protect = PAGE_EXECUTE_READWRITE;
    mbi->Type = MEM_PRIVATE;
    for (int i = g_testRangeCount - 1; i >= 0; i--) {  // (the range listed last counts)
        const TestRange& r = g_testRanges[i];
        if (a < r.lo || a >= r.hi) continue;
        if (r.gone) {
            mbi->State = MEM_FREE, mbi->Protect = PAGE_NOACCESS, mbi->Type = 0;
        } else if (r.base) {
            mbi->AllocationBase = r.base, mbi->Type = MEM_IMAGE, mbi->Protect = PAGE_EXECUTE_READ;
        } else if (r.readOnly) {
            mbi->Protect = PAGE_EXECUTE_READ;
        }
        break;
    }
    return sizeof(*mbi);
}
inline DWORD GetModuleFileNameW(HMODULE m, wchar_t* out, DWORD n) {
    for (int i = 0; i < g_testRangeCount; i++) {
        const TestRange& r = g_testRanges[i];
        if (r.base != m || !r.file || wcslen(r.file) >= n) continue;
        wcscpy(out, r.file);
        return static_cast<DWORD>(wcslen(r.file));
    }
    return 0;
}
inline void* GetCurrentProcess() { return nullptr; }
// Reads the plugin's own process: fails where nothing is any more, as the real one does.
inline BOOL ReadProcessMemory(void*, const void* at, void* out, SIZE_T n, SIZE_T* got) {
    MEMORY_BASIC_INFORMATION mbi;
    VirtualQuery(at, &mbi, sizeof(mbi));
    if (mbi.State != MEM_COMMIT) return *got = 0, FALSE;
    memcpy(out, at, n);
    *got = n;
    return TRUE;
}
inline void Sleep(DWORD) {}
inline BOOL FlushInstructionCache(void*, const void*, size_t) { return TRUE; }
inline LONG64 InterlockedCompareExchange64(volatile LONG64* d, LONG64 x, LONG64 c) {
    return __sync_val_compare_and_swap(d, c, x);
}
inline HMODULE GetModuleHandleW(const wchar_t* name) {
    if (wcscmp(name, L"ViceHook.dll") == 0) return g_testViceHook;
    return wcscmp(name, L"SDL3.dll") == 0 ? g_testSdl : nullptr;
}
inline void* GetProcAddress(HMODULE m, const char* name) {
    return m && m == g_testSdl && strcmp(name, "SDL_GetGamepadButton") == 0 ? g_testButtonFn : nullptr;
}
inline BOOL DisableThreadLibraryCalls(HMODULE) { return TRUE; }
