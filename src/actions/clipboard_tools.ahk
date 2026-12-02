; 热键先复制选区，托盘按工具选择是否读取现有剪贴板。
class ClipboardToolActions {
    __New(clipboard) {
        this.Clipboard := clipboard
    }

    Arguments(clipboardOnTray, context := unset) {
        if IsSet(context)
            this.Clipboard.CopySelection(EditingPolicy.Keys(context.Hwnd).Copy)
        return IsSet(context) || clipboardOnTray ? ["--clip"] : []
    }
}
