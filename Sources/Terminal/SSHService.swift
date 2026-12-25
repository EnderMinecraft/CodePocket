import Foundation
import Crypto
import Citadel
import NIO
import NIOSSH

/// TOFU host key validator thay cho `.acceptAnything()` — tin cậy lần đầu và chặn nếu fingerprint thay đổi.
final class TOFUHostKeyValidator: NIOSSHClientServerAuthenticationDelegate, @unchecked Sendable {
    private let hostID: String

    init(hostID: String) {
        self.hostID = hostID
    }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let openSSH = String(openSSHPublicKey: hostKey)
        let digest = SHA256.hash(data: Data(openSSH.utf8))
        let fingerprint = digest.map { String(format: "%02x", $0) }.joined()

        if SSHKnownHostsStore.verifyOrTrust(hostID: hostID, fingerprint: fingerprint) {
            validationCompletePromise.succeed(())
        } else {
            let err = NSError(
                domain: "NotVSCode.SSH",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: "Host key mismatch for \(hostID). Reset Known Hosts in SSH settings if the server was reinstalled."]
            )
            validationCompletePromise.fail(err)
        }
    }
}

/// Quản lý kết nối SSH tương tác và SFTP bằng Citadel 0.11.1 bên trong actor.
actor SSHService {
    private var client: SSHClient?
    private var sessionTask: Task<Void, Never>?
    private var stdinWriter: TTYStdinWriter?

    func connect(
        profile: SSHProfile,
        secret: String,
        cols: Int,
        rows: Int,
        onOutput: @escaping @Sendable ([UInt8]) -> Void,
        onDisconnect: @escaping @Sendable (String?) -> Void
    ) async throws {
        await disconnect()

        let authMethod = try Self.makeAuthMethod(profile: profile, secret: secret)
        let validator = SSHHostKeyValidator.custom(TOFUHostKeyValidator(hostID: profile.hostKeyID))

        let settings = SSHClientSettings(
            host: profile.host,
            port: profile.port,
            authenticationMethod: { authMethod },
            hostKeyValidator: validator
        )

        let sshClient = try await SSHClient.connect(to: settings)
        self.client = sshClient

        let safeCols = max(cols, 40)
        let safeRows = max(rows, 12)

        sessionTask = Task {
            do {
                try await sshClient.withPTY(
                    SSHChannelRequestEvent.PseudoTerminalRequest(
                        wantReply: true,
                        term: "xterm-256color",
                        terminalCharacterWidth: safeCols,
                        terminalRowHeight: safeRows,
                        terminalPixelWidth: 0,
                        terminalPixelHeight: 0,
                        terminalModes: .init([.ECHO: 1])
                    )
                ) { ttyOutput, writer in
                    await self.setWriter(writer)
                    for try await chunk in ttyOutput {
                        switch chunk {
                        case .stdout(var buffer), .stderr(var buffer):
                            if let bytes = buffer.readBytes(length: buffer.readableBytes), !bytes.isEmpty {
                                onOutput(bytes)
                            }
                        }
                    }
                }
                await self.clearSession()
                onDisconnect(nil)
            } catch is CancellationError {
                await self.clearSession()
                onDisconnect(nil)
            } catch {
                await self.clearSession()
                onDisconnect(error.localizedDescription)
            }
        }
    }

    func resize(cols: Int, rows: Int) async {
        guard cols > 0, rows > 0, let writer = stdinWriter else { return }
        try? await writer.changeSize(cols: cols, rows: rows, pixelWidth: 0, pixelHeight: 0)
    }

    func send(_ bytes: [UInt8]) async {
        guard let writer = stdinWriter, !bytes.isEmpty else { return }
        var buffer = ByteBufferAllocator().buffer(capacity: bytes.count)
        buffer.writeBytes(bytes)
        try? await writer.write(buffer)
    }

    func disconnect() async {
        sessionTask?.cancel()
        sessionTask = nil
        stdinWriter = nil
        if let active = client {
            client = nil
            try? await active.close()
        }
    }

    // MARK: - SFTP Operations

    func listRemoteDirectory(at path: String) async throws -> [SFTPFileEntry] {
        guard let client else {
            throw NSError(domain: "NotVSCode.SFTP", code: 1, userInfo: [NSLocalizedDescriptionKey: "No active SSH connection."])
        }
        return try await client.withSFTP { sftp in
            let resolved = try await sftp.getRealPath(atPath: path)
            let groups = try await sftp.listDirectory(atPath: resolved)
            var entries: [SFTPFileEntry] = []
            for group in groups {
                for comp in group.components {
                    let name = comp.filename
                    guard name != "." && name != ".." else { continue }
                    let fullPath = resolved == "/" ? "/\(name)" : "\(resolved)/\(name)"
                    let isDir = ((comp.attributes.permissions ?? 0) & 0o040000) != 0
                    let size = Int64(comp.attributes.size ?? 0)
                    entries.append(SFTPFileEntry(name: name, path: fullPath, isDirectory: isDir, size: size))
                }
            }
            return entries.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
    }

    func readRemoteFile(at path: String) async throws -> String {
        guard let client else {
            throw NSError(domain: "NotVSCode.SFTP", code: 1, userInfo: [NSLocalizedDescriptionKey: "No active SSH connection."])
        }
        return try await client.withSFTP { sftp in
            var buffer = try await sftp.withFile(filePath: path, flags: .read) { file in
                try await file.readAll()
            }
            let bytes = buffer.readBytes(length: buffer.readableBytes) ?? []
            guard let text = String(bytes: bytes, encoding: .utf8) else {
                throw NSError(
                    domain: "NotVSCode.SFTP",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "File is not valid UTF-8. Binary files cannot be edited safely."]
                )
            }
            return text
        }
    }

    func writeRemoteFile(at path: String, content: String) async throws {
        guard let client else {
            throw NSError(domain: "NotVSCode.SFTP", code: 1, userInfo: [NSLocalizedDescriptionKey: "No active SSH connection."])
        }
        try await client.withSFTP { sftp in
            let originalAttrs = try? await sftp.getAttributes(at: path)
            let tmpPath = "\(path).notvscode.tmp.\(UUID().uuidString.prefix(8))"
            do {
                try await sftp.withFile(
                    filePath: tmpPath,
                    flags: [.write, .create, .truncate],
                    attributes: SFTPFileAttributes(permissions: originalAttrs?.permissions)
                ) { file in
                    var buffer = ByteBufferAllocator().buffer(capacity: content.utf8.count)
                    buffer.writeString(content)
                    try await file.write(buffer)
                }
                try await sftp.rename(at: tmpPath, to: path)
            } catch {
                // Clean up temp file if anything failed; keep original untouched when possible.
                try? await sftp.remove(at: tmpPath)
                throw error
            }
        }
    }

    // MARK: - Helpers

    private func setWriter(_ writer: TTYStdinWriter) {
        self.stdinWriter = writer
    }

    private func clearSession() {
        self.stdinWriter = nil
        self.sessionTask = nil
    }

    private static func makeAuthMethod(profile: SSHProfile, secret: String) throws -> SSHAuthenticationMethod {
        switch profile.authKind {
        case .password:
            return .passwordBased(username: profile.username, password: secret)
        case .ed25519Key:
            let key = try parseEd25519PrivateKey(secret)
            return .ed25519(username: profile.username, privateKey: key)
        }
    }

    /// Hỗ trợ raw base64 32-byte seed hoặc PEM/OpenSSH Ed25519 private key không mã hoá.
    private static func parseEd25519PrivateKey(_ input: String) throws -> Curve25519.Signing.PrivateKey {
        let stripped = input
            .components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .joined()

        guard let data = Data(base64Encoded: stripped) else {
            throw NSError(domain: "NotVSCode.SSH", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid Base64 Ed25519 private key."])
        }

        if data.count == 32 {
            return try Curve25519.Signing.PrivateKey(rawRepresentation: data)
        }

        // OpenSSH private key format (`openssh-key-v1\0`): scan for ssh-ed25519 private section (64-byte keypair -> first 32 bytes seed).
        let bytes = [UInt8](data)
        let marker = Array("ssh-ed25519".utf8)
        if let seed = extractOpenSSHEd25519Seed(from: bytes, marker: marker) {
            return try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
        }

        throw NSError(domain: "NotVSCode.SSH", code: 3, userInfo: [NSLocalizedDescriptionKey: "Unsupported Ed25519 key format. Paste an unencrypted OpenSSH Ed25519 key or 32-byte Base64 seed."])
    }

    private static func extractOpenSSHEd25519Seed(from bytes: [UInt8], marker: [UInt8]) -> Data? {
        func readU32(_ idx: inout Int) -> Int? {
            guard idx + 4 <= bytes.count else { return nil }
            let val = (Int(bytes[idx]) << 24) | (Int(bytes[idx+1]) << 16) | (Int(bytes[idx+2]) << 8) | Int(bytes[idx+3])
            idx += 4
            return val
        }
        guard bytes.count > 64 else { return nil }
        let magic = Array("openssh-key-v1\0".utf8)
        guard Array(bytes.prefix(magic.count)) == magic else { return nil }
        var idx = magic.count
        guard let cipherLen = readU32(&idx), idx + cipherLen <= bytes.count else { return nil }
        idx += cipherLen
        guard let kdfLen = readU32(&idx), idx + kdfLen <= bytes.count else { return nil }
        idx += kdfLen
        guard let kdfOptsLen = readU32(&idx), idx + kdfOptsLen <= bytes.count else { return nil }
        idx += kdfOptsLen
        guard let keyCount = readU32(&idx), keyCount >= 1 else { return nil }
        guard let pubLen = readU32(&idx), idx + pubLen <= bytes.count else { return nil }
        idx += pubLen
        guard let privBlobLen = readU32(&idx), idx + privBlobLen <= bytes.count else { return nil }
        var p = idx
        guard let check1 = readU32(&p), let check2 = readU32(&p), check1 == check2 else { return nil }
        guard let typeLen = readU32(&p), p + typeLen <= bytes.count else { return nil }
        guard Array(bytes[p..<p+typeLen]) == marker else { return nil }
        p += typeLen
        guard let pubKeyLen = readU32(&p), p + pubKeyLen <= bytes.count else { return nil }
        p += pubKeyLen
        guard let privKeyPairLen = readU32(&p), privKeyPairLen >= 64, p + privKeyPairLen <= bytes.count else { return nil }
        return Data(bytes[p..<(p+32)])
    }
}
