#Requires AutoHotkey v2.0
#Include ../src/lib/json.ahk
#Include ../src/lib/config.ahk
#Include ../src/lib/clipboard.ahk
#Include ../src/lib/python.ahk
#Include ../src/utils/filesystem.ahk
#Include ../src/rules/ime.ahk
#Include ../src/rules/windows.ahk
#Include ../src/rules/editing.ahk
#Include ../src/core/settings.ahk
#Include ../src/actions/personal_scripts.ahk
#Include ../src/actions/clipboard_tools.ahk
#Include ../src/actions/application.ahk

class PersonalScriptsTests {
    static Count := 0
    class Python {
        Executable := A_AhkPath
        Launch(script, arguments, directory, mode := PythonRuntime.GuiMode) {
            this.Last := {Script: script, Arguments: arguments, Directory: directory, Mode: mode}
            return 123
        }
    }
    class Clipboard {
        Copies := 0
        CopySelection(keys) => ++this.Copies
    }
    class Scripts extends PersonalScripts {
        ActivateWindow(pid, title) => 0
    }
    static Assert(value, message) {
        this.Count++
        if !value
            throw Error(message)
    }
    static DismissWarning() {
        if hwnd := WinExist("PersonalScripts ahk_class #32770 ahk_pid " ProcessExist()) {
            this.WarningText := WinGetText(hwnd)
            ControlClick("Button2", hwnd)
        }
    }
    static Missing(action, reason) {
        this.WarningText := ""
        dismiss := ObjBindMethod(this, "DismissWarning")
        SetTimer(dismiss, 30)
        try result := action.Call()
        finally SetTimer(dismiss, 0)
        this.Assert(!result && InStr(this.WarningText, reason)
            && InStr(this.WarningText, "https://github.com/BH2WFR/PersonalScripts"), "Installation warning: " reason)
    }
    static StandardUserLaunch(directory) {
        runtime := PythonRuntime("base", "", directory, false)
        script := directory "\verify ordinary GUI.py", output := directory "\ordinary-gui.json"
        probe := "import ctypes, json, os, sys`nfrom pathlib import Path`n"
            . "result = [os.getpid(), bool(ctypes.windll.shell32.IsUserAnAdmin()), sys.argv[2:], "
            . "os.path.samefile('.', os.environ['PYTHONPATH'])]`n"
            . "Path(sys.argv[1]).write_text(json.dumps(result), encoding='utf-8')"
        arguments := ["--clip", '引号 " 和空格', "末尾\"]
        previous := EnvGet("__COMPAT_LAYER")
        try {
            FileAppend(probe, script, "UTF-8-RAW")
            EnvSet("__COMPAT_LAYER", "RunAsAdmin")
            pid := runtime.Launch(script, [output, arguments*], directory, PythonRuntime.StandardUserGuiMode)
            this.Assert(!ProcessWaitClose(pid, 10) && FileExist(output), "Standard-user Python probe completes")
            result := Config.LoadJson(output)
            this.Assert(result[1] == pid && !result[2] && result[4], "Actual child PID, normal token, working directory and Python environment")
            for value in arguments
                this.Assert(result[3][A_Index] == value, "Standard-user launch preserves argv")
            this.Assert(EnvGet("__COMPAT_LAYER") == "RunAsAdmin", "Launcher restores the parent's compatibility layer")
        } finally {
            EnvSet("__COMPAT_LAYER", previous)
            for path in [script, output] {
                if FileExist(path)
                    FileDelete(path)
            }
        }
    }
    static Run() {
        directory := A_ScriptDir "\..\tmp\personal scripts test " DllCall("GetCurrentProcessId")
        scriptDirectory := directory "\tools\input-and-text"
        DirCreate(scriptDirectory)
        script := directory "\" PersonalScripts.Tools["unicodeInspector"].Script
        textScript := directory "\" PersonalScripts.Tools["textProcessor"].Script
        psLauncher := directory "\run-script.ps1", pyLauncher := directory "\run-script.py"
        savedPath := EnvGet("PATH")
        localAppData := EnvGet("LOCALAPPDATA"), parentSession := EnvGet("WT_SESSION")
        manager := Config.Manager("settings.json", directory)
        settings := manager.Register(AppSettings.PersonalScripts(), "PersonalScripts")
        manager.LoadAll()
        python := this.Python(), clipboard := this.Clipboard()
        notices := [], notify := ObjBindMethod(notices, "Push")
        warn := ObjBindMethod(ApplicationActions, "OfferPersonalScriptsInstall")
        runtime := PythonRuntime("base")
        this.Assert(runtime.Executable && !runtime.Bundled, "No bundle selects Conda from PATH")
        try {
            this.StandardUserLaunch(directory)
            FileAppend("", psLauncher), FileAppend("", pyLauncher), FileAppend("", script)
            FileAppend("", textScript)
            fallback := PythonRuntime("base", "", directory)
            this.Assert(!fallback.Bundled && fallback.Executable == runtime.Executable, "Absent bundle falls back to Conda on PATH")
            EnvSet("PATH", '"' directory '"')
            this.Assert(runtime.CondaPath != "" && FileSystem.IsFile(runtime.CondaPath)
                && !FileSystem.FindConfigured("", PythonRuntime.CondaCommands), "Runtime retains its Conda launcher after PATH changes")
            root := PersonalScripts.FindRoot(settings.launcherPath)
            this.Assert(root == directory && settings.launcherPath == "", "PATH discovery leaves automatic setting empty")
            this.Assert(!PersonalScripts.FindRoot(directory "\missing.ps1"), "Invalid explicit launcher does not use PATH")
            this.Assert(!PythonRuntime("base", directory "\missing.exe").Executable, "Invalid explicit Conda stays unavailable")
            bin := directory "\deps\python"
            DirCreate(bin)
            FileAppend("", bin "\python.exe")
            bundled := PythonRuntime("missing", "", root)
            savedConfig := Config.ObjectToPlainData(AppSettings.Python())
            this.Assert(savedConfig["condaPath"] == "" && savedConfig["preferBundled"] && savedConfig["condaEnvironment"] == "base",
                "Default Python settings prefer bundle with automatic Conda path and base environment")
            this.Assert(bundled.Bundled && bundled.Executable == bin "\python.exe", "Bundled Python wins without Conda")
            this.Assert(!PythonRuntime("base", "", root, false).Executable, "Disabling bundle requires Conda on PATH")
            actions := this.Scripts(root, python, warn, notify)
            clipboardTools := ClipboardToolActions(clipboard)
            inspector := actions.Command("unicodeInspector", ObjBindMethod(clipboardTools, "Arguments", true))
            processor := actions.Command("textProcessor", ObjBindMethod(clipboardTools, "Arguments", false))
            consoleTools := PersonalScripts(root, runtime, warn, notify)
            probe := "import ctypes, msvcrt, os, sys`nfrom pathlib import Path`n"
                . "valid = sys.stdin.isatty() and len(sys.argv) == 1`n"
                . "for stream in (sys.stdout, sys.stderr):`n"
                . "    handle = ctypes.c_void_p(msvcrt.get_osfhandle(stream.fileno()))`n"
                . "    mode = ctypes.c_ulong()`n"
                . "    assert ctypes.windll.kernel32.GetConsoleMode(handle, ctypes.byref(mode))`n"
                . "    valid = valid and (mode.value & 5) == 5`n"
                . "Path('console.tmp').write_text(str(valid) + ':' + os.getenv('WT_SESSION', ''), encoding='utf-8')`n"
                . "Path('console.tmp').replace('console.txt')"
            FileAppend(probe, pyLauncher, "UTF-8-RAW")
            EnvSet("WT_SESSION", "")
            for useTerminal in [true, false] {
                EnvSet("PATH", useTerminal ? savedPath : directory)
                EnvSet("LOCALAPPDATA", useTerminal ? localAppData : directory)
                if useTerminal && !PythonRuntime.FindWindowsTerminal()
                    continue
                pid := consoleTools.Command("runScript").Call()
                this.Assert(notices[-1] == "run-script", "Console launch announces the tool")
                deadline := A_TickCount + 10000
                result := directory "\console.txt"
                while !FileExist(result) && A_TickCount < deadline
                    Sleep(25)
                this.Assert(pid && FileExist(result), "Console tool ran in its library directory")
                output := FileRead(result, "UTF-8")
                this.Assert(InStr(output, "True:") == 1 && (!useTerminal || StrLen(output) > 5),
                    "Requested terminal runs the probe with interactive input and ANSI output: " output)
                FileDelete(result)
            }
            EnvSet("LOCALAPPDATA", localAppData)
            EnvSet("PATH", "")
            this.Assert(!PersonalScripts.FindRoot(""), "Empty PATH finds no launcher on next discovery")
            FileDelete(psLauncher)
            this.Assert(actions.Directory == directory, "Cached root survives launcher and PATH changes")
            this.Assert(inspector.Call({Hwnd: 0}) == 123, "Launch returns process ID")
            this.Assert(notices[-1] == "unicode-inspector", "GUI launch announces the tool")
            this.Assert(python.Last.Script == script && python.Last.Directory == directory, "Launch target directly, not launcher")
            this.Assert(clipboard.Copies == 1 && python.Last.Arguments.Length == 1 && python.Last.Arguments[1] == "--clip",
                "Hotkey copies the selection and passes only the clipboard flag")
            inspector.Call()
            this.Assert(python.Last.Mode == PythonRuntime.GuiMode && clipboard.Copies == 1 && python.Last.Arguments.Length == 1 && python.Last.Arguments[1] == "--clip",
                "Tray uses the existing clipboard without copying the selection")
            processor.Call({Hwnd: 0})
            this.Assert(python.Last.Mode == PythonRuntime.StandardUserGuiMode && clipboard.Copies == 2 && python.Last.Script == textScript
                && python.Last.Arguments.Length == 1 && python.Last.Arguments[1] == "--clip", "Text tool reads the selection")
            processor.Call()
            this.Assert(python.Last.Mode == PythonRuntime.StandardUserGuiMode && clipboard.Copies == 2 && !python.Last.Arguments.Length, "Text tool opens empty from the tray")
            this.Assert(PersonalScripts.Tools["matrixViewer"].Mode == PythonRuntime.StandardUserGuiMode, "Matrix viewer uses standard-user GUI mode")
            FileDelete(script)
            unavailable := this.Scripts(root, python, warn, notify)
            FileAppend("", script)
            missingInspector := unavailable.Command("unicodeInspector", ObjBindMethod(clipboardTools, "Arguments", true))
            this.Missing(missingInspector.Bind({Hwnd: 0}), PersonalScripts.Tools["unicodeInspector"].Script)
            this.Assert(clipboard.Copies == 2, "Unavailable tools never copy the selection")
            this.Assert(!this.Scripts(root, python, warn, notify).Missing.Has("unicodeInspector"), "Restart finds newly installed script")
            absent := this.Scripts("", PythonRuntime("base"), warn, notify)
            this.Missing(ObjBindMethod(absent, "Launch", "keyboard"), "找不到 PersonalScripts 启动器")
            this.Assert(InStr(this.WarningText, "找不到 Python 解释器") && InStr(this.WarningText, "Python 设置"), "Combined settings guidance")
            FileAppend("PASS: " this.Count " personal-script assertions`n", "*", "UTF-8")
        } finally {
            EnvSet("PATH", savedPath)
            EnvSet("LOCALAPPDATA", localAppData)
            EnvSet("WT_SESSION", parentSession)
            for path in [script, textScript, psLauncher, pyLauncher, manager.Path, directory "\console.txt", directory "\deps\python\python.exe"] {
                if FileExist(path)
                    FileDelete(path)
            }
            if DirExist(directory "\deps\python") {
                DirDelete(directory "\deps\python")
                DirDelete(directory "\deps")
            }
            DirDelete(scriptDirectory)
            DirDelete(directory "\tools")
            DirDelete(directory)
        }
    }
}
try {
    PersonalScriptsTests.Run()
    ExitApp(0)
} catch as err {
    FileAppend(err.Message "`n" err.Stack "`n", "**", "UTF-8")
    ExitApp(1)
}
