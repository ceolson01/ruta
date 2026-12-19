import Darwin

/// Which file a path or an open descriptor refers to: its device and inode
/// number.
///
/// A path is only a name. After an atomic save renames a new file over it,
/// or the file is deleted and created again, the same path names a different
/// file. A kernel watch follows the file it opened, not the name, so
/// ``FileConfigStore`` compares identities to notice when its watch is on a
/// file the path no longer names.
struct FileIdentity: Hashable, Sendable {
    let device: dev_t
    let inode: ino_t

    /// The identity of the file at `path`, following symbolic links, or nil
    /// when nothing is there.
    init?(path: String) {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        self.init(info)
    }

    /// The identity of the file `descriptor` has open, or nil when `fstat`
    /// fails (check `errno`).
    init?(descriptor: CInt) {
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { return nil }
        self.init(info)
    }

    private init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
    }
}
