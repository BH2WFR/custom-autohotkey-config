; 开始菜单与启动目录各自维护一份快捷方式。
class AppShortcut {
    static Name := "Custom Autohotkey Config"

    __New(root, directory) {
        this.Root := root
        this.Path := directory "\" AppShortcut.Name ".lnk"
        this.Target := A_IsCompiled ? A_ScriptFullPath : A_AhkPath
        this.Arguments := A_IsCompiled ? "" : '"' root '\main.ahk"'
    }

    IsEnabled(*) {
        if !FileExist(this.Path)
            return false
        try FileGetShortcut(this.Path, &target,, &arguments)
        catch OSError
            return false
        return target = this.Target && arguments = this.Arguments
    }

    Toggle(*) {
        if this.IsEnabled()
            FileDelete(this.Path)
        else if FileExist(this.Path)
            throw Error("已存在同名文件，无法确认它指向当前项目。请先检查该文件。`n" this.Path)
        else
            FileCreateShortcut(this.Target, this.Path, this.Root, this.Arguments,
                AppShortcut.Name, this.Root "\res\MainIcon.ico")
    }
}
