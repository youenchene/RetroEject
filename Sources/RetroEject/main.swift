import AppKit
import SwiftUI
import Core

private final class MenuSpinner: NSProgressIndicator {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let prefs = Preferences()
    private let arbitration = Arbitration()
    private let deepClient = DeepClient()
    private let systemPatterns: Set<String> = [".Spotlight-V100", ".fseventsd"]
    private var item: NSStatusItem!
    private let spinner = MenuSpinner()
    private let ejectIcon = NSImage(systemSymbolName: "eject.circle", accessibilityDescription: "RetroEject")
    private var settings: NSWindow?
    private var volumes: [Volume] = []
    private var queue: [Volume] = []
    private var lastResult: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = ejectIcon
        if let button = item.button {
            spinner.style = .spinning
            spinner.controlSize = .small
            spinner.isIndeterminate = true
            spinner.isDisplayedWhenStopped = false
            spinner.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(spinner)
            NSLayoutConstraint.activate([
                spinner.centerXAnchor.constraint(equalTo: button.centerXAnchor),
                spinner.centerYAnchor.constraint(equalTo: button.centerYAnchor)
            ])
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                      NSWorkspace.didRenameVolumeNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(self, selector: #selector(refresh), name: event, object: nil)
        }
        refresh()
        if !arbitration.start(intercept: { [weak self] bsd in
            guard let self else { return false }
            if self.queue.contains(where: { $0.bsd == bsd }) { return true }
            guard self.prefs.intercept,
                  let volume = self.volumes.first(where: { $0.bsd == bsd }),
                  volume.blocked == nil, self.prefs.rule(for: volume)?.automatic != false else { return false }
            self.enqueue(volume)
            return true
        }) {
            error("Le service d’éjection de macOS est indisponible.")
        }
    }

