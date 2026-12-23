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

                Button(settings.s(.sshSaveAndConnect)) {
                    let port = Int(portText) ?? 22
                    let profile = SSHProfile(
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        host: host.trimmingCharacters(in: .whitespacesAndNewlines),
                        port: port,
                        username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                        authKind: authKind
                    )
                    profileStore.saveProfile(
                        profile,
                        password: authKind == .password ? password : nil,
                        privateKey: authKind == .ed25519Key ? privateKey : nil
                    )
                    let secret = authKind == .ed25519Key ? privateKey : password
                    onConnect(profile, secret)
                    dismiss()
                }
                .disabled(host.trimmingCharacters(in: .whitespaces).isEmpty || username.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Section(settings.s(.sshSecuritySection)) {
                Button(settings.s(.sshResetKnownHosts), role: .destructive) {
                    SSHKnownHostsStore.clearAll()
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
