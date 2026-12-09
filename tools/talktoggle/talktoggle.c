// talktoggle.exe — Keizaal Online's push-to-talk as a toggle: one press of a toggle holds the talk key or button down,
// the next press releases it. Runs in the game's Wine prefix next to Keizaal's launcher (scripts/keizaal.sh starts it):
//   talktoggle.exe [TOGGLE… TALK]   F1…F12, a letter, MB (the mouse's middle button) or X1 / X2 (back / forward); the last one is
//                                   the talk key Keizaal listens to. Default: F3 V (Keizaal binds F1, F2 and F6 already)
// Low-level hooks only see input going to Wine windows, so other Mac apps keep the toggles, and the held key or button
// is injected like a real one (DirectInput, raw input and hooks all see it). It swallows the toggles and flips the talk
// key's real state; leaving the game (Cmd+Tab) ends the talk, and back in it a second press is needed.
// It exits (releasing the key) once neither Keizaal's launcher nor Skyrim runs. One instance per prefix.
#include <windows.h>
#include <tlhelp32.h>
#include <stdio.h>
#include <ctype.h>

static UINT toggles[8] = { VK_F3 }, talkVk = 'V';
static int toggleCount = 1;
static DWORD mainThread;
#define WM_FLIP (WM_APP + 1)

static UINT parseKey(const char *s) {
    int n;
    if ((s[0] == 'M' || s[0] == 'm') && (s[1] == 'B' || s[1] == 'b') && !s[2]) return VK_MBUTTON;
    if ((s[0] == 'X' || s[0] == 'x') && (s[1] == '1' || s[1] == '2') && !s[2]) return s[1] == '1' ? VK_XBUTTON1 : VK_XBUTTON2;
    if ((s[0] == 'F' || s[0] == 'f') && sscanf(s + 1, "%d", &n) == 1 && n >= 1 && n <= 12) return VK_F1 + n - 1;
    if (s[0] && !s[1] && isalnum((unsigned char)s[0])) return (UINT)toupper((unsigned char)s[0]);
    return 0;
}

static BOOL isMouse(UINT vk) { return vk == VK_MBUTTON || vk == VK_XBUTTON1 || vk == VK_XBUTTON2; }

static BOOL isToggle(UINT vk) {
    for (int i = 0; i < toggleCount; i++) if (toggles[i] == vk) return TRUE;
    return FALSE;
}

static void sendTalk(BOOL down) {
    INPUT in = {0};
    if (isMouse(talkVk)) {
        in.type = INPUT_MOUSE;
        if (talkVk == VK_MBUTTON) in.mi.dwFlags = down ? MOUSEEVENTF_MIDDLEDOWN : MOUSEEVENTF_MIDDLEUP;
        else {
            in.mi.mouseData = talkVk == VK_XBUTTON1 ? XBUTTON1 : XBUTTON2;
            in.mi.dwFlags = down ? MOUSEEVENTF_XDOWN : MOUSEEVENTF_XUP;
        }
    } else {
        in.type = INPUT_KEYBOARD;
        in.ki.wVk = (WORD)talkVk;
        in.ki.wScan = (WORD)MapVirtualKeyA(talkVk, MAPVK_VK_TO_VSC);
        in.ki.dwFlags = down ? 0 : KEYEVENTF_KEYUP;
    }
    SendInput(1, &in, sizeof in);
}

// A toggle is swallowed; the flip runs outside the hook (SendInput from here would re-enter it). Held keys repeat
// their key-down: only the first one flips.
static void toggled(BOOL down, BOOL *pressed) {
    if (down && !*pressed) PostThreadMessageA(mainThread, WM_FLIP, 0, 0);
    *pressed = down;
}

static LRESULT CALLBACK keyHook(int code, WPARAM wp, LPARAM lp) {
    const KBDLLHOOKSTRUCT *k = (const KBDLLHOOKSTRUCT *)lp;
    if (code == HC_ACTION && !(k->flags & LLKHF_INJECTED) && isToggle(k->vkCode)) {
        static BOOL pressed;
        toggled(wp == WM_KEYDOWN || wp == WM_SYSKEYDOWN, &pressed);
        return 1;
    }
    return CallNextHookEx(NULL, code, wp, lp);
}

