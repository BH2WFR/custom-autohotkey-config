; 启动时选择解释器和子进程环境，GUI 与控制台复用同一次选择。
class PythonRuntime {
    static GuiMode := 1
    static HiddenMode := 0
    static ConsoleMode := 2
    static StandardUserGuiMode := 3
    static CreateNewConsole := 0x10
    static CreateNoWindow := 0x08000000
    static CondaCommands := ["conda.exe", "conda.bat"]

    __New(environment, condaPath := "", root := "", preferBundled := true) {
        this.Environment := environment
        this.ChildEnv := Map()
        if root != ""
            this.ChildEnv["PYTHONPATH"] := root
        bin := root "\deps\python"
        this.BundledExecutable := root != "" && FileSystem.IsFile(bin "\python.exe") ? bin "\python.exe" : ""
        this.Bundled := preferBundled && this.BundledExecutable != ""
        this.CondaPath := ""
        if this.Bundled {
            this.Executable := this.BundledExecutable
            this.ChildEnv["PYTHONHOME"] := ""
            this.ChildEnv["PYTHONNOUSERSITE"] := "1"
            this.ChildEnv["PATH"] := bin "\Scripts;" bin ";" EnvGet("PATH")
        } else {
            this.Executable := PythonRuntime.Resolve(environment, condaPath, &launcher)
            this.CondaPath := launcher
        }
        SplitPath(this.Executable,, &directory)
        guiExe := directory "\pythonw.exe"
        this.GuiExecutable := this.Executable != "" && FileSystem.IsFile(guiExe) ? guiExe : ""
    }

