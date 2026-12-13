; 组装配置、热键系统与托盘。
class App {
    static Start(directory := AppSettings.GetDirectory(), root := A_ScriptDir,
        startupDir := A_Startup, programsDir := A_Programs) {
        this.Root := root
        this.ConfigDirectory := directory
        SetWorkingDir(root)
        FileEncoding("UTF-8")
        A_MenuMaskKey := "vkE8"
        Thread("Interrupt", 0)
        TraySetIcon(root "\res\MainBusy.ico",, false)
        A_IconTip := "Custom Autohotkey Config · 启动中"
        this.Config := Config.Manager("settings.json", directory)
        this.Settings := this.Config.Register(AppSettings.Keyboard(), "Keyboard")
        this.MouseSettings := this.Config.Register(AppSettings.Mouse(), "Mouse")
        this.WindowSettings := this.Config.Register(AppSettings.Window(), "Window")
        this.PythonSettings := this.Config.Register(AppSettings.Python(), "Python")
        this.PersonalScriptsSettings := this.Config.Register(AppSettings.PersonalScripts(), "PersonalScripts")
        this.RemoteSettings := this.Config.Register(AppSettings.RemoteDesktop(), "RemoteDesktop")
        this.ImeSettings := this.Config.Register(AppSettings.IME(), "IME")
        this.Config.LoadAll()
        scriptsRoot := PersonalScripts.FindRoot(this.PersonalScriptsSettings.launcherPath)
        this.Python := PythonRuntime(this.PythonSettings.condaEnvironment, this.PythonSettings.condaPath,
            scriptsRoot, this.PythonSettings.preferBundled)
        fellBack := this.PythonSettings.preferBundled && !this.Python.Bundled && this.Python.Executable != ""
        if fellBack
            this.PythonSettings.preferBundled := 0
        this.Autorun := AppShortcut(root, startupDir)
        this.StartMenuShortcut := AppShortcut(root, programsDir)
        this.Tooltip := TooltipPresenter()
        this.Errors := RuntimeErrors(this.Tooltip)
        this.State := LayerState()
        this.Registry := HotkeyRegistry(ObjBindMethod(HotkeyBindings, "MatchesApp", this.Settings))
        this.Sender := KeyboardSender()
        this.ImeApi := ImeApi()
        this.Ime := ImeActions(this.ImeSettings, this.ImeApi, this.Sender, this.Tooltip)
        this.Diagnostics := HotkeyDiagnostics(this.Tooltip)
        this.Anki := AnkiStyles(this.Sender, this.Tooltip)
        this.MouseSender := MouseSender(this.Sender)
        this.Clipboard := ClipboardService(this.Sender)
        this.PersonalTools := PersonalScripts(scriptsRoot, this.Python,
            ObjBindMethod(ApplicationActions, "OfferPersonalScriptsInstall"), ObjBindMethod(this.Tooltip, "ShowLaunching"))
        this.Typer := TextTyper(this.Sender, this.ImeApi)
        this.Editor := TextEditor(this.Sender, this.Clipboard)
        this.ClipboardActions := ClipboardActions(this.Clipboard, this.Typer, this.Sender, this.Tooltip)
        this.TextActions := TextActions(this.Editor, this.Clipboard, this.Sender, this.Tooltip)
        this.Pointer := PointerActions(this.MouseSender, this.MouseSettings)
        clipboardTools := ClipboardToolActions(this.Clipboard)
        argumentsFor := Map(
            "keyboard", ObjBindMethod(this, "ScreenKeyboardArguments"),
            "windowInspector", ObjBindMethod(WindowInspectorActions, "Arguments"),
            "unicodeInspector", ObjBindMethod(clipboardTools, "Arguments", true),
            "textProcessor", ObjBindMethod(clipboardTools, "Arguments", false),
            "solidMask", (*) => ["--solid"], "hollowMask", (*) => ["--hollow"])
        this.ToolCommands := Map()
        for id in PersonalScripts.Tools
            this.ToolCommands[id] := this.PersonalTools.Command(id, argumentsFor.Get(id, 0))
        this.Windows := WindowActions(this.Tooltip, this.WindowSettings)
        this.Keys := KeyboardActions(this.Sender, this.Tooltip)
        this.PathActions := PathMenuActions(this.Tooltip, ObjBindMethod(ShellTools, "Open"))
        this.Wheel := WheelActions(this.MouseSender, this.Sender, this.Tooltip, this.MouseSettings)
        this.Touchpad := TouchpadActions(TouchInjection(), this.Tooltip)
        this.Dispatcher := HotkeyDispatcher(this.State, this.Registry, this.Sender)
        WindowGroups.Register()
        this.CapsPolicy := CapsPolicy(this.RemoteSettings)
        this.Triggers := TriggerRouter(this.State, this.Sender, ObjBindMethod(this.CapsPolicy, "Resolve"))
        this.Input := HotkeyInput(this.State, this.Registry, this.Dispatcher, this.Triggers,
            CapsPolicy.Aliases(this.Settings), ObjBindMethod(this.Ime, "ToggleLanguage"))
        this.Paths := PopupMenuView(PathMenuBindings.Create(root), ObjBindMethod(this.PathActions, "Open"))
        HotkeyBindings.Register(this.Registry, this.Diagnostics, this.Ime, this.ToolCommands["keyboard"], this.Anki, this.Touchpad, this.Wheel,
            this.Sender, this.ClipboardActions, this.TextActions, this.MouseSender, this.Pointer, this.Windows, this.Keys, this.Paths, this.ToolCommands)
        this.Input.Start()
        this.Mouse := MouseController(this.MouseSettings, this.MouseSender)
        this.WindowAutomation := WindowAutomation(this.Sender)
        this.XButtonActions := XButtonActions(this.Sender, CajViewerActions(this.WindowAutomation), PowerIsoActions(this.WindowAutomation), this.Tooltip)
        this.XButtons := XButtonController(this.XButtonActions, this.Tooltip, this.MouseSettings.xButtonMapping)
        this.MiddleDrag := MiddleDragController(this.Sender, ObjBindMethod(MiddleDragPolicy, "Resolve"))
        this.MouseNative := NativeHotkeys()
        MouseBindings.Register(this.MouseNative, this.Mouse, this.XButtons, this.MiddleDrag, this.Input, this.Wheel, this.Windows)
        this.Session := HotkeySession(this.Tooltip, this.Input, this.Mouse, this.XButtons, this.MiddleDrag, this.Touchpad)
        this.SettingActions := SettingsActions(this.Config)
        this.CreateTray()
        this.ExitCallback := ObjBindMethod(this, "Stop")
        OnExit(this.ExitCallback)
        this.Config.SaveAll()
        this.Errors.Start()
        Persistent()
        problem := this.PersonalTools.StartupProblem
        if fellBack {
            notice := "未找到打包的 Python，已回退到 Conda 环境「" this.Python.Environment "」。"
                . "`n解释器：" this.Python.Executable "`n已关闭「优先使用打包的python」。"
            if problem
                problem .= "`n`n" notice
            else
                MsgBox(notice, "Python 环境回退", "Icon!")
        }
        if problem
            this.PersonalTools.WarnMissing.Call(problem, PersonalScripts.ProjectUrl)
    }

