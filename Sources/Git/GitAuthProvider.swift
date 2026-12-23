import Foundation

struct GitAuthProvider {
    private let keychain = KeychainStore()

    func token(for host: String) -> String? {
        keychain.read(account: "pat.\(host)")
    }

    func saveToken(_ token: String, for host: String) throws {
        try keychain.save(token, account: "pat.\(host)")
    }
}
