import Foundation
import SwiftUI
import UIKit
import SwiftTerm

@MainActor
final class TerminalSessionController: ObservableObject {
    private(set) var persistentView: TerminalView?
    weak var terminalView: TerminalView?
    weak var workspaceStore: WorkspaceStore?

    @Published var state: TerminalConnectionState = .local
    @Published var activeProfile: SSHProfile?
    @Published var cols: Int = 80
    @Published var rows: Int = 24

    let sshService = SSHService()
    private var localLineBuffer = ""
    private var inEscapeSequence = false
    private var didPrintWelcome = false

    /// Reuses a single persistent `TerminalView` so hiding/reopening preserves scrollback and live SSH output (TERM-03).
    func makeOrReuseView(delegate: TerminalViewDelegate, workspaceStore: WorkspaceStore) -> TerminalView {
        if let existing = persistentView {
            existing.removeFromSuperview()
            existing.terminalDelegate = delegate
            attach(existing, workspaceStore: workspaceStore)
            return existing
        }
        let view = TerminalView(frame: .zero)
        view.backgroundColor = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        view.nativeForegroundColor = UIColor(white: 0.92, alpha: 1.0)
        view.nativeBackgroundColor = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        view.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        view.terminalDelegate = delegate
        self.persistentView = view
        attach(view, workspaceStore: workspaceStore)
        return view
    }

    func attach(_ view: TerminalView, workspaceStore: WorkspaceStore) {
        self.terminalView = view
        self.workspaceStore = workspaceStore
        if !didPrintWelcome {
            didPrintWelcome = true
            writeLocal("NotVSCode Terminal (local shell)\r\n")
            writeLocal("Type 'help' for commands or connect to an SSH host.\r\n\r\n")
            printPrompt()
        }
    }

    func clear() {
        guard let tv = terminalView else { return }
        tv.feed(text: "\u{1B}[2J\u{1B}[H")
        if case .local = state {
            printPrompt()
        }
    }

    func connectSSH(profile: SSHProfile, secret: String) {
        activeProfile = profile
        state = .connecting(profile.displayLabel)
        writeLocal("\r\nConnecting to \(profile.username)@\(profile.host):\(profile.port)...\r\n")

        let currentCols = cols
        let currentRows = rows
        Task {
            do {
                try await sshService.connect(
                    profile: profile,
                    secret: secret,
                    cols: currentCols,
                    rows: currentRows,
                    onOutput: { [weak self] bytes in
                        Task { @MainActor in
                            self?.terminalView?.feed(byteArray: bytes[...])
                        }
                    },
                    onDisconnect: { [weak self] errorMessage in
                        Task { @MainActor in
                            guard let self else { return }
                            if let errorMessage {
                                self.state = .failed(errorMessage)
                                self.writeLocal("\r\n[SSH error: \(errorMessage)]\r\n")
                            } else {
                                self.state = .local
                                self.writeLocal("\r\n[SSH session closed]\r\n")
                                self.printPrompt()
                            }
                            self.activeProfile = nil
                        }
                    }
                )
                state = .connected(profile.displayLabel)
            } catch {
                state = .failed(error.localizedDescription)
                activeProfile = nil
                writeLocal("\r\n[Connection failed: \(error.localizedDescription)]\r\n")
                printPrompt()
            }
        }
    }

    func disconnectSSH() {
        Task {
            await sshService.disconnect()
            state = .local
            activeProfile = nil
            writeLocal("\r\n[Disconnected]\r\n")
            printPrompt()
        }
    }

    func handleInput(_ data: ArraySlice<UInt8>) {
        if case .connected = state {
            let bytes = Array(data)
            Task {
                await sshService.send(bytes)
            }
            return
        }

        // Built-in lightweight local command loop over WorkspaceStore (TERM-02: UTF-8 + ignore ESC).
        let bytes = Array(data)
        var i = 0
        while i < bytes.count {
            let byte = bytes[i]
            if inEscapeSequence {
                if (0x40...0x7E).contains(byte) {
                    inEscapeSequence = false
                }
                i += 1
                continue
            }
            if byte == 0x1B {
                inEscapeSequence = true
                i += 1
                continue
            }
            if byte == 0x0D || byte == 0x0A {
                writeLocal("\r\n")
                let cmd = localLineBuffer
                localLineBuffer = ""
                executeLocalCommand(cmd)
                if case .local = state {
                    printPrompt()
                }
                i += 1
            } else if byte == 0x7F || byte == 0x08 {
                if !localLineBuffer.isEmpty {
                    localLineBuffer.removeLast()
                    writeLocal("\u{08} \u{08}")
                }
                i += 1
            } else if byte == 0x03 {
                localLineBuffer = ""
                writeLocal("^C\r\n")
                printPrompt()
                i += 1
            } else if byte >= 0x80 {
                var seqLen = 1
                if (byte & 0xE0) == 0xC0 { seqLen = 2 }
                else if (byte & 0xF0) == 0xE0 { seqLen = 3 }
                else if (byte & 0xF8) == 0xF0 { seqLen = 4 }
                let end = min(i + seqLen, bytes.count)
                let slice = Array(bytes[i..<end])
                if let text = String(bytes: slice, encoding: .utf8) {
                    localLineBuffer.append(text)
                    writeLocal(text)
                }
                i = end
            } else if let scalar = UnicodeScalar(Int(byte)), byte >= 0x20 {
                let ch = String(scalar)
                localLineBuffer.append(ch)
                writeLocal(ch)
                i += 1
            } else {
                i += 1
            }
        }
    }

    private func printPrompt() {
        let folder = workspaceStore?.rootURL?.lastPathComponent ?? "~"
        writeLocal("\u{1B}[32mnotvscode\u{1B}[0m:\u{1B}[34m\(folder)\u{1B}[0m$ ")
    }

