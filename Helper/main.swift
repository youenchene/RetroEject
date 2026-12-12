import Core
import Foundation
import SystemConfiguration

final class Helper: NSObject, NSXPCListenerDelegate, DeepService {
    private let work = DispatchQueue(label: DeepIdentity.label)

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        var console: uid_t = 0
        guard SCDynamicStoreCopyConsoleUser(nil, &console, nil) != nil,
              console != 0, connection.effectiveUserIdentifier == console else { return false }
        connection.exportedInterface = NSXPCInterface(with: DeepService.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func clean(generation: UInt64, device: Int32, spotlight: Bool, events: Bool,
               reply: @escaping (Int, [String], String?) -> Void) {
        work.async {
            // Never accept paths, commands or deletion patterns from the UI.
            guard spotlight || events, generation != 0,
                  let volume = Volume.mounted().first(where: {
                      $0.generation == generation && $0.device == device && $0.blocked == nil
                  }) else { reply(0, [], "Support non admissible ou déconnecté."); return }
            let fd = open(volume.root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
            guard fd >= 0 else { reply(0, [], "Accès au support refusé."); return }
            var closed = false
            defer { if !closed { close(fd) } }
            var status = stat()
            var mount = statfs()
            guard fstat(fd, &status) == 0, status.st_dev == device,
                  fstatfs(fd, &mount) == 0,
                  withUnsafeBytes(of: &mount.f_mntfromname, {
                      String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
                  }) == "/dev/" + volume.bsd,
                  Volume.mounted().contains(volume) else { reply(0, [], "Le support a changé."); return }
            var patterns = Set<String>()
            var notes: [String] = []
            if spotlight {
                patterns.insert(".Spotlight-V100")
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/mdutil")
                task.arguments = ["-i", "off", volume.root.path]
                task.standardOutput = FileHandle.nullDevice
                task.standardError = FileHandle.nullDevice
                do {
                    try task.run()
                    DispatchQueue.global().asyncAfter(deadline: .now() + 20) {
                        if task.isRunning { task.terminate() }
                    }
                    task.waitUntilExit()
                    if task.terminationStatus != 0 { notes.append("Indexation non désactivée") }
                } catch { notes.append("Indexation non désactivée") }
            }
            if events { patterns.insert(".fseventsd") }
            guard Volume.mounted().contains(volume) else { reply(0, [], "Le support a changé."); return }
            do {
                let count = try Cleaner.clean(root: volume.root, device: device, patterns: patterns) {
                    notes.append("Non supprimé : \($0)")
                }
                for name in patterns where fstatat(fd, name, &status, AT_SYMLINK_NOFOLLOW) == 0 {
                    let note = "Non supprimé : \(name)"
                    if !notes.contains(note) { notes.append(note) }
                }
                close(fd)
                closed = true
                reply(count, notes, nil)
            } catch { reply(0, notes, error.localizedDescription) }
        }
    }
}

guard geteuid() == 0, let requirement = DeepIdentity.requirement(for: "fr.retroeject.app") else { exit(1) }
let listener = NSXPCListener(machServiceName: DeepIdentity.label)
let helper = Helper()
listener.setConnectionCodeSigningRequirement(requirement)
listener.delegate = helper
listener.resume()
dispatchMain()
