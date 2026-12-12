import SwiftUI
import Core

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    let volumes: [Volume]

    private typealias LocalState<Value> = SwiftUI.State<Value>
    @LocalState private var showPatterns = false
    @LocalState private var draft = ""
    @LocalState private var confirmReset = false

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "eject.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Intercepter les éjections").font(.headline)
                    Text("Appliquer les règles de nettoyage avant l’éjection.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Intercepter les éjections", isOn: $preferences.intercept)
                    .labelsHidden().toggleStyle(.switch)
            }

            Picker("Réglages", selection: $showPatterns) {
                Text("Volumes").tag(false)
                Text("Fichiers à nettoyer").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            if showPatterns {
                patternSettings
            } else {
                volumeSettings
            }
        }
        .padding(20)
        .frame(width: 540, height: 438)
    }

    private var offlineIDs: [String] {
        let connected = Set(volumes.compactMap(\.id))
        return preferences.rules.keys.filter { !connected.contains($0) }.sorted {
            let a = preferences.rules[$0]?.name ?? $0
            let b = preferences.rules[$1]?.name ?? $1
            return a == b ? $0 < $1 : a.localizedStandardCompare(b) == .orderedAscending
        }
    }

    private var volumeSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            List {
                Section("Connectés") {
                    if volumes.isEmpty {
                        Text("Aucun volume connecté").foregroundStyle(.secondary)
                    }
                    ForEach(volumes, id: \.bsd) { volume in
                        volumeRow(name: volume.name, id: volume.id,
                                  device: volume.bsd, blocked: volume.blocked)
                    }
                }
                if !offlineIDs.isEmpty {
                    Section("Hors ligne") {
                        ForEach(offlineIDs, id: \.self) { id in
                            if let rule = preferences.rules[id] {
                                volumeRow(name: rule.name, id: id, device: nil, blocked: nil)
                            }
                        }
                    }
                }
            }
            .listStyle(.inset)
            .cornerRadius(8)
            Text("« Interdit » empêche le nettoyage du volume. Choisissez « Sans règle » pour supprimer une règle enregistrée.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func volumeRow(name: String, id: String?, device: String?, blocked: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: blocked != nil ? "lock.fill" : device == nil ? "externaldrive.badge.questionmark" : "externaldrive.fill")
                .foregroundStyle(.secondary).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.medium).lineLimit(1).help(name)
                let detail = blocked ?? (id == nil ? "Identifiant indisponible" : device ?? id ?? "")
                Text(detail).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(2).truncationMode(.middle).help(detail)
            }
            Spacer()
            if let id {
                if blocked == nil {
                    Picker("Nettoyage de \(name)", selection: Binding<Bool?>(
                        get: { preferences.rules[id]?.automatic },
                        set: { choice in
                            preferences.rules[id] = choice.map { Rule(name: name, automatic: $0) }
                        }
                    )) {
                        Text("Sans règle").tag(nil as Bool?)
                        Text("Automatique").tag(Optional(true))
                        Text("Interdit").tag(Optional(false))
                    }
                    .labelsHidden().frame(width: 146)
                } else if let rule = preferences.rules[id] {
                    Text(rule.automatic ? "Automatique" : "Interdit").foregroundStyle(.secondary)
                    Button("Supprimer la règle") { preferences.rules[id] = nil }
                        .controlSize(.small).buttonStyle(.bordered)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var validation: String? {
        if draft.isEmpty { return nil }
        if preferences.patterns.contains(draft) { return "Ce nom figure déjà dans la liste." }
        if !Cleaner.valid(draft) { return "Saisissez un nom de fichier caché valide." }
        return nil
    }

    private func addPattern() {
        guard !draft.isEmpty, validation == nil else { return }
        preferences.patterns.insert(draft)
        draft = ""
    }

    private var patternSettings: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Éléments à supprimer").font(.headline)
                Spacer()
                Button("Rétablir les valeurs par défaut…") { confirmReset = true }
                    .controlSize(.small)
                    .disabled(preferences.patterns == Cleaner.defaults)
                    .alert("Rétablir la liste par défaut ?", isPresented: $confirmReset) {
                        Button("Annuler", role: .cancel) {}
                        Button("Rétablir", role: .destructive) { preferences.patterns = Cleaner.defaults }
                    } message: {
                        Text("La liste actuelle sera remplacée et vos ajouts seront supprimés.")
                    }
            }
            List {
                if preferences.patterns.isEmpty {
                    Text("Aucun élément à supprimer").foregroundStyle(.secondary)
                }
                ForEach(preferences.patterns.sorted(), id: \.self) { pattern in
                    HStack {
                        Text(pattern).font(.system(.body, design: .monospaced))
                            .lineLimit(1).truncationMode(.middle).help(pattern)
                        Spacer()
                        Button { preferences.patterns.remove(pattern) } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Retirer \(pattern) de la liste")
                        .accessibilityLabel("Retirer \(pattern) de la liste")
                    }
                    .padding(.vertical, 2)
                }
            }
            .listStyle(.inset)
            .cornerRadius(8)
            HStack {
                TextField("Nom exact, par exemple .cache-local", text: $draft)
                    .textFieldStyle(.roundedBorder).onSubmit(addPattern)
                Button("Ajouter", action: addPattern)
                    .disabled(draft.isEmpty || validation != nil)
            }
            if let validation {
                Text(validation).font(.caption).foregroundStyle(.red)
            }
            Text("Fichiers par nom exact dans tous les dossiers. ._* cible les fichiers AppleDouble. Dossiers à la racine uniquement : .Trashes et .TemporaryItems doivent être vides.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
