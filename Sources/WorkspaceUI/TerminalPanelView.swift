import SwiftUI

struct TerminalPanelView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings

    @ObservedObject var controller: TerminalSessionController
    @StateObject private var profileStore = SSHProfileStore()
    @State private var showSSHSheet = false
    @State private var showSFTPSheet = false

    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            SwiftTermView(controller: controller)
                .environmentObject(store)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(red: 0.08, green: 0.09, blue: 0.11))
        .sheet(isPresented: $showSSHSheet) {
            SSHConnectionSheet(profileStore: profileStore) { profile, secret in
                controller.connectSSH(profile: profile, secret: secret)
            }
            .environmentObject(settings)
        }
        .sheet(isPresented: $showSFTPSheet) {
            SFTPBrowserView(
                sshService: controller.sshService,
                hostLabel: controller.activeProfile?.displayLabel ?? "SSH"
            )
            .environmentObject(settings)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Label(settings.s(.terminalTitle), systemImage: "terminal")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)

            statusBadge

            Spacer()

            switch controller.state {
            case .connected:
                Button {
                    showSFTPSheet = true
                } label: {
                    Label(settings.s(.sshSftpLabel), systemImage: "folder.badge.gearshape")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button {
                    controller.disconnectSSH()
                } label: {
                    Label(settings.s(.sshDisconnect), systemImage: "eject")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            case .connecting:
                Button {
                    controller.disconnectSSH()
                } label: {
                    Label(settings.s(.sshDisconnect), systemImage: "eject")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            case .local, .failed:
                Button {
                    showSSHSheet = true
                } label: {
                    Label(settings.s(.sshTitle), systemImage: "network")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            Button {
                controller.clear()
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(settings.s(.terminalClear))

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(settings.s(.cancel))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.45))
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch controller.state {
        case .local:
            Text(settings.s(.terminalLocal))
                .font(.compatMono(.caption2))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 4))
        case .connecting(let label):
            Text("\(settings.s(.sshConnecting)): \(label)")
                .font(.compatMono(.caption2))
                .foregroundStyle(.orange)
                .lineLimit(1)
        case .connected(let label):
            Text(label)
                .font(.compatMono(.caption2))
                .foregroundStyle(.green)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.green.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .lineLimit(1)
        case .failed:
            Text(settings.s(.sshFailed))
                .font(.compatMono(.caption2))
                .foregroundStyle(.red)
        }
    }
}
