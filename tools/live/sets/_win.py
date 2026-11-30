"""The desktop's own Windows state for the screen-share set (l6), read with ctypes from the runner (it runs on the desktop): how long since
the last input (GetLastInputInfo: James's OK covers injecting only while he isn't using the desktop), the pointer, which window is where and in
front, a key's state, a window's visible frame (DWM: what a browser captures), and the two things only the sharer's own hand does: a mouse
move (untagged, so StudioSync's hook reads it as the sharer's) and Ctrl+Alt+Esc. Physical pixels throughout (per-monitor aware)."""
import ctypes, time
from ctypes import wintypes as W

u32 = ctypes.WinDLL("user32", use_last_error=True)
dwm = ctypes.WinDLL("dwmapi")
try:
    u32.SetThreadDpiAwarenessContext.restype = ctypes.c_void_p
    u32.SetThreadDpiAwarenessContext(ctypes.c_void_p(-4))  # (per-monitor v2, as the extension's own calls)
except AttributeError:
    pass
u32.WindowFromPoint.restype = W.HWND
u32.WindowFromPoint.argtypes = [W.POINT]
u32.GetAncestor.restype = W.HWND
u32.GetAncestor.argtypes = [W.HWND, ctypes.c_uint]
u32.GetForegroundWindow.restype = W.HWND
u32.GetWindow.restype = W.HWND
u32.GetWindow.argtypes = [W.HWND, ctypes.c_uint]


class _LII(ctypes.Structure):
    _fields_ = [("cbSize", ctypes.c_uint), ("dwTime", ctypes.c_uint)]


def idle_s():
    """Seconds since the last input on this computer (anyone's: a person's, Synergy's, or an injected one)."""
    l = _LII(ctypes.sizeof(_LII), 0)
    u32.GetLastInputInfo(ctypes.byref(l))
    return ((ctypes.windll.kernel32.GetTickCount() - l.dwTime) & 0xFFFFFFFF) / 1000.0


def cursor():
    p = W.POINT()
    u32.GetCursorPos(ctypes.byref(p))
    return p.x, p.y


def set_cursor(x, y):
    u32.SetCursorPos(int(x), int(y))


def title(h):
    b = ctypes.create_unicode_buffer(256)
    u32.GetWindowTextW(h, b, 256)
    return b.value


def root_at(x, y):
    """The top-level window under a screen point (its handle as an int, or 0)."""
    h = u32.WindowFromPoint(W.POINT(int(x), int(y)))
    r = u32.GetAncestor(h, 2) if h else None  # (GA_ROOT)
    return int(r or 0)


def foreground():
    return int(u32.GetForegroundWindow() or 0)


def key_down(vk):
    return bool(u32.GetAsyncKeyState(vk) & 0x8000)


def frame(h):
    """A window's visible frame (DWMWA_EXTENDED_FRAME_BOUNDS, without Windows' invisible borders) -> (l, t, w, h)."""
    r = W.RECT()
    if dwm.DwmGetWindowAttribute(W.HWND(h), 9, ctypes.byref(r), ctypes.sizeof(r)) != 0:
        u32.GetWindowRect(W.HWND(h), ctypes.byref(r))
    return r.left, r.top, r.right - r.left, r.bottom - r.top


def is_window(h):
    return bool(u32.IsWindow(W.HWND(h)))


ULONG_PTR = ctypes.c_size_t


class _MI(ctypes.Structure):
    _fields_ = [("dx", ctypes.c_long), ("dy", ctypes.c_long), ("mouseData", ctypes.c_ulong), ("dwFlags", ctypes.c_ulong), ("time", ctypes.c_ulong), ("dwExtraInfo", ULONG_PTR)]


class _KI(ctypes.Structure):
    _fields_ = [("wVk", ctypes.c_ushort), ("wScan", ctypes.c_ushort), ("dwFlags", ctypes.c_ulong), ("time", ctypes.c_ulong), ("dwExtraInfo", ULONG_PTR)]


class _U(ctypes.Union):
    _fields_ = [("mi", _MI), ("ki", _KI), ("pad", ctypes.c_byte * 32)]


class _IN(ctypes.Structure):
    _fields_ = [("type", ctypes.c_ulong), ("u", _U)]


RC_MAGIC = 0x53535243  # (the extension's tag on every event it injects: extension/remotectl.h)
L6_TAG = 0x4C365243    # (this set's own injections: not RC_MAGIC, so the extension's hook still reads them as the sharer's own hand)


# ---- whose input it was: a low-level hook in this process sees every event's tag --------------------------------------------------------
class _KB(ctypes.Structure):
    _fields_ = [("vk", ctypes.c_ulong), ("scan", ctypes.c_ulong), ("flags", ctypes.c_ulong), ("time", ctypes.c_ulong), ("extra", ULONG_PTR)]


