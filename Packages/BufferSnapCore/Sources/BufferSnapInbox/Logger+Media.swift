import OSLog

extension Logger {
    /// What happens to the pictures' and videos' files. Never log a file's name, its path, or an error that can hold
    /// one, through this.
    package static let media = Logger(subsystem: "me.southp.buffersnap", category: "media")
}
