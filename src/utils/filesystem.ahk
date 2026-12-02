; FileSystem：通用路径和文件操作。
class FileSystem {
    static IsFile(path) => path != "" && !RegExMatch(path, "[*?]") && (attributes := FileExist(path)) && !InStr(attributes, "D")

    static FindConfigured(path, names) {
        if path != ""
            return this.IsFile(path) ? path : ""
        for name in names {
            if found := this.FindOnPath(name)
                return found
        }
        return ""
    }

    static FindOnPath(name) {
        for directory in StrSplit(EnvGet("PATH"), ";") {
            directory := Trim(directory, ' "')
            if directory == ""
                continue
            path := directory "\" name
            attributes := FileExist(path)
            if attributes && !InStr(attributes, "D")
                return path
        }
        return ""
    }
}
