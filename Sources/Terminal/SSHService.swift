import Foundation
import Citadel
import NIO
import NIOSSH

/// Quản lý kết nối SSH tương tác bằng Citadel (SwiftNIO SSH) bên trong actor để an toàn đa luồng.
actor SSHService {
    private var client: SSHClient?
    private var sessionTask: Task<Void, Never>?
    private var stdinWriter: TTYStdinWriter?

    func connect(
        profile: SSHProfile,
        password: String,
        cols: Int,
        rows: Int,
        onOutput: @escaping @Sendable ([UInt8]) -> Void,
        onDisconnect: @escaping @Sendable (String?) -> Void
    ) async throws {
        await disconnect()

        let settings = SSHClientSettings(
            host: profile.host,
            port: profile.port,
            authenticationMethod: {
                .passwordBased(username: profile.username, password: password)
            },
            hostKeyValidator: .acceptAnything()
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

    private func setWriter(_ writer: TTYStdinWriter) {
        self.stdinWriter = writer
    }

    private func clearSession() {
        self.stdinWriter = nil
        self.sessionTask = nil
    }
}
