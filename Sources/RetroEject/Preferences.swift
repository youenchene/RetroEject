import Core
import Foundation
import Combine

struct Rule: Codable {
    var name: String
    var automatic: Bool
}

final class Preferences: ObservableObject {
    private let store = UserDefaults.standard
    @Published var intercept: Bool {
        didSet { store.set(intercept, forKey: "intercept") }
    }
    @Published var patterns: Set<String> {
        didSet { store.set(patterns.sorted(), forKey: "patterns") }
    }
    @Published var rules: [String: Rule] {
        didSet { store.set(try? JSONEncoder().encode(rules), forKey: "rules") }
    }

    init() {
        intercept = store.object(forKey: "intercept") as? Bool ?? true
        patterns = store.stringArray(forKey: "patterns").map { Set($0.filter(Cleaner.valid)) } ?? Cleaner.defaults
        rules = store.data(forKey: "rules").flatMap {
            try? JSONDecoder().decode([String: Rule].self, from: $0)
        } ?? [:]
    }

    func rule(for volume: Volume) -> Rule? {
        volume.id.flatMap { rules[$0] }
    }
}
