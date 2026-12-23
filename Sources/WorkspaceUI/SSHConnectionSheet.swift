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
    @State private var password = ""

    var body: some View {
        Form {
            if !profileStore.profiles.isEmpty {
                Section(settings.s(.sshSavedHosts)) {
                    ForEach(profileStore.profiles) { profile in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.displayLabel)
                                    .font(.subheadline.weight(.medium))
                                Text("\(profile.username)@\(profile.host):\(profile.port)")
                                    .font(.compatMono(.caption2))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(settings.s(.sshConnect)) {
                                let pw = profileStore.password(for: profile)
                                onConnect(profile, pw)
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
                SecureField(settings.s(.sshPasswordPlaceholder), text: $password)

                Button(settings.s(.sshSaveAndConnect)) {
                    let port = Int(portText) ?? 22
                    let profile = SSHProfile(
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        host: host.trimmingCharacters(in: .whitespacesAndNewlines),
                        port: port,
                        username: username.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                    profileStore.saveProfile(profile, password: password)
                    onConnect(profile, password)
                    dismiss()
                }
                .disabled(host.trimmingCharacters(in: .whitespaces).isEmpty || username.trimmingCharacters(in: .whitespaces).isEmpty)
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
