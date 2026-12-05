class MouseSender {
    static PointSize := 8
    ; AutoHotkey v2 keyboard_mouse.h 中的 KEY_IGNORE_LEVEL(0)，与 SendLevel(0) 相同。
    static SendLevelZero := 0xFFC3D44D
    __New(sender) {
        this.Sender := sender
    }

    Middle(down) => this.Sender.Send(down ? "{MButton down}" : "{MButton up}")
    Scroll(direction, count := 1) => this.Sender.Send("{" direction " " count "}")
    ScrollDelta(horizontal, delta) {
        ; 保留修饰键，由 Windows 按正常滚轮路由选择接收窗口。
        DllCall("mouse_event", "UInt", horizontal ? 0x1000 : 0x0800, "UInt", 0, "UInt", 0,
            "Int", delta, "UPtr", MouseSender.SendLevelZero)
    }

    static ExternalScrollTarget() {
        static ownPid := DllCall("GetCurrentProcessId", "UInt")
        ; SPI_GETMOUSEWHEELROUTING：关闭悬停滚动时由前台窗口接收。
        routing := 0
        if !DllCall("SystemParametersInfoW", "UInt", 0x201C, "UInt", 0, "UInt*", &routing, "UInt", 0)
            return 0
        if routing == 0
            hwnd := WinExist("A")
        else {
            ; 混合模式也可能路由到前台桌面应用，保留本进程窗口的原始输入。
            if routing == 1 && WinActive("ahk_pid " ownPid)
                return 0
            MouseGetPos(,, &hwnd)
        }
        pid := 0
        if hwnd
            DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "UInt*", &pid)
        return pid && pid != ownPid ? hwnd : 0
    }
    ScrollUnmodified(direction, count := 1) => this.Sender.SendChord("{" direction " " count "}")
    Click(button, *) => this.Sender.Send("{" button "}")
    Move(dx, dy, *) {
        point := Buffer(MouseSender.PointSize)
        if !DllCall("GetPhysicalCursorPos", "Ptr", point)
            throw OSError()
        if !DllCall("SetPhysicalCursorPos", "Int", NumGet(point, 0, "Int") + dx,
            "Int", NumGet(point, 4, "Int") + dy)
            throw OSError()
    }
}
