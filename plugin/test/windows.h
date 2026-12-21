// A stand-in for <windows.h> with just what ViceBike.cpp uses, over POSIX, so its hook code can be tested on
// Linux (plugin/test/hook_test.cpp). Memory calls map to mmap; the rest is enough for the tests.
#pragma once
#include <stdint.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

typedef int BOOL;
typedef unsigned long DWORD;
typedef long LONG;
typedef long long LONG64;
typedef unsigned long long ULONGLONG;
typedef void* LPVOID;
typedef void* HMODULE;
typedef struct { DWORD dwAllocationGranularity; } SYSTEM_INFO;
#define TRUE 1
#define FALSE 0
#define APIENTRY
#define MEM_RESERVE 0x2000
#define MEM_COMMIT 0x1000
#define MEM_RELEASE 0x8000
#define PAGE_EXECUTE_READWRITE 0x40
#define PAGE_EXECUTE_READ 0x20
#define DLL_PROCESS_ATTACH 1
#define DLL_PROCESS_DETACH 0

// set by the test
extern HMODULE g_testSdl;            // what GetModuleHandleW(L"SDL3.dll") gives
extern void* g_testButtonFn;         // what GetProcAddress(sdl, "SDL_GetGamepadButton") gives
extern ULONGLONG g_testNow;          // GetTickCount64
extern HMODULE g_testViceShift;      // what GetModuleHandleW(L"ViceShift.asi") gives

inline ULONGLONG GetTickCount64() { return g_testNow; }
inline void GetSystemInfo(SYSTEM_INFO* si) { si->dwAllocationGranularity = 65536; }
inline LPVOID VirtualAlloc(LPVOID at, size_t size, DWORD, DWORD) {
    void* p = mmap(at, size, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED_NOREPLACE,
                   -1, 0);
    return p == MAP_FAILED ? nullptr : p;
}
inline BOOL VirtualFree(LPVOID p, size_t, DWORD) { return munmap(p, 65536) == 0; }
inline BOOL VirtualProtect(LPVOID, size_t, DWORD, DWORD* was) { *was = PAGE_EXECUTE_READWRITE; return TRUE; }
inline void* GetCurrentProcess() { return nullptr; }
inline BOOL FlushInstructionCache(void*, const void*, size_t) { return TRUE; }
inline LONG64 InterlockedCompareExchange64(volatile LONG64* d, LONG64 x, LONG64 c) {
    return __sync_val_compare_and_swap(d, c, x);
}
inline HMODULE GetModuleHandleW(const wchar_t* name) {
    if (wcscmp(name, L"ViceShift.asi") == 0) return g_testViceShift;
    return wcscmp(name, L"SDL3.dll") == 0 ? g_testSdl : nullptr;
}
inline void* GetProcAddress(HMODULE m, const char* name) {
    return m == g_testSdl && strcmp(name, "SDL_GetGamepadButton") == 0 ? g_testButtonFn : nullptr;
}
inline BOOL DisableThreadLibraryCalls(HMODULE) { return TRUE; }
