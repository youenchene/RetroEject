import Darwin
import Foundation

public enum Cleaner {
    private static let directories: Set<String> = [".Spotlight-V100", ".fseventsd"]
    private static let emptyOnly: Set<String> = [".Trashes", ".TemporaryItems"]
    public static let defaults = directories.union(emptyOnly).union([".DS_Store", "._*"])

    public static func valid(_ pattern: String) -> Bool {
        if pattern == "._*" { return true }
        return pattern.hasPrefix(".") && pattern != "." && pattern != ".."
            && pattern.utf8.count <= NAME_MAX
            && pattern.rangeOfCharacter(from: .controlCharacters) == nil
            && pattern.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\*?[]")) == nil
    }

    /// Counts matched files and whole metadata directories removed.
    public static func clean(root: URL, device: dev_t, patterns: Set<String>,
                             skipped: (String) -> Void = { _ in }) throws -> Int {
        guard root.isFileURL, root.path.hasPrefix("/"), !root.path.utf8.contains(0),
              patterns.allSatisfy(valid) else {
            throw failure("Chemin ou motif de nettoyage invalide.", EINVAL)
        }
        if patterns.isEmpty { return 0 }
        let fd = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw failure("Impossible d’ouvrir le dossier racine.") }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_dev == device else {
            throw failure("Le volume ne correspond pas au périphérique attendu.", EXDEV)
        }
        return try walk(fd, device, patterns, root: true, purge: false,
                        onlySystem: patterns.isSubset(of: directories), skipped: skipped)
    }

    private static func walk(_ fd: Int32, _ device: dev_t, _ patterns: Set<String>,
                             root: Bool, purge: Bool, onlySystem: Bool = false,
                             skipped: (String) -> Void) throws -> Int {
        let copy = dup(fd)
        guard copy >= 0 else { throw failure("Impossible de dupliquer le descripteur.") }
        guard let stream = fdopendir(copy) else {
            let error = failure("Impossible de parcourir le dossier.")
            close(copy)
            throw error
        }
        defer { closedir(stream) }
        var count = 0
        while true {
            errno = 0
            guard let entry = readdir(stream) else {
                if errno != 0 { throw failure("Lecture du dossier impossible.") }
                return count
            }
            let name = withUnsafeBytes(of: &entry.pointee.d_name) {
                String(bytes: $0.prefix(Int(entry.pointee.d_namlen)), encoding: .utf8)
            }
            guard let name, name != ".", name != ".." else { continue }
            if onlySystem && !patterns.contains(name) { continue }
            let systemFolder = root && directories.contains(name)
            var info = stat()
            guard fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
                if systemFolder && protectedError(errno) {
                    if patterns.contains(name) { skipped(name) }
                    continue
                }
                if errno == ENOENT { continue }
                throw failure("Impossible d’inspecter « \(name) ».")
            }
            guard info.st_dev == device else { continue }
            let isDirectory = info.st_mode & S_IFMT == S_IFDIR
            if isDirectory {
                if !purge && emptyOnly.contains(name) {
                    // rmdir is atomic and refuses directories containing anything.
                    if root && patterns.contains(name) && unlinkat(fd, name, AT_REMOVEDIR) == 0 {
                        count += 1
                    }
                    continue
                }
                let metadata = directories.contains(name)
                if !purge {
                    if metadata && !(root && patterns.contains(name)) { continue }
                    if name == ".Trash" { continue }
                }
                do {
                    let child = try checkedOpen(fd, name, info, O_DIRECTORY)
                    defer { close(child) }
                    let remove = purge || metadata
                    let nested = try walk(child, device, patterns, root: false, purge: remove, skipped: skipped)
                    if !remove {
                        count += nested
                        continue
                    }
                } catch let error as NSError where systemFolder && error.domain == NSPOSIXErrorDomain
                    && protectedError(Int32(truncatingIfNeeded: error.code)) {
                    skipped(name)
                    continue
                }
            } else {
                guard info.st_mode & S_IFMT == S_IFREG else { continue }
                if !purge {
                    guard !directories.contains(name), !emptyOnly.contains(name) else { continue }
                    if name.hasPrefix("._") {
                        guard name.utf8.count > 2,
                              patterns.contains("._*") || exact(name, patterns) else { continue }
                        let file = try checkedOpen(fd, name, info, O_NONBLOCK)
                        defer { close(file) }
                        var magic: UInt32 = 0
                        let size = read(file, &magic, 4)
                        guard size >= 0 else { throw failure("Lecture impossible de « \(name) ».") }
                        guard size == 4, UInt32(bigEndian: magic) == 0x00051607 else { continue }
                    } else if !exact(name, patterns) {
                        continue
                    }
                }
            }
            // Recheck the directory entry after reading a file or descending into a tree.
            var current = stat()
            guard fstatat(fd, name, &current, AT_SYMLINK_NOFOLLOW) == 0,
                  same(info, current) else { throw changed(name) }
            guard unlinkat(fd, name, isDirectory ? AT_REMOVEDIR : 0) == 0 else {
                if systemFolder && (protectedError(errno) || errno == ENOTEMPTY) {
                    skipped(name)
                    continue
                }
                if isDirectory && errno == ENOTEMPTY { continue } // Protected descendants.
                throw failure("Impossible de supprimer « \(name) ».")
            }
            if !purge { count += 1 }
        }
    }

    private static func protectedError(_ code: Int32) -> Bool {
        code == EACCES || code == EPERM || code == EBUSY
    }

    private static func exact(_ name: String, _ patterns: Set<String>) -> Bool {
        patterns.contains(name) && patterns.contains { $0.utf8.elementsEqual(name.utf8) }
    }

    private static func checkedOpen(_ parent: Int32, _ name: String, _ expected: stat,
                                    _ flags: Int32) throws -> Int32 {
        let fd = openat(parent, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | flags)
        guard fd >= 0 else { throw failure("Impossible d’ouvrir « \(name) ».") }
        var actual = stat()
        guard fstat(fd, &actual) == 0, same(expected, actual) else {
            close(fd)
            throw changed(name)
        }
        return fd
    }

    private static func same(_ a: stat, _ b: stat) -> Bool {
        a.st_dev == b.st_dev && a.st_ino == b.st_ino && a.st_mode & S_IFMT == b.st_mode & S_IFMT
    }

    private static func changed(_ name: String) -> NSError {
        failure("L’élément « \(name) » a changé pendant le nettoyage.", ESTALE)
    }

    private static func failure(_ message: String, _ code: Int32 = errno) -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(code), userInfo: [NSLocalizedDescriptionKey: message])
    }
}