    @objc private func refresh() {
        volumes = Volume.mounted()
        if let view = settings?.contentViewController as? NSHostingController<SettingsView> {
            view.rootView = SettingsView(preferences: prefs, volumes: volumes)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector? = nil, key: String = "") -> NSMenuItem {
            let row = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            row.target = self
            return row
        }
        _ = add(queue.first.map { "En cours : \($0.name)…" } ?? lastResult ?? "RetroEject")
        menu.addItem(.separator())
        if volumes.isEmpty { _ = add("Aucun support détecté") }
        for volume in volumes {
            if let reason = volume.blocked {
                _ = add("🔒 \(volume.name) — \(reason)")
            } else {
                let title: String
                switch prefs.rule(for: volume)?.automatic {
                case true?: title = "Nettoyer et éjecter"
                case false?: title = "Éjecter sans nettoyer"
                case nil: title = "Éjecter…"
                }
                let row = add("\(volume.name) — \(title)", queue.isEmpty ? #selector(selected(_:)) : nil)
                row.representedObject = volume
                if prefs.rule(for: volume)?.automatic != false {
                    let enabled = queue.isEmpty && !prefs.patterns.isDisjoint(with: systemPatterns)
                    let deep = add("Nettoyage approfondi et éjection…", enabled ? #selector(deepOnce(_:)) : nil)
                    deep.indentationLevel = 1
                    deep.representedObject = volume
                }
                if prefs.rule(for: volume)?.automatic == true {
                    let skip = add("Éjecter sans nettoyer cette fois", queue.isEmpty ? #selector(skipOnce(_:)) : nil)
                    skip.indentationLevel = 1
                    skip.representedObject = volume
                }
            }
        }
        menu.addItem(.separator())
        _ = add("Réglages…", #selector(openSettings), key: ",")
        if deepClient.service.status == .enabled || deepClient.service.status == .requiresApproval {
            _ = add("Désinstaller l’assistant…", queue.isEmpty ? #selector(removeHelper) : nil)
        }
        _ = add("Quitter RetroEject", queue.isEmpty ? #selector(quit) : nil, key: "q")
    }

    @objc private func selected(_ sender: NSMenuItem) {
        if let volume = sender.representedObject as? Volume { enqueue(volume) }
    }

    @objc private func removeHelper() {
        do { try deepClient.service.unregister() }
        catch { self.error(error.localizedDescription) }
    }

    @objc private func deepOnce(_ sender: NSMenuItem) {
        guard queue.isEmpty, let volume = sender.representedObject as? Volume,
              volume.blocked == nil, prefs.rule(for: volume)?.automatic != false else { return }
        let patterns = prefs.patterns
        let system = patterns.intersection(systemPatterns)
        guard !system.isEmpty else { return }
        queue.append(volume)
        let alert = NSAlert()
        alert.messageText = "Nettoyage approfondi de « \(volume.name) » ?"
        let indexing = system.contains(".Spotlight-V100") ? " L’indexation Spotlight sera désactivée sur ce support." : ""
        alert.informativeText = "Après le nettoyage habituel, l’assistant supprimera définitivement : \(system.sorted().joined(separator: ", ")).\(indexing)\n\nmacOS peut demander une autorisation à la première utilisation. Le support sera ensuite éjecté."
        alert.addButton(withTitle: "Nettoyer et éjecter")
        alert.addButton(withTitle: "Annuler")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { finish(); return }
        do { try deepClient.prepare() }
        catch { self.error(error.localizedDescription); finish(); return }
        guard Volume.mounted().contains(volume), prefs.rule(for: volume)?.automatic != false else {
            finishChanged(); return
        }
        cleanVolume(volume, patterns: patterns.subtracting(system), deep: system)
    }

    @objc private func skipOnce(_ sender: NSMenuItem) {
        guard queue.isEmpty, let volume = sender.representedObject as? Volume,
              volume.blocked == nil else { return }
        queue.append(volume)
        eject(volume, removed: nil)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func openSettings() {
        refresh()
        if settings == nil {
            let view = SettingsView(preferences: prefs, volumes: volumes)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable]
            window.title = "Réglages de RetroEject"
            window.isReleasedWhenClosed = false
            window.center()
            settings = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    private func enqueue(_ volume: Volume) {
        guard !queue.contains(where: { $0.bsd == volume.bsd }) else { return }
        queue.append(volume)
        if queue.count == 1 { perform(#selector(processNext), with: nil, afterDelay: 0) }
    }

    @objc private func processNext() {
        guard let volume = queue.first else { return }
        guard volume.blocked == nil, Volume.mounted().contains(volume) else { finishChanged(); return }
        var clean = prefs.rule(for: volume)?.automatic
        if clean == nil {
            let alert = NSAlert()
            alert.messageText = "Nettoyer « \(volume.name) » avant l’éjection ?"
            let size = ByteCountFormatter.string(fromByteCount: Int64(volume.bytes), countStyle: .decimal)
            alert.informativeText = "\(volume.bsd) · \(size)\nSuppression définitive des éléments sélectionnés dans les réglages. Les fichiers ._* peuvent contenir des ressources Mac."
            alert.addButton(withTitle: "Nettoyer et éjecter")
            alert.addButton(withTitle: "Éjecter sans nettoyer")
            alert.addButton(withTitle: "Annuler").keyEquivalent = "\u{1b}"
            alert.showsSuppressionButton = volume.id != nil
            alert.suppressionButton?.title = "Mémoriser ce choix pour ce volume"
            NSApp.activate(ignoringOtherApps: true)
            let answer = alert.runModal()
            guard answer == .alertFirstButtonReturn || answer == .alertSecondButtonReturn else {
                finish(); return
            }
            clean = answer == .alertFirstButtonReturn
            guard Volume.mounted().contains(volume) else { finishChanged(); return }
            if let id = volume.id, alert.suppressionButton?.state == .on {
                prefs.rules[id] = Rule(name: volume.name, automatic: clean == true)
            }
        }
        guard clean == true, prefs.rule(for: volume)?.automatic != false else {
            eject(volume, removed: nil); return
        }
        cleanVolume(volume, patterns: prefs.patterns)
    }

    private func cleanVolume(_ volume: Volume, patterns: Set<String>, deep: Set<String> = []) {
        item.button?.image = nil
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                var skipped: [String] = []
                let count = try Cleaner.clean(root: volume.root, device: volume.device, patterns: patterns) {
                    skipped.append($0)
                }
                return (count, skipped)
            }
            DispatchQueue.main.async {
                switch result {
                case .success(let summary):
                    if deep.isEmpty {
                        self.eject(volume, removed: summary.0, skipped: summary.1.map { "Non supprimé : \($0)" })
                        return
                    }
                    guard self.prefs.rule(for: volume)?.automatic != false,
                          deep.isSubset(of: self.prefs.patterns), Volume.mounted().contains(volume) else {
                        self.finishChanged(); return
                    }
                    self.deepClient.run(volume: volume, patterns: deep) { count, notes, failure in
                        if let failure {
                            self.error("Éjection interrompue : \(failure)")
                            self.finish()
                        } else {
                            self.eject(volume, removed: summary.0 + count, skipped: notes)
                        }
                    }
                case .failure(let failure):
                    self.error("Nettoyage interrompu. Le volume n’a pas été éjecté.\n\(failure.localizedDescription)")
                    self.finish()
                }
            }
        }
    }

    private func eject(_ volume: Volume, removed: Int?, skipped: [String] = []) {
        guard Volume.mounted().contains(volume) else { finishChanged(); return }
        arbitration.eject(bsd: volume.bsd) { failure in
            if let failure { self.error(failure) }
            else {
                self.lastResult = "\(volume.name) éjecté" + (removed.map { " · \($0) suppression(s)" } ?? "")
                if !skipped.isEmpty {
                    self.lastResult? += " · " + skipped.joined(separator: " · ")
                }
            }
            self.finish()
        }
    }

    private func finishChanged() {
        error("Le support a changé ou n’est plus disponible. Opération arrêtée.")
        finish()
    }

    private func finish() {
        queue.removeFirst()
        restoreIcon()
        refresh()
        if !queue.isEmpty { perform(#selector(processNext), with: nil, afterDelay: 0) }
    }

    private func restoreIcon() {
        spinner.stopAnimation(nil)
        item.button?.image = ejectIcon
    }

    private func error(_ message: String) {
        restoreIcon()
        lastResult = nil
        let alert = NSAlert()
        alert.messageText = "RetroEject"
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
