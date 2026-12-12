public struct MediaPolicy {
    public static func rejection(bus: String?, isInternal: Bool?, removable: Bool?,
                                 ejectable: Bool?, writable: Bool?, bytes: UInt64?,
                                 format: String?, mountedVolumes: Int) -> String? {
        guard removable == true, ejectable == true else { return "Support fixe ou non identifié" }
        // The SD reader itself can be internal, even though its card is removable.
        switch bus?.lowercased() {
        case "secure digital", "sd": break
        case "usb" where isInternal == false: break
        default: return "Connexion interne ou non reconnue"
        }
        guard let bytes, bytes > 0, bytes <= 128_000_000_000 else {
            return "Capacité inconnue ou supérieure à 128 Go"
        }
        guard writable == true else { return "Écriture impossible" }
        guard ["msdos", "exfat", "msdos_fskit", "exfat_fskit"].contains(format?.lowercased() ?? "") else {
            return "Seuls FAT et exFAT sont pris en charge"
        }
        guard mountedVolumes == 1 else { return "Plusieurs volumes sur le même support" }
        return nil
    }
}
