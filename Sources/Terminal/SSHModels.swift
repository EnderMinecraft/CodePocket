import Foundation

struct SSHProfile: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var host: String
    var port: Int = 22
    var username: String

    var displayLabel: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "\(username)@\(host)"
            : name
    }

    var keychainAccount: String {
        "ssh.pass.\(id.uuidString)"
    }
}

enum TerminalConnectionState: Equatable {
    case local
    case connecting(String)
    case connected(String)
    case failed(String)
}

final class SSHProfileStore: ObservableObject {
    @Published var profiles: [SSHProfile] = []

    private let storageKey = "savedSSHProfiles"
    private let keychain = KeychainStore()

    init() {
        load()
    }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([SSHProfile].self, from: data) else {
            profiles = []
            return
        }
        profiles = decoded
    }

    func saveProfile(_ profile: SSHProfile, password: String?) {
        if let idx = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[idx] = profile
        } else {
            profiles.append(profile)
        }
        persist()
        if let password, !password.isEmpty {
            try? keychain.save(password, account: profile.keychainAccount)
        }
    }

    func deleteProfile(_ profile: SSHProfile) {
        profiles.removeAll { $0.id == profile.id }
        keychain.delete(account: profile.keychainAccount)
        persist()
    }

    func password(for profile: SSHProfile) -> String {
        keychain.read(account: profile.keychainAccount) ?? ""
    }

    private func persist() {
        if let encoded = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
}
