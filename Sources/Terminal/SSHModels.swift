import Foundation

enum SSHAuthKind: String, Codable, CaseIterable, Identifiable {
    case password
    case ed25519Key

    var id: String { rawValue }
}

struct SSHProfile: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var host: String
    var port: Int = 22
    var username: String
    var authKind: SSHAuthKind = .password

    var displayLabel: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "\(username)@\(host)"
            : name
    }

    var hostKeyID: String {
        "\(host.lowercased()):\(port)"
    }

    var passwordAccount: String {
        "ssh.pass.\(id.uuidString)"
    }

    var privateKeyAccount: String {
        "ssh.key.\(id.uuidString)"
    }
}

enum TerminalConnectionState: Equatable {
    case local
    case connecting(String)
    case connected(String)
    case failed(String)
}

/// TOFU (Trust On First Use) host key fingerprint store.
enum SSHKnownHostsStore {
    private static let key = "sshKnownHostFingerprints"

    static func loadAll() -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
    }

    static func verifyOrTrust(hostID: String, fingerprint: String) -> Bool {
        var map = loadAll()
        if let saved = map[hostID] {
            return saved == fingerprint
        }
        map[hostID] = fingerprint
        UserDefaults.standard.set(map, forKey: key)
        return true
    }

    static func clearAll() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

struct SFTPFileEntry: Identifiable, Hashable {
    var id: String { path }
    let name: String
    let path: String
    let isDirectory: Bool
    let size: Int64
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

    func saveProfile(_ profile: SSHProfile, password: String?, privateKey: String?) {
        if let idx = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[idx] = profile
        } else {
            profiles.append(profile)
        }
        persist()
        if let password, !password.isEmpty {
            try? keychain.save(password, account: profile.passwordAccount)
        }
        if let privateKey, !privateKey.isEmpty {
            try? keychain.save(privateKey, account: profile.privateKeyAccount)
        }
    }

    func deleteProfile(_ profile: SSHProfile) {
        profiles.removeAll { $0.id == profile.id }
        keychain.delete(account: profile.passwordAccount)
        keychain.delete(account: profile.privateKeyAccount)
        persist()
    }

    func password(for profile: SSHProfile) -> String {
        keychain.read(account: profile.passwordAccount) ?? ""
    }

    func privateKey(for profile: SSHProfile) -> String {
        keychain.read(account: profile.privateKeyAccount) ?? ""
    }

    private func persist() {
        if let encoded = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
}
