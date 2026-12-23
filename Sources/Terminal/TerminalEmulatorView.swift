import Foundation
import SwiftUI
import UIKit
import SwiftTerm

@MainActor
final class TerminalSessionController: ObservableObject {
    weak var terminalView: TerminalView?
    weak var workspaceStore: WorkspaceStore?

    @Published var state: TerminalConnectionState = .local
    @Published var activeProfile: SSHProfile?
    @Published var cols: Int = 80
    @Published var rows: Int = 24

    private let sshService = SSHService()
    private var localLineBuffer = ""
    private var didPrintWelcome = false

    func attach(_ view: TerminalView, workspaceStore: WorkspaceStore) {
        self.terminalView = view
        self.workspaceStore = workspaceStore
        if !didPrintWelcome {
            didPrintWelcome = true
            writeLocal("CodePocket Terminal (local shell)\r\n")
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

    func connectSSH(profile: SSHProfile, password: String) {
        activeProfile = profile
        state = .connecting(profile.displayLabel)
        writeLocal("\r\nConnecting to \(profile.username)@\(profile.host):\(profile.port)...\r\n")

        let currentCols = cols
        let currentRows = rows
        Task {
            do {
                try await sshService.connect(
                    profile: profile,
                    password: password,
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

        // Built-in lightweight local command loop over WorkspaceStore.
        for byte in data {
            if byte == 0x0D || byte == 0x0A { // Enter
                writeLocal("\r\n")
                let cmd = localLineBuffer
                localLineBuffer = ""
                executeLocalCommand(cmd)
                if case .local = state {
                    printPrompt()
                }
            } else if byte == 0x7F || byte == 0x08 { // Backspace
                if !localLineBuffer.isEmpty {
                    localLineBuffer.removeLast()
                    writeLocal("\u{08} \u{08}")
                }
            } else if byte == 0x03 { // Ctrl+C
                localLineBuffer = ""
                writeLocal("^C\r\n")
                printPrompt()
            } else if let scalar = UnicodeScalar(Int(byte)), byte >= 0x20 {
                let ch = String(scalar)
                localLineBuffer.append(ch)
                writeLocal(ch)
            }
        }
    }

    private func printPrompt() {
        let folder = workspaceStore?.rootURL?.lastPathComponent ?? "~"
        writeLocal("\u{1B}[32mcodepocket\u{1B}[0m:\u{1B}[34m\(folder)\u{1B}[0m$ ")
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
            writeLocal("Created \(arg)\r\n")
        case "mkdir":
            guard !arg.isEmpty else {
                writeLocal("Usage: mkdir <folder>\r\n")
                return
            }
            workspaceStore?.createNewFolder(named: arg)
            writeLocal("Created directory \(arg)\r\n")
        case "rm":
            guard let root = workspaceStore?.rootURL, !arg.isEmpty else {
                writeLocal("Usage: rm <name>\r\n")
                return
            }
            let target = root.appendingPathComponent(arg)
            do {
                try FileManager.default.removeItem(at: target)
                workspaceStore?.reloadTree()
                workspaceStore?.refreshGitStatus()
                writeLocal("Removed \(arg)\r\n")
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
        let view = TerminalView(frame: .zero)
        view.backgroundColor = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        view.nativeForegroundColor = UIColor(white: 0.92, alpha: 1.0)
        view.nativeBackgroundColor = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        view.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        view.terminalDelegate = context.coordinator
        controller.attach(view, workspaceStore: workspaceStore)
        return view
    }

    func updateUIView(_ uiView: TerminalView, context: Context) {
        controller.workspaceStore = workspaceStore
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
