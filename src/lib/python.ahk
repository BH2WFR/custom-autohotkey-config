; 启动时选择解释器和子进程环境，GUI 与控制台复用同一次选择。
class PythonRuntime {
    static GuiMode := 1
    static HiddenMode := 0
    static ConsoleMode := 2
    static CreateNewConsole := 0x10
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
        executable := mode == PythonRuntime.GuiMode && this.GuiExecutable ? this.GuiExecutable : this.Executable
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
        ; CreateProcessW 需要可写命令行；新控制台拥有独立的交互输入和输出。
        line := Buffer(StrPut(command, "UTF-16"))
        StrPut(command, line, "UTF-16")
        startup := Buffer(A_PtrSize == 8 ? 104 : 68, 0) ; STARTUPINFOW
        NumPut("UInt", startup.Size, startup)
        process := Buffer(2 * A_PtrSize + 8) ; PROCESS_INFORMATION
        if !DllCall("CreateProcessW", "Ptr", 0, "Ptr", line, "Ptr", 0, "Ptr", 0, "Int", false,
            "UInt", this.CreateNewConsole, "Ptr", 0, "Ptr", directory == "" ? 0 : StrPtr(directory),
            "Ptr", startup, "Ptr", process)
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