    static CreateTray() {
        commands := Map(
            "ankiHotkeys", ObjBindMethod(this.SettingActions, "Toggle", this.Settings, "ankiHotkeys"),
            "paths", ObjBindMethod(this.Paths, "Show"),
            "interpreter", ObjBindMethod(this, "ShowInterpreter"),
            "preferBundled", ObjBindMethod(this, "ToggleBundledPython"),
            "middleKey", ObjBindMethod(this.Mouse, "ToggleMiddleKey"),
            "scrollKeys", ObjBindMethod(this.Mouse, "ToggleScrollKeys"),
            "xbuttons", ObjBindMethod(this.SettingActions, "Toggle", this.MouseSettings, "xButtonMapping", ObjBindMethod(this.XButtons, "SetMappingEnabled")),
            "reverse", ObjBindMethod(this.SettingActions, "Toggle", this.MouseSettings, "reverseHorizontal", ObjBindMethod(this.Input.Wheel, "Reset")),
            "wheelActionDeltaAdaptation", ObjBindMethod(this.SettingActions, "Toggle", this.MouseSettings, "wheelActionDeltaAdaptation", ObjBindMethod(this.Input.Wheel, "Reset")),
            "windowWheelDeltaAdaptation", ObjBindMethod(this.SettingActions, "Toggle", this.MouseSettings, "windowWheelDeltaAdaptation", ObjBindMethod(this.Input.Wheel, "Reset")),
            "transparency", ObjBindMethod(this.SettingActions, "Toggle", this.MouseSettings, "winWheelTransparency"),
            "autorun", ObjBindMethod(this.Autorun, "Toggle"),
            "startMenu", ObjBindMethod(this.StartMenuShortcut, "Toggle"),
            "config", ObjBindMethod(ApplicationActions, "OpenPath", this.ConfigDirectory),
            "readConfig", ObjBindMethod(this.SettingActions, "Reload", ObjBindMethod(this, "ApplySettings")),
            "help", ObjBindMethod(ApplicationActions, "OpenPath", this.Root "\README.md"),
            "pause", ObjBindMethod(this.Session, "Toggle"),
            "resetHooks", ObjBindMethod(this.Session, "ResetHooks", ObjBindMethod(NativeHotkeys, "ResetHooks")))
        for id, command in this.ToolCommands
            commands[id] := command
        checks := Map(
            "ankiHotkeys", ObjBindMethod(SettingsActions, "Read", this.Settings, "ankiHotkeys"),
            "preferBundled", ObjBindMethod(SettingsActions, "Read", this.PythonSettings, "preferBundled"),
            "middleKey", ObjBindMethod(SettingsActions, "Read", this.Mouse, "MiddleKeyEnabled"),
            "scrollKeys", ObjBindMethod(SettingsActions, "Read", this.Mouse, "ScrollKeysEnabled"),
            "xbuttons", ObjBindMethod(SettingsActions, "Read", this.MouseSettings, "xButtonMapping"),
            "reverse", ObjBindMethod(SettingsActions, "Read", this.MouseSettings, "reverseHorizontal"),
            "wheelActionDeltaAdaptation", ObjBindMethod(SettingsActions, "Read", this.MouseSettings, "wheelActionDeltaAdaptation"),
            "windowWheelDeltaAdaptation", ObjBindMethod(SettingsActions, "Read", this.MouseSettings, "windowWheelDeltaAdaptation"),
            "transparency", ObjBindMethod(SettingsActions, "Read", this.MouseSettings, "winWheelTransparency"),
            "autorun", ObjBindMethod(this.Autorun, "IsEnabled"),
            "startMenu", ObjBindMethod(this.StartMenuShortcut, "IsEnabled"),
            "pause", ObjBindMethod(this.Session, "IsPaused"))
        for key, property in CapsPolicy.ConfigurableAliases {
            id := StrLower(key)
            commands[id] := ObjBindMethod(this.SettingActions, "Toggle", this.Settings, property, ObjBindMethod(this, "ApplyLayerKeys"))
            checks[id] := ObjBindMethod(SettingsActions, "Read", this.Settings, property)
        }
        for mode in ["layer", "CapsLock", "F1", "F24"] {
            commands["remote/" mode] := ObjBindMethod(this.SettingActions, "Set", this.RemoteSettings, "capsMode", mode)
            checks["remote/" mode] := ObjBindMethod(SettingsActions, "Equals", this.RemoteSettings, "capsMode", mode)
        }
        for property, methods in Map("chineseToggle", ImeMethods.ChineseToggle, "chinesePunctuation", ImeMethods.ChinesePunctuation,
            "koreanToggle", ImeMethods.KoreanToggle, "japaneseToggle", ImeMethods.JapaneseToggle) {
            for method in methods {
                id := "ime/" property "/" method
                commands[id] := ObjBindMethod(this.SettingActions, "Set", this.ImeSettings, property, method)
                checks[id] := ObjBindMethod(SettingsActions, "Equals", this.ImeSettings, property, method)
            }
        }
        editors := SettingInputs.Create(this.MouseSettings, this.WindowSettings)
        pythonEditors := SettingInputs.Python(this.PythonSettings, this.PersonalScriptsSettings)
        for group in [editors, pythonEditors] {
            apply := group == pythonEditors ? ObjBindMethod(ApplicationActions, "ConfirmRestart") : 0
            for item in group {
                dialog := SettingsInputDialog(item.Label, item.Rule)
                commands[item.Key] := ObjBindMethod(this.SettingActions, "Edit", dialog, item.Settings, item.Key, apply)
            }
        }
        this.Tray := TrayView(this.Root, TrayBindings.Create(commands, checks, editors), checks["pause"], this.PersonalTools.Missing)
        if !this.Python.BundledExecutable
            this.Tray.Disable("preferBundled")
    }

