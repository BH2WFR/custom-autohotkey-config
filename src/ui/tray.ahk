; 菜单视图只接收条目、命令和状态查询，不访问 App 或配置。
class TrayView {
    __New(root, items, paused, disabled := unset) {
        this.Root := root
        this.Paused := paused
        this.Entries := Map()
        A_TrayMenu.Delete()
        this.Build(A_TrayMenu, items, IsSet(disabled) ? disabled : Map())
        ; AddStandard 保留原生 Open 作为双击默认动作。
        A_TrayMenu.ClickCount := 2
        this.Refresh()
    }

    Build(targetMenu, items, disabled) {
        anyEnabled := false
        for item in items {
            if !IsObject(item) {
                targetMenu.Add()
                continue
            }
            if item.HasOwnProp("Standard") {
                targetMenu.AddStandard()
                anyEnabled := true
                continue
            }
            if item.HasOwnProp("Heading") {
                targetMenu.Add(item.Heading, (*) => 0)
                targetMenu.Disable(item.Heading)
                continue
            }
            if item.HasOwnProp("Items") {
                child := Menu()
                enabled := this.Build(child, item.Items, disabled)
                targetMenu.Add(item.Label, child)
            } else {
                enabled := !disabled.Has(item.Id)
                this.Entries[item.Id] := {Menu: targetMenu, Item: item}
                targetMenu.Add(item.Label, ObjBindMethod(this, "Invoke", item.Id), item.HasOwnProp("Radio") ? "Radio" : "")
            }
            if enabled
                anyEnabled := true
            else
                targetMenu.Disable(item.Label)
            if item.HasOwnProp("Icon") {
                icon := RegExMatch(item.Icon, "i)^(?:[a-z]:[\\/]|\\\\)") ? item.Icon : this.Root "\res\" item.Icon
                targetMenu.SetIcon(item.Label, icon, item.HasOwnProp("IconIndex") ? item.IconIndex : 1)
            }
        }
        return anyEnabled
    }

    Disable(id) {
        entry := this.Entries[id]
        entry.Menu.Disable(entry.Item.Label)
    }

    Invoke(id, *) {
        try this.Entries[id].Item.Action.Call()
        catch as err
            MsgBox(err.Message, this.Entries[id].Item.Label, "Iconx")
        finally this.Refresh()
    }

    Refresh() {
        for entry in this.Entries {
            item := this.Entries[entry].Item
            menu := this.Entries[entry].Menu
            if item.HasOwnProp("Checked") {
                if item.Checked.Call()
                    menu.Check(item.Label)
                else
                    menu.Uncheck(item.Label)
            }
        }
        paused := this.Paused.Call()
        ; 不冻结图标，让 AHK 原生 Suspend/Pause 自动显示状态图标。
        TraySetIcon(this.Root "\res\" (paused ? "MainSuspend.ico" : "MainIcon.ico"),, false)
        A_IconTip := "Custom Autohotkey Config" (paused ? " · 已暂停" : "")
    }
}
