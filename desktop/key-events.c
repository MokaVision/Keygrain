#include <stdio.h>
#include <stdlib.h>

static void stroke(unsigned int key, int released) {
    printf("%u %d\n", key, released);
    fflush(stdout);
}

#ifdef _WIN32
#include <windows.h>

static DWORD WINAPI watch_parent(LPVOID handle) {
    WaitForSingleObject((HANDLE)handle, INFINITE);
    ExitProcess(0);
    return 0;
}

static LRESULT CALLBACK keyboard_window(HWND window, UINT message, WPARAM wparam, LPARAM lparam) {
    if (message == WM_INPUT) {
        RAWINPUT input;
        UINT size = sizeof(input);
        if (GetRawInputData((HRAWINPUT)lparam, RID_INPUT, &input, &size, sizeof(RAWINPUTHEADER)) != (UINT)-1 &&
                input.header.dwType == RIM_TYPEKEYBOARD && input.data.keyboard.MakeCode &&
                input.data.keyboard.VKey != 255) {
            RAWKEYBOARD keyboard = input.data.keyboard;
            unsigned int code = keyboard.MakeCode;
            if (keyboard.Flags & RI_KEY_E0) code |= 0x100;
            if (keyboard.Flags & RI_KEY_E1) code |= 0x200;
            stroke(code, (keyboard.Flags & RI_KEY_BREAK) != 0);
        }
    }
    return DefWindowProcW(window, message, wparam, lparam);
}

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    HANDLE parent = OpenProcess(SYNCHRONIZE, FALSE, strtoul(argv[1], NULL, 10));
    if (!parent) return 1;
    HANDLE watcher = CreateThread(NULL, 0, watch_parent, parent, 0, NULL);
    if (!watcher) return 1;
    CloseHandle(watcher);
    const wchar_t *name = L"KeygrainRawInput";
    HINSTANCE instance = GetModuleHandleW(NULL);
    WNDCLASSW window_class = {0};
    window_class.lpfnWndProc = keyboard_window;
    window_class.hInstance = instance;
    window_class.lpszClassName = name;
    if (!RegisterClassW(&window_class)) return 1;
    HWND window = CreateWindowExW(0, name, name, 0, 0, 0, 0, 0, NULL, NULL, instance, NULL);
    if (!window) return 1;
    RAWINPUTDEVICE keyboard = {0x01, 0x06, RIDEV_INPUTSINK, window};
    if (!RegisterRawInputDevices(&keyboard, 1, sizeof(keyboard))) return 1;
    puts("ready");
    fflush(stdout);
    MSG message;
    while (GetMessageW(&message, NULL, 0, 0) > 0) DispatchMessageW(&message);
    return 0;
}

#else
#include <X11/Xlib.h>
#include <X11/extensions/record.h>
#include <signal.h>
#include <sys/prctl.h>
#include <unistd.h>

static void keyboard_event(XPointer context, XRecordInterceptData *event) {
    (void)context;
    if (event->category == XRecordStartOfData) {
        puts("ready");
        fflush(stdout);
    } else if (event->category == XRecordFromServer) {
        for (unsigned long offset = 0; offset + 32 <= event->data_len * 4; offset += 32) {
            unsigned int type = event->data[offset];
            unsigned int key = event->data[offset + 1];
            // The standard Xorg evdev keycodes add eight to Linux's key numbers.
            if (key >= 8 && (type == KeyPress || type == KeyRelease)) stroke(key - 8, type == KeyRelease);
        }
    }
    XRecordFreeData(event);
}

int main(void) {
    if (prctl(PR_SET_PDEATHSIG, SIGTERM) != 0 || getppid() == 1) return 1;
    Display *control = XOpenDisplay(NULL);
    Display *events = XOpenDisplay(NULL);
    if (!control || !events) return 1;
    int major, minor;
    if (!XRecordQueryVersion(control, &major, &minor)) return 1;
    XRecordRange *range = XRecordAllocRange();
    if (!range) return 1;
    range->device_events.first = KeyPress;
    range->device_events.last = KeyRelease;
    XRecordClientSpec clients = XRecordAllClients;
    XRecordContext record = XRecordCreateContext(control, 0, &clients, 1, &range, 1);
    XFree(range);
    XSync(control, False);
    if (!record) return 1;
    return XRecordEnableContext(events, record, keyboard_event, NULL) ? 0 : 1;
}
#endif
