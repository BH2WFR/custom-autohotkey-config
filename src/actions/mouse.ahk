class MouseController {
    __New(settings, actions) {
        this.Settings := settings
        this.Actions := actions
        this.Enabled := true
        this.MiddleKeyEnabled := false
        this.ScrollKeysEnabled := false
        this.Held := Map()
        this.MiddleDown := false
    }

    CanHandle(key, *) => this.Held.Has(key) || (this.Enabled && (key == "F2" ? this.MiddleKeyEnabled : this.ScrollKeysEnabled))
    IsHeld(key, *) => this.Held.Has(key)
    TransparencyEnabled(*) => this.Enabled && this.Settings.winWheelTransparency

    MiddleKeyDown(key, *) {
        if this.Held.Has(key)
            return
        this.Held[key] := "middle"
        this.MiddleDown := true
        this.Actions.Middle(true)
    }

    ScrollKeyDown(key, direction, *) {
        if this.Held.Has(key)
            return
        this.Held[key] := "scroll"
        this.Actions.Scroll(direction)
    }

    KeyUp(key, *) {
        if this.Held.Has(key) && this.Held.Delete(key) == "middle"
            this.ReleaseMiddle()
    }

    ReleaseMiddle() {
        if this.MiddleDown {
            this.Actions.Middle(false)
            this.MiddleDown := false
        }
    }

    ToggleMiddleKey(*) {
        this.MiddleKeyEnabled := !this.MiddleKeyEnabled
        if !this.MiddleKeyEnabled
            this.ReleaseMiddle()
    }

    ToggleScrollKeys(*) => this.ScrollKeysEnabled := !this.ScrollKeysEnabled

    SetEnabled(enabled) {
        this.Enabled := !!enabled
        if !enabled
            this.ReleaseMiddle()
    }

    WheelAction(accumulator, key, route, action, *) {
        previous := Critical("On")
        try {
            count := this.Settings.wheelActionDeltaAdaptation ? accumulator.Take(key, A_EventInfo, route) : 1
            if count
                action.Call(count)
        } finally Critical(previous)
    }

    CanMapScroll(horizontal, *) => this.Enabled && ((horizontal && this.Settings.reverseHorizontal)
        || (this.Settings.windowWheelDeltaAdaptation && MouseSender.ExternalScrollTarget()))

    MapScroll(accumulator, key, horizontal, *) {
        previous := Critical("On")
        try {
            delta := A_EventInfo
            count := 1
            if this.Settings.windowWheelDeltaAdaptation && (target := MouseSender.ExternalScrollTarget()) {
                ; Ctrl+滚轮缩放等操作不能沿用普通滚动留下的余量。
                route := "scroll/" GetKeyState("Ctrl") GetKeyState("Shift") GetKeyState("Alt")
                    . (GetKeyState("LWin") || GetKeyState("RWin"))
                count := accumulator.Take(key, delta, route, target)
                delta := WheelAccumulator.DeltaPerNotch
            }
            if key == "WheelDown" || key == "WheelLeft"
                delta := -delta
            if horizontal && this.Settings.reverseHorizontal
                delta := -delta
            loop count
                this.Actions.ScrollDelta(horizontal, delta)
        } finally Critical(previous)
    }

    ResetInput() {
        this.ReleaseMiddle()
        for key in this.Held.Clone() {
            if !GetKeyState(key, "P")
                this.KeyUp(key)
        }
    }

    Stop() {
        this.ReleaseMiddle()
        this.Held.Clear()
    }
}
