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


def _send(*ins):
    arr = (_IN * len(ins))(*ins)
    return u32.SendInput(len(ins), arr, ctypes.sizeof(_IN))


def own_mouse_move(dx, dy):
    """A relative move with no tag: what the sharer's own hand on the mouse looks like to the extension's hook."""
    i = _IN(0)
    i.u.mi = _MI(int(dx), int(dy), 0, 0x0001, 0, 0)
    return _send(i)


def own_keys(vks, hold=0.25):
    """The sharer's own keys (virtual-key codes) pressed in order, held `hold` s, let go in reverse."""
    downs = [_IN(1) for _ in vks]
    for i, vk in zip(downs, vks):
        i.u.ki = _KI(vk, 0, 0, 0, 0)
    _send(*downs)
    time.sleep(hold)
    ups = [_IN(1) for _ in vks]
    for i, vk in zip(ups, reversed(vks)):
        i.u.ki = _KI(vk, 0, 0x0002, 0, 0)
    _send(*ups)


VK_SHIFT, VK_CONTROL, VK_MENU, VK_ESCAPE, VK_LBUTTON = 0x10, 0x11, 0x12, 0x1B, 0x01
