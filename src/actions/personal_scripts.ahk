; 私人脚本库的定位与调用；解释器及进程启动复用 PythonRuntime。
class PersonalScripts {
    static Launchers := ["run-script.ps1", "run-script.py"]
    static ProjectUrl := "https://github.com/BH2WFR/PersonalScripts"
    static StartupTimeoutSeconds := 10

    static Tools := Map(
        "keyboard", {Script: "tools\input-and-text\screen-keyboard.py"},
        "windowInspector", {Script: "tools\others\window-inspector.py", Title: "Window Inspector"},
        "unicodeInspector", {Script: "tools\input-and-text\unicode-inspector.py", Title: "Unicode Inspector"},
        "textProcessor", {Script: "tools\input-and-text\text-path-processor.py", Title: "Text and Path Processor", Mode: PythonRuntime.StandardUserGuiMode},
        "solidMask", {Script: "tools\others\screen-mask.py"},
        "hollowMask", {Script: "tools\others\screen-mask.py"},
        "autoTyper", {Script: "tools\input-and-text\auto-typer.py"},
        "keyboardRemapper", {Script: "tools\windows\keyboard-remapper.py"},
        "systemEventViewer", {Script: "tools\others\system-event-viewer.py"},
        "linkUtils", {Script: "tools\filesystem\link-utils-gui.py", Title: "Link Utilities"},
        "audioRecorder", {Script: "tools\multimedia\audio-recorder.py", Title: "Audio Recorder", Mode: PythonRuntime.StandardUserGuiMode},
        "imageOcr", {Script: "tools\document-processing\image-to-text-and-formula.py"},
        "matrixViewer", {Script: "tools\research\matrix-viewer.py", Title: "Matrix Viewer", Mode: PythonRuntime.StandardUserGuiMode},
        "rcloneSync", {Script: "tools\network\rclone-sync.py", Mode: PythonRuntime.ConsoleMode},
        "runScript", {Script: "run-script.py", Mode: PythonRuntime.ConsoleMode})

    static FindRoot(configuredPath) {
        launcher := FileSystem.FindConfigured(configuredPath, this.Launchers)
        SplitPath(launcher,, &root)
        return root
    }

    __New(root, python, warnMissing, onLaunching) {
        this.Directory := root
        this.Python := python
        this.WarnMissing := warnMissing
        this.OnLaunching := onLaunching
        this.StartupProblem := ""
        if !root
            this.StartupProblem := "找不到 PersonalScripts 启动器。"
        if !python.Executable
            this.StartupProblem .= (root ? "" : "`n") "找不到 Python 解释器。Conda 环境：" python.Environment
        this.Missing := Map()
        for id, tool in PersonalScripts.Tools {
            if this.StartupProblem
                this.Missing[id] := this.StartupProblem
            else if !FileSystem.IsFile(root "\" tool.Script)
                this.Missing[id] := "找不到 PersonalScripts 工具脚本：" tool.Script
        }
    }

    ; 热键和菜单一律绑定此命令。参数回调只在依赖可用时执行。
    Command(id, argumentsFor := 0) => ObjBindMethod(this, "Launch", id, argumentsFor)

    Launch(id, argumentsFor := 0, context*) {
        if this.Missing.Has(id) {
            this.WarnMissing.Call(this.Missing[id], PersonalScripts.ProjectUrl)
            return 0
        }
        tool := PersonalScripts.Tools[id]
        script := this.Directory "\" tool.Script
        ; 已解析的文件可能在运行期间被移走，只检查原路径。
        if !FileSystem.IsFile(script) || !FileSystem.IsFile(this.Python.Executable) {
            this.WarnMissing.Call("启动时找到的脚本或解释器已移走。`n" script "`n" this.Python.Executable, PersonalScripts.ProjectUrl)
            return 0
        }
        arguments := argumentsFor ? argumentsFor.Call(context*) : []
        SplitPath(script,,,, &name)
        this.OnLaunching.Call(name)
        mode := tool.HasOwnProp("Mode") ? tool.Mode : PythonRuntime.GuiMode
        pid := this.Python.Launch(script, arguments, this.Directory, mode)
        if pid && tool.HasOwnProp("Title")
            this.ActivateWindow(pid, tool.Title)
        return pid
    }

    ActivateWindow(pid, title) {
        hwnd := WinWait(title " ahk_pid " pid,, PersonalScripts.StartupTimeoutSeconds)
        if !hwnd
            throw TargetError("未找到新启动的窗口：" title)
        WinActivate(hwnd)
    }
}