static LRESULT CALLBACK mouseHook(int code, WPARAM wp, LPARAM lp) {
    const MSLLHOOKSTRUCT *m = (const MSLLHOOKSTRUCT *)lp;
    UINT vk = wp == WM_MBUTTONDOWN || wp == WM_MBUTTONUP ? VK_MBUTTON
            : wp == WM_XBUTTONDOWN || wp == WM_XBUTTONUP ? (HIWORD(m->mouseData) == XBUTTON1 ? VK_XBUTTON1 : VK_XBUTTON2) : 0;
    if (code == HC_ACTION && vk && !(m->flags & LLMHF_INJECTED) && isToggle(vk)) {
        static BOOL pressed;
        toggled(wp == WM_MBUTTONDOWN || wp == WM_XBUTTONDOWN, &pressed);
        return 1;
    }
    return CallNextHookEx(NULL, code, wp, lp);
}

static BOOL talkDown(void) { return (GetAsyncKeyState(talkVk) & 0x8000) != 0; }

static BOOL running(const char *const names[], int count) {
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    PROCESSENTRY32 p = { .dwSize = sizeof p };
    BOOL found = FALSE;
    for (BOOL ok = Process32First(snap, &p); ok && !found; ok = Process32Next(snap, &p))
        for (int i = 0; i < count; i++) if (!lstrcmpiA(p.szExeFile, names[i])) found = TRUE;
    CloseHandle(snap);
    return found;
}

int main(int argc, char **argv) {
    if (argc > 2) {
        toggleCount = 0;
        for (int i = 1; i < argc - 1 && toggleCount < 8; i++) if (parseKey(argv[i])) toggles[toggleCount++] = parseKey(argv[i]);
        if (parseKey(argv[argc - 1])) talkVk = parseKey(argv[argc - 1]);
        if (!toggleCount) { fprintf(stderr, "talktoggle: no toggle key\n"); return 2; }
    }
    CreateMutexA(NULL, FALSE, "SkyrimMT-talktoggle");
    if (GetLastError() == ERROR_ALREADY_EXISTS) return 0;
    mainThread = GetCurrentThreadId();
    BOOL keys = FALSE, mouse = FALSE;
    for (int i = 0; i < toggleCount; i++) { if (isMouse(toggles[i])) mouse = TRUE; else keys = TRUE; }
    HHOOK kh = keys ? SetWindowsHookExA(WH_KEYBOARD_LL, keyHook, GetModuleHandleA(NULL), 0) : NULL;
    HHOOK mh = mouse ? SetWindowsHookExA(WH_MOUSE_LL, mouseHook, GetModuleHandleA(NULL), 0) : NULL;
    if ((keys && !kh) || (mouse && !mh)) { fprintf(stderr, "talktoggle: no input hook (%lu)\n", GetLastError()); return 1; }
    static const char *const keizaal[] = { "keizaal-online.exe", "SkyrimSE.exe" };
    SetTimer(NULL, 0, 5000, NULL);
    printf("talktoggle: %d toggle(s), first %#x, hold %#x\n", toggleCount, toggles[0], talkVk); fflush(stdout);
    MSG m;
    int idle = 0;   // timer ticks without Keizaal: started before its launcher, so allow it a minute to appear
    while (GetMessageA(&m, NULL, 0, 0) > 0) {
        if (m.message == WM_FLIP) sendTalk(!talkDown());
        else if (m.message == WM_TIMER) idle = running(keizaal, 2) ? -1 : (idle < 0 ? 99 : idle + 1);
        if (idle >= 12) break;
    }
    if (talkDown()) sendTalk(FALSE);
    if (kh) UnhookWindowsHookEx(kh);
    if (mh) UnhookWindowsHookEx(mh);
    return 0;
}