class _MS(ctypes.Structure):
    _fields_ = [("x", ctypes.c_long), ("y", ctypes.c_long), ("data", ctypes.c_ulong), ("flags", ctypes.c_ulong), ("time", ctypes.c_ulong), ("extra", ULONG_PTR)]


_HOOKPROC = ctypes.WINFUNCTYPE(ctypes.c_ssize_t, ctypes.c_int, W.WPARAM, W.LPARAM)
u32.CallNextHookEx.restype = ctypes.c_ssize_t
u32.CallNextHookEx.argtypes = [ctypes.c_void_p, ctypes.c_int, W.WPARAM, W.LPARAM]
u32.SetWindowsHookExW.restype = ctypes.c_void_p
u32.SetWindowsHookExW.argtypes = [ctypes.c_int, _HOOKPROC, ctypes.c_void_p, ctypes.c_ulong]
seen = {"ours": 0.0, "foreign": 0.0, "any": 0.0, "n_ours": 0, "n_foreign": 0, "kinds": {}}
_hook = {"on": False}


def _record(extra, injected):
    t = time.time()
    seen["any"] = t
    if extra in (RC_MAGIC, L6_TAG):
        seen["ours"] = t
        seen["n_ours"] += 1
    else:  # (a person's hand, or another program's injection: Synergy, RustDesk ... all count as someone else)
        seen["foreign"] = t
        seen["n_foreign"] += 1
        k = "injected" if injected else "physical"
        seen["kinds"][k] = seen["kinds"].get(k, 0) + 1


def _kb(code, wp, lp):
    if code == 0:
        k = ctypes.cast(lp, ctypes.POINTER(_KB)).contents
        _record(k.extra, bool(k.flags & 0x10))
    return u32.CallNextHookEx(None, code, wp, lp)


def _ms(code, wp, lp):
    if code == 0:
        m = ctypes.cast(lp, ctypes.POINTER(_MS)).contents
        _record(m.extra, bool(m.flags & 0x01))
    return u32.CallNextHookEx(None, code, wp, lp)


_procs = (_HOOKPROC(_kb), _HOOKPROC(_ms))  # (kept: a collected callback would crash the hook)


def start_watch():
    """Low-level keyboard and mouse hooks on a thread of this process, for as long as it runs: -> True once they're in. Each event's tag says
    whose it was (seen). Only this process's own thread pumps them; the callbacks just note the time."""
    if _hook["on"]:
        return True
    import threading
    ready = threading.Event()

    def run():
        k32 = ctypes.windll.kernel32
        k32.GetModuleHandleW.restype = ctypes.c_void_p
        mod = k32.GetModuleHandleW(None)
        hk = u32.SetWindowsHookExW(13, _procs[0], mod, 0)  # (WH_KEYBOARD_LL)
        hm = u32.SetWindowsHookExW(14, _procs[1], mod, 0)  # (WH_MOUSE_LL)
        _hook["on"] = bool(hk and hm)
        ready.set()
        msg = W.MSG()
        while u32.GetMessageW(ctypes.byref(msg), None, 0, 0) > 0:
            pass
    threading.Thread(target=run, daemon=True, name="l6-input-watch").start()
    ready.wait(5)
    return _hook["on"]


def last_input():
    """When the last input on this computer was (time.time()), anyone's."""
    return time.time() - idle_s()


def _send(*ins):
    arr = (_IN * len(ins))(*ins)
    return u32.SendInput(len(ins), arr, ctypes.sizeof(_IN))


def own_mouse_move(dx, dy):
    """A relative move tagged as this set's (not the extension's RC_MAGIC): what the sharer's own hand on the mouse looks like to the extension's hook."""
    i = _IN(0)
    i.u.mi = _MI(int(dx), int(dy), 0, 0x0001, 0, L6_TAG)
    return _send(i)


def own_keys(vks, hold=0.25):
    """The sharer's own keys (virtual-key codes) pressed in order, held `hold` s, let go in reverse."""
    downs = [_IN(1) for _ in vks]
    for i, vk in zip(downs, vks):
        i.u.ki = _KI(vk, 0, 0, 0, L6_TAG)
    _send(*downs)
    time.sleep(hold)
    ups = [_IN(1) for _ in vks]
    for i, vk in zip(ups, reversed(vks)):
        i.u.ki = _KI(vk, 0, 0x0002, 0, L6_TAG)
    _send(*ups)


VK_SHIFT, VK_CONTROL, VK_MENU, VK_ESCAPE, VK_LBUTTON = 0x10, 0x11, 0x12, 0x1B, 0x01
