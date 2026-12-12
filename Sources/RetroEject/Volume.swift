import Core
import DiskArbitration
import Foundation
import IOKit

struct Volume: Equatable {
    let name: String
    let id: String?
    let bsd: String
    let root: URL
    let device: dev_t
    let generation: UInt64
    let bytes: UInt64
    var blocked: String?

    static func mounted() -> [Volume] {
        guard let session = DASessionCreate(nil) else { return [] }
        var buffer: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&buffer, MNT_NOWAIT)
        guard let buffer else { return [] }
        defer { free(buffer) }
        var mounts: [(String, String, UInt32)] = []
        for var info in UnsafeBufferPointer(start: buffer, count: Int(count)) {
            let source = withUnsafeBytes(of: &info.f_mntfromname) {
                String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
            }
            guard source.hasPrefix("/dev/disk") else { continue }
            let path = withUnsafeBytes(of: &info.f_mntonname) {
                String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
            }
            mounts.append((String(source.dropFirst(5)), path, info.f_flags))
        }
        var volumes: [Volume] = []
        for (bsd, path, flags) in mounts where path.hasPrefix("/Volumes/") {
            let root = URL(fileURLWithPath: path, isDirectory: true)
            guard root.pathComponents.count == 3,
                  let disk = DADiskCreateFromBSDName(nil, session, bsd),
                  let whole = DADiskCopyWholeDisk(disk),
                  let physical = DADiskCopyDescription(whole) as? [String: Any],
                  let description = DADiskCopyDescription(disk) as? [String: Any],
                  let base = physical[kDADiskDescriptionMediaBSDNameKey as String] as? String,
                  physical[kDADiskDescriptionMediaWholeKey as String] as? Bool == true,
                  let url = description[kDADiskDescriptionVolumePathKey as String] as? URL,
                  url.path == root.path else { continue }
            let bus = physical[kDADiskDescriptionDeviceProtocolKey as String] as? String
            if bus == "Disk Image" { continue }
            let size = (physical[kDADiskDescriptionMediaSizeKey as String] as? NSNumber)?.uint64Value
            var blocked = MediaPolicy.rejection(
                bus: bus, isInternal: physical[kDADiskDescriptionDeviceInternalKey as String] as? Bool,
                removable: physical[kDADiskDescriptionMediaRemovableKey as String] as? Bool,
                ejectable: physical[kDADiskDescriptionMediaEjectableKey as String] as? Bool,
                writable: flags & UInt32(MNT_RDONLY) == 0 &&
                    physical[kDADiskDescriptionMediaWritableKey as String] as? Bool == true,
                bytes: size, format: description[kDADiskDescriptionVolumeKindKey as String] as? String,
                mountedVolumes: mounts.filter { $0.0 == base || $0.0.hasPrefix(base + "s") }.count
            )
            var generation: UInt64 = 0
            let media = DADiskCopyIOMedia(disk)
            if media != 0 {
                defer { IOObjectRelease(media) }
                if IORegistryEntryGetRegistryEntryID(media, &generation) != KERN_SUCCESS { generation = 0 }
            }
            var file = stat()
            guard lstat(path, &file) == 0, file.st_mode & S_IFMT == S_IFDIR else { continue }
            if generation == 0 { blocked = "Identité du support invérifiable" }
            let id = (description[kDADiskDescriptionVolumeUUIDKey as String] as CFTypeRef?).flatMap {
                value -> String? in
                guard CFGetTypeID(value) == CFUUIDGetTypeID() else { return nil }
                let uuid = CFUUIDCreateString(nil, (value as! CFUUID)) as String
                guard uuid != "00000000-0000-0000-0000-000000000000", let size else { return nil }
                return "\(uuid)-\(size)"
            }
            volumes.append(Volume(name: root.lastPathComponent, id: id, bsd: bsd, root: root,
                                  device: file.st_dev, generation: generation, bytes: size ?? 0,
                                  blocked: blocked))
        }
        for i in volumes.indices {
            if let id = volumes[i].id, volumes.filter({ $0.id == id }).count > 1 {
                volumes[i].blocked = "Identifiant en double"
            }
        }
        return volumes
    }
}