    static Resolve(name, condaPath := "", &launcher := unset) {
        launcher := FileSystem.FindConfigured(condaPath, this.CondaCommands)
        if !launcher
            return ""
        SplitPath(launcher, &command, &directory)
        SplitPath(directory, &folder, &parent)
        base := folder = "Scripts" || folder = "condabin" ? parent : directory
        if name = "base" && FileSystem.IsFile(base "\python.exe") && DirExist(base "\conda-meta")
            return base "\python.exe"
        ; 由所选 Conda 提供环境搜索顺序，包括用户自定义的 envs_dirs。
        conda := command = "conda.bat" ? base "\Scripts\conda.exe" : launcher
        try {
            process := ComObject("WScript.Shell").Exec(this.Quote(conda) " info --json")
            info := JsonGo.Parse(process.StdOut.ReadAll())
            if name = "base"
                candidates := [info["root_prefix"]]
            else {
                if RegExMatch(name, '[\\/:*?"<>|]') || name == "." || name == ".."
                    return ""
                candidates := []
                for directory in info["envs_dirs"]
                    candidates.Push(directory "\" name)
            }
            for directory in candidates {
                if FileSystem.IsFile(directory "\python.exe")
                    return directory "\python.exe"
            }
        } catch Error {
            return ""
        }
        return ""
    }

    Launch(script, arguments := [], workingDirectory := "", mode := PythonRuntime.GuiMode) {
        if this.Executable == ""
            throw Error("未找到 Conda 环境：" this.Environment)
        guiMode := mode == PythonRuntime.GuiMode || mode == PythonRuntime.StandardUserGuiMode
        executable := guiMode && this.GuiExecutable ? this.GuiExecutable : this.Executable
        command := PythonRuntime.Quote(executable)
        if mode == PythonRuntime.ConsoleMode {
            SplitPath(A_LineFile,, &libraryDir)
            command .= " " PythonRuntime.Quote(libraryDir "\..\..\py\console_runner.py")
        }
        command .= " " PythonRuntime.Quote(script)
        for argument in arguments
            command .= " " PythonRuntime.Quote(argument)
        saved := Map(), previousCritical := A_IsCritical
        Critical("On")
        try {
            for key, value in this.ChildEnv {
                saved[key] := EnvGet(key)
                EnvSet(key, value)
            }
            if mode == PythonRuntime.StandardUserGuiMode {
                ; 管理员宿主可能继承 RunAsAdmin 兼容层，普通权限工具不能继承该提权请求。
                saved["__COMPAT_LAYER"] := EnvGet("__COMPAT_LAYER")
                EnvSet("__COMPAT_LAYER", "")
                return A_IsAdmin ? PythonRuntime.RunAsDesktopUser(command, workingDirectory)
                    : PythonRuntime.StartProcess(command, workingDirectory, PythonRuntime.CreateNoWindow)
            }
            if mode == PythonRuntime.ConsoleMode
                return PythonRuntime.RunInConsole(command, workingDirectory)
            Run(command, workingDirectory, mode == PythonRuntime.HiddenMode || !this.GuiExecutable ? "Hide" : "", &pid)
            return pid
        } finally {
            for key, value in saved
                EnvSet(key, value)
            Critical(previousCritical)
        }
    }

    static RunInConsole(command, directory) {
        terminal := this.FindWindowsTerminal()
        if terminal {
            ; wt 单独解析分号；明确指定新窗口和工作目录，避免受默认配置影响。
            options := "-w new new-tab -d " this.Quote(directory != "" ? directory : A_WorkingDir)
            try {
                Run(this.Quote(terminal) " " StrReplace(options " " command, ";", "\;"), directory,, &pid)
                return pid
            } catch OSError {
                ; 执行别名失效时由系统控制台继续启动。
            }
        }
        return this.StartProcess(command, directory, this.CreateNewConsole)
    }

    static RunAsDesktopUser(command, directory) {
        ; 从桌面 Shell 继承普通用户权限，保留 Python 的工作目录、环境和实际 PID。
        static ProcessCreateProcess := 0x80, ProcessQueryLimitedInformation := 0x1000, ParentProcess := 0x20000
        shell := DllCall("GetShellWindow", "Ptr")
        if !shell || !DllCall("GetWindowThreadProcessId", "Ptr", shell, "UInt*", &pid := 0)
            throw TargetError("找不到桌面 Shell，无法以普通用户权限启动工具。")
        process := DllCall("OpenProcess", "UInt", ProcessCreateProcess | ProcessQueryLimitedInformation, "Int", false, "UInt", pid, "Ptr")
        if !process
            throw OSError(A_LastError, "打开桌面 Shell")
        try {
            if this.IsElevatedProcess(process)
                throw Error("桌面 Shell 正以管理员权限运行，无法以普通用户权限启动工具。")
            DllCall("InitializeProcThreadAttributeList", "Ptr", 0, "UInt", 1, "UInt", 0, "UPtr*", &bytes := 0)
            attrs := Buffer(bytes)
            if !DllCall("InitializeProcThreadAttributeList", "Ptr", attrs, "UInt", 1, "UInt", 0, "UPtr*", &bytes)
                throw OSError()
            try {
                parent := Buffer(A_PtrSize)
                NumPut("Ptr", process, parent)
                if !DllCall("UpdateProcThreadAttribute", "Ptr", attrs, "UInt", 0, "UPtr", ParentProcess,
                    "Ptr", parent, "UPtr", parent.Size, "Ptr", 0, "Ptr", 0)
                    throw OSError()
                return this.StartProcess(command, directory, this.CreateNoWindow, attrs)
            } finally DllCall("DeleteProcThreadAttributeList", "Ptr", attrs)
        } finally DllCall("CloseHandle", "Ptr", process)
    }

    static IsElevatedProcess(process) {
        static TokenQuery := 8, TokenElevation := 20
        if !DllCall("advapi32\OpenProcessToken", "Ptr", process, "UInt", TokenQuery, "Ptr*", &token := 0)
            throw OSError()
        try {
            if !DllCall("advapi32\GetTokenInformation", "Ptr", token, "Int", TokenElevation,
                "UInt*", &elevated := 0, "UInt", 4, "UInt*", &size := 0)
                throw OSError()
            return elevated
        } finally DllCall("CloseHandle", "Ptr", token)
    }

    static StartProcess(command, directory, flags, attrs := 0) {
        static ExtendedStartupInfoPresent := 0x80000
        line := Buffer(StrPut(command, "UTF-16"))
        StrPut(command, line, "UTF-16")
        baseSize := A_PtrSize == 8 ? 104 : 68
        startup := Buffer(baseSize + (attrs ? A_PtrSize : 0), 0)
        NumPut("UInt", startup.Size, startup)
        if attrs {
            NumPut("Ptr", attrs.Ptr, startup, baseSize)
            flags |= ExtendedStartupInfoPresent
        }
        process := Buffer(2 * A_PtrSize + 8) ; PROCESS_INFORMATION
        cwd := directory == "" ? 0 : StrPtr(directory)
        if !DllCall("CreateProcessW", "Ptr", 0, "Ptr", line, "Ptr", 0, "Ptr", 0, "Int", false,
            "UInt", flags, "Ptr", 0, "Ptr", cwd, "Ptr", startup, "Ptr", process)
            throw OSError()
        DllCall("CloseHandle", "Ptr", NumGet(process, A_PtrSize, "Ptr"))
        DllCall("CloseHandle", "Ptr", NumGet(process, 0, "Ptr"))
        return NumGet(process, 2 * A_PtrSize, "UInt")
    }

    static FindWindowsTerminal() {
        if terminal := FileSystem.FindOnPath("wt.exe")
            return terminal
        alias := EnvGet("LOCALAPPDATA") "\Microsoft\WindowsApps\wt.exe"
        return FileExist(alias) && !DirExist(alias) ? alias : ""
    }

    static Quote(value) {
        ; Windows argv：引号前及末尾的反斜线需要加倍。
        value := RegExReplace(value, '(\\*)"', '$1$1\"')
        return '"' RegExReplace(value, '(\\+)$', '$1$1') '"'
    }
}
