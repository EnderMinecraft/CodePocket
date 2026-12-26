import SwiftUI

struct SSHConnectionSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var profileStore: SSHProfileStore
    let onConnect: (SSHProfile, String) -> Void

    @State private var name = ""
    @State private var host = ""
    @State private var portText = "22"
    @State private var username = ""
    @State private var authKind: SSHAuthKind = .password
    @State private var password = ""
    @State private var privateKey = ""
    @State private var editingProfileID: UUID? = nil
    @State private var knownHosts: [String: String] = SSHKnownHostsStore.loadAll()
    @State private var resetDone = false

    var body: some View {
        Form {
            if !profileStore.profiles.isEmpty {
                Section(settings.s(.sshSavedHosts)) {
                    ForEach(profileStore.profiles) { profile in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.displayLabel)
                                    .font(.subheadline.weight(.medium))
                                Text("\(profile.username)@\(profile.host):\(profile.port) • \(profile.authKind == .ed25519Key ? "Key" : "PW")")
                                    .font(.compatMono(.caption2))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(settings.s(.sshConnect)) {
                                let secret = profile.authKind == .ed25519Key
                                    ? profileStore.privateKey(for: profile)
                                    : profileStore.password(for: profile)
                                onConnect(profile, secret)
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                profileStore.deleteProfile(profile)
                            } label: {
                                Label(settings.s(.delete), systemImage: "trash")
                            }
                            Button {
                                editingProfileID = profile.id
                                name = profile.name
                                host = profile.host
                                portText = String(profile.port)
                                username = profile.username
                                authKind = profile.authKind
                                password = profileStore.password(for: profile)
                                privateKey = profileStore.privateKey(for: profile)
                            } label: {
                                Label(settings.s(.sshEditHost), systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                }
            }

            Section(settings.s(.sshNewHost)) {
                TextField(settings.s(.sshNamePlaceholder), text: $name)
                TextField(settings.s(.sshHostPlaceholder), text: $host)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField(settings.s(.sshPortPlaceholder), text: $portText)
                    .keyboardType(.numberPad)
                TextField(settings.s(.sshUsernamePlaceholder), text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Picker(settings.s(.sshAuthMethod), selection: $authKind) {
                    Text(settings.s(.sshAuthPassword)).tag(SSHAuthKind.password)
                    Text(settings.s(.sshAuthKey)).tag(SSHAuthKind.ed25519Key)
                }
                .pickerStyle(.segmented)

                if authKind == .password {
                    SecureField(settings.s(.sshPasswordPlaceholder), text: $password)
                } else {
                    TextEditor(text: $privateKey)
                        .font(.compatMono(.caption2))
                        .frame(minHeight: 90)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text(settings.s(.sshKeyHint))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Button(editingProfileID == nil ? settings.s(.sshSaveAndConnect) : settings.s(.sshUpdateAndConnect)) {
                    let port = Int(portText) ?? 22
                    let profile = SSHProfile(
                        id: editingProfileID ?? UUID(),
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        host: host.trimmingCharacters(in: .whitespacesAndNewlines),
                        port: port,
                        username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                        authKind: authKind
                    )
                    let saved = profileStore.saveProfile(
                        profile,
                        password: authKind == .password ? password : nil,
                        privateKey: authKind == .ed25519Key ? privateKey : nil
                    )
                    let secret = authKind == .ed25519Key ? privateKey : password
                    editingProfileID = nil
                    onConnect(saved, secret)
                    dismiss()
                }
                .disabled(host.trimmingCharacters(in: .whitespaces).isEmpty || username.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Section(settings.s(.sshSecuritySection)) {
                if knownHosts.isEmpty {
                    Text(settings.s(.sshKnownHostsEmpty))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(knownHosts.keys.sorted(), id: \.self) { hostID in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hostID)
                                    .font(.compatMono(.caption, weight: .medium))
                                Text(String((knownHosts[hostID] ?? "").prefix(24)) + "…")
                                    .font(.compatMono(.caption2))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                SSHKnownHostsStore.remove(hostID: hostID)
                                knownHosts = SSHKnownHostsStore.loadAll()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                Button(settings.s(.sshResetKnownHosts), role: .destructive) {
                    SSHKnownHostsStore.clearAll()
                    knownHosts = [:]
                    resetDone = true
                }
                if resetDone {
                    Text(settings.s(.sshKnownHostsCleared))
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
        }
        .navigationTitle(settings.s(.sshTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(settings.s(.done)) { dismiss() }
            }
        }
        .compatNavigationContainer()
    }
}
