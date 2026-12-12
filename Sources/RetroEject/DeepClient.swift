import Core
import ServiceManagement
import Foundation

final class DeepClient {
    let service = SMAppService.daemon(plistName: DeepIdentity.label + ".plist")
    private var connection: NSXPCConnection?

    func prepare() throws {
        guard DeepIdentity.requirement(for: DeepIdentity.label) != nil else {
            throw problem("Le nettoyage approfondi nécessite une version signée avec un certificat Developer ID.")
        }
        if service.status == .notRegistered { try service.register() }
        if service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
            throw problem("Autorisez RetroEject dans les éléments d’ouverture et d’arrière-plan, puis relancez l’éjection approfondie.")
        }
        guard service.status == .enabled else {
            throw problem("Assistant indisponible. Placez RetroEject dans Applications et relancez-le.")
        }
    }

    private func problem(_ text: String) -> NSError {
        NSError(domain: DeepIdentity.label, code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }

    func run(volume: Volume, patterns: Set<String>, done: @escaping (Int, [String], String?) -> Void) {
        guard let requirement = DeepIdentity.requirement(for: DeepIdentity.label) else {
            done(0, [], "Signature non reconnue."); return
        }
        let link = NSXPCConnection(machServiceName: DeepIdentity.label, options: .privileged)
        connection = link
        link.setCodeSigningRequirement(requirement)
        link.remoteObjectInterface = NSXPCInterface(with: DeepService.self)
        let finish: (Int, [String], String?) -> Void = { [weak self, weak link] count, notes, error in
            DispatchQueue.main.async {
                guard let self, let link, self.connection === link else { return }
                self.connection = nil
                link.invalidate()
                done(count, notes, error)
            }
        }
        link.invalidationHandler = { finish(0, [], "Connexion à l’assistant interrompue.") }
        link.interruptionHandler = link.invalidationHandler
        link.resume()
        let proxy = link.remoteObjectProxyWithErrorHandler { finish(0, [], $0.localizedDescription) }
        guard let helper = proxy as? DeepService else { finish(0, [], "Assistant indisponible."); return }
        helper.clean(generation: volume.generation, device: volume.device,
                     spotlight: patterns.contains(".Spotlight-V100"),
                     events: patterns.contains(".fseventsd"), reply: finish)
    }
}
