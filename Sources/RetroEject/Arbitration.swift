import DiskArbitration
import Foundation

/// Create, use and release on the main thread. DA delivers all callbacks there.
final class Arbitration {
    private let session: DASession?
    private var intercept: ((String) -> Bool)?
    private var busyDisks = Set<String>()
    private var unmounting = Set<String>()

    init() {
        precondition(Thread.isMainThread)
        session = DASessionCreate(nil)
        if let session {
            DASessionSetDispatchQueue(session, .main)
        }
    }

    deinit {
        if let session {
            if intercept != nil {
                DAUnregisterCallback(session, unsafeBitCast(Self.approval, to: UnsafeMutableRawPointer.self),
                                     Unmanaged.passUnretained(self).toOpaque())
            }
            DASessionSetDispatchQueue(session, nil)
        }
    }

    func start(intercept: @escaping (String) -> Bool) -> Bool {
        precondition(Thread.isMainThread)
        guard let session else { return false }
        let alreadyRegistered = self.intercept != nil
        self.intercept = intercept
        if !alreadyRegistered {
            DARegisterDiskUnmountApprovalCallback(session, nil, Self.approval,
                                                  Unmanaged.passUnretained(self).toOpaque())
        }
        return true
    }

    private static let approval: DADiskUnmountApprovalCallback = { disk, context in
        guard let context, let name = DADiskGetBSDName(disk) else { return nil }
        let owner = Unmanaged<Arbitration>.fromOpaque(context).takeUnretainedValue()
        let bsd = String(cString: name)
        // DA supplies no request ID. Limit the bypass to this volume and phase.
        guard !owner.unmounting.contains(bsd),
              let info = DADiskCopyDescription(disk) as NSDictionary?,
              info[kDADiskDescriptionVolumePathKey] is URL,
              owner.intercept?(bsd) == true else { return nil }
        let busy = DAReturn(truncatingIfNeeded: kDAReturnBusy)
        return Unmanaged.passRetained(DADissenterCreate(nil, busy, nil))
    }

    func eject(bsd: String, completion: @escaping (String?) -> Void) {
        precondition(Thread.isMainThread)
        guard let session,
              let volume = DADiskCreateFromBSDName(nil, session, bsd),
              let name = DADiskGetBSDName(volume), String(cString: name) == bsd,
              let whole = DADiskCopyWholeDisk(volume),
              let wholeName = DADiskGetBSDName(whole) else {
            completion("Disque introuvable.")
            return
        }
        let id = String(cString: wholeName)
        guard busyDisks.insert(id).inserted else {
            completion("Une éjection est déjà en cours pour ce disque.")
            return
        }
        unmounting.insert(bsd)
        let finish: (String?) -> Void = { [self] error in
            busyDisks.remove(id)
            completion(error)
        }
        let context = Self.once { [self] success in
            unmounting.remove(bsd)
            guard success else {
                finish("Impossible de démonter le volume. Fermez les fichiers ouverts puis réessayez.")
                return
            }
            DADiskEject(whole, 0, Self.completed, Self.once { success in
                finish(success ? nil : "Impossible d’éjecter le disque. Vérifiez les autres volumes.")
            })
        }
        DADiskUnmount(volume, 0, Self.completed, context)
    }

    // Opaque tokens rather than retained pointers: a late or duplicate callback
    // cannot consume a released context or complete the next phase.
    private static var nextToken = 0
    private static var pending = [Int: (Bool) -> Void]()

    private static func once(_ callback: @escaping (Bool) -> Void) -> UnsafeMutableRawPointer? {
        nextToken += 1
        let token = nextToken
        pending[token] = callback
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
            pending.removeValue(forKey: token)?(false)
        }
        return UnsafeMutableRawPointer(bitPattern: token)
    }

    private static let completed: DADiskUnmountCallback = { _, dissenter, context in
        pending.removeValue(forKey: Int(bitPattern: context))?(dissenter == nil)
    }
}
