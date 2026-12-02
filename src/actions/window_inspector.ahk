; 把触发时的窗口身份交给 PersonalScripts；托盘用零句柄打开空白查看器。
class WindowInspectorActions {
    static Arguments(context := unset) {
        hwnd := IsSet(context) ? context.Hwnd : 0
        return ["--startup-window", hwnd, hwnd ? WinGetPID(hwnd) : 0]
    }
}
