class ApplicationActions {
    static OpenPath(path, *) => Run('"' path '"')

    static OfferPersonalScriptsInstall(reason, url) {
        message := reason "`n`nPersonalScripts 仓库：" url
            . "`n`n使用 Windows 发布包：完整解压，保留 run-script.ps1 和 deps\python 目录。"
            . "`n使用源码：下载或克隆仓库，安装 Miniconda，选用 Python 3.13 或更高版本的环境。"
            . "`n在仓库目录执行以下命令安装依赖（将 base 换成所选环境名）："
            . "`nconda run -n base python -m pip install -r requirements.txt"
            . "`n`n右键托盘图标，在「Python 设置」中选择启动器和 Python 环境，然后重启软件。"
            . "`n现在打开仓库页面吗？"
        if MsgBox(message, "PersonalScripts", "YesNo Icon! Default2") == "Yes"
            this.OpenPath(url)
    }
    static ConfirmRestart(*) {
        if MsgBox("重启软件后生效。`n确定立即重启，取消可稍后重启。", "Python 设置", "OKCancel Iconi 0x40000") == "OK"
            Reload()
    }
}