    private func writeLocal(_ text: String) {
        terminalView?.feed(text: text)
    }

    private func executeLocalCommand(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let parts = trimmed.split(separator: " ", maxSplits: 1).map(String.init)
        let cmd = parts[0].lowercased()
        let arg = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""

        switch cmd {
        case "help":
            writeLocal("Built-in commands: help, ls, pwd, cat <file>, touch <file>, mkdir <dir>, rm <name>, echo <text>, clear, date, whoami\r\n")
            writeLocal("Tip: Tap SSH in the toolbar to connect to a real remote shell.\r\n")
        case "clear":
            terminalView?.feed(text: "\u{1B}[2J\u{1B}[H")
        case "pwd":
            writeLocal((workspaceStore?.rootURL?.path ?? "(no workspace open)") + "\r\n")
        case "whoami":
            writeLocal("mobile\r\n")
        case "date":
            writeLocal(DateFormatter.localizedString(from: Date(), dateStyle: .medium, timeStyle: .medium) + "\r\n")
        case "echo":
            writeLocal(arg + "\r\n")
        case "ls":
            guard let root = workspaceStore?.rootURL else {
                writeLocal("No workspace folder open.\r\n")
                return
            }
            let items = (try? FileManager.default.contentsOfDirectory(atPath: root.path))?.sorted() ?? []
            writeLocal(items.joined(separator: "  ") + "\r\n")
        case "cat":
            guard let root = workspaceStore?.rootURL, !arg.isEmpty else {
                writeLocal("Usage: cat <filename>\r\n")
                return
            }
            let target = root.appendingPathComponent(arg)
            if let text = try? String(contentsOf: target, encoding: .utf8) {
                writeLocal(text.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n")
            } else {
                writeLocal("cat: \(arg): No such file or unreadable\r\n")
            }
        case "touch":
            guard !arg.isEmpty else {
                writeLocal("Usage: touch <filename>\r\n")
                return
            }
            workspaceStore?.createNewFile(named: arg)
            if let err = workspaceStore?.lastError {
                writeLocal("touch: \(err.localized(in: .en))\r\n")
            } else {
                writeLocal("Created \(arg)\r\n")
            }
        case "mkdir":
            guard !arg.isEmpty else {
                writeLocal("Usage: mkdir <folder>\r\n")
                return
            }
            workspaceStore?.createNewFolder(named: arg)
            if let err = workspaceStore?.lastError {
                writeLocal("mkdir: \(err.localized(in: .en))\r\n")
            } else {
                writeLocal("Created directory \(arg)\r\n")
            }
        case "rm":
            guard let root = workspaceStore?.rootURL, !arg.isEmpty else {
                writeLocal("Usage: rm [-r] <name>\r\n")
                return
            }
            var recursive = false
            let parts = arg.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            var targets: [String] = []
            for p in parts {
                if p == "-r" || p == "-R" || p == "-rf" || p == "-fr" {
                    recursive = true
                } else {
                    targets.append(p)
                }
            }
            guard let relName = targets.first, targets.count == 1 else {
                writeLocal("Usage: rm [-r] <name>\r\n")
                return
            }
            if relName == "." || relName == ".." || relName == "/" {
                writeLocal("rm: refusing to remove '\(relName)'\r\n")
                return
            }
            let rootResolved = root.standardizedFileURL.resolvingSymlinksInPath().path
            let target = root.appendingPathComponent(relName).standardizedFileURL.resolvingSymlinksInPath()
            guard target.path.hasPrefix(rootResolved + "/") else {
                writeLocal("rm: refusing to remove path outside or equal to workspace root\r\n")
                return
            }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isDir) else {
                writeLocal("rm: \(relName): No such file or directory\r\n")
                return
            }
            if isDir.boolValue && !recursive {
                writeLocal("rm: \(relName): is a directory (use rm -r)\r\n")
                return
            }
            do {
                try FileManager.default.removeItem(at: target)
                workspaceStore?.reloadTree()
                workspaceStore?.refreshGitStatus()
                writeLocal("Removed \(relName)\r\n")
            } catch {
                writeLocal("rm: \(error.localizedDescription)\r\n")
            }
        default:
            writeLocal("\(cmd): local command not found (type 'help' or connect via SSH)\r\n")
        }
    }
}

struct SwiftTermView: UIViewRepresentable {
    @ObservedObject var controller: TerminalSessionController
    @EnvironmentObject private var workspaceStore: WorkspaceStore

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> TerminalView {
        controller.makeOrReuseView(delegate: context.coordinator, workspaceStore: workspaceStore)
    }

    func updateUIView(_ uiView: TerminalView, context: Context) {
        controller.workspaceStore = workspaceStore
        uiView.terminalDelegate = context.coordinator
    }

    final class Coordinator: NSObject, TerminalViewDelegate {
        let controller: TerminalSessionController

        init(controller: TerminalSessionController) {
            self.controller = controller
        }

        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            Task { @MainActor in
                controller.handleInput(data)
            }
        }

        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            Task { @MainActor in
                controller.cols = newCols
                controller.rows = newRows
                if case .connected = controller.state {
                    await controller.sshService.resize(cols: newCols, rows: newRows)
                }
            }
        }

        func setTerminalTitle(source: TerminalView, title: String) {}
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func scrolled(source: TerminalView, position: Double) {}
        func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
            if let url = URL(string: link) {
                UIApplication.shared.open(url)
            }
        }
        func clipboardCopy(source: TerminalView, content: Data) {
            if let str = String(data: content, encoding: .utf8) {
                UIPasteboard.general.string = str
            }
        }
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    }
}