    static ToggleBundledPython(*) {
        if !FileSystem.IsFile(this.Python.BundledExecutable) {
            this.Tray.Disable("preferBundled")
            throw TargetError("未找到打包的 Python。请确认 PersonalScripts 启动器目录中有 deps\python\python.exe，然后重启软件。")
        }
        this.SettingActions.Toggle(this.PythonSettings, "preferBundled", ObjBindMethod(ApplicationActions, "ConfirmRestart"))
    }

    static ShowInterpreter(*) {
        python := this.Python
        if python.Executable {
            message := (python.Bundled ? "PersonalScripts 打包环境" : "Conda 环境") "`nPython 解释器：" python.Executable
            if !python.Bundled
                message .= "`nConda 路径：" python.CondaPath "`nConda 环境名称：" python.Environment
        } else
            message := "本次启动未找到 Python 解释器。"
        MsgBox(message, "当前 Python 环境", "Iconi")
    }

    static ScreenKeyboardArguments(*) {
        arguments := []
        for key in ["F24", "CapsLock", "F1"] {
            property := CapsPolicy.ConfigurableAliases[key]
            if this.Settings.%property% {
                arguments.Push("--force-layer=" key)
                break
            }
        }
        return arguments
    }

    static ApplyLayerKeys(*) {
        for key, enabled in CapsPolicy.Aliases(this.Settings)
            this.Input.SetAliasEnabled(key, enabled)
    }

    static ApplySettings() {
        this.ApplyLayerKeys()
        this.XButtons.SetMappingEnabled(this.MouseSettings.xButtonMapping)
        this.Input.Wheel.Reset()
    }

    static Stop(*) {
        this.Tooltip.Hide()
        for controller in [this.Input, this.Mouse, this.XButtons, this.MiddleDrag,
            this.Touchpad, this.MouseNative, this.Windows] {
            try controller.Stop()
            catch Error as err
                this.Errors.Report(err)
        }
        try this.Config.SaveAll()
        catch Error as err
            this.Errors.Report(err)
        this.Errors.Stop()
    }
}
