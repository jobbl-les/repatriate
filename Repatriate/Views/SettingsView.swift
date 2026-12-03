import SwiftUI

/// Settings sheet where the user adds or removes their NMPR Personal Access Token.
struct SettingsView: View {
    /// The Keychain-backed PAT store.
    @ObservedObject var store: PATStore
    /// Dismisses the sheet.
    @Environment(\.dismiss) private var dismiss
    /// Text typed or pasted into the token field (cleared after saving).
    @State private var entry = ""
    /// Shows a brief "saved" confirmation.
    @State private var justSaved = false
    /// Set when the Keychain refused to store the token.
    @State private var saveFailed = false

    /// Form with the PAT field, current status and instructions.
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Paste your Personal Access Token", text: $entry)
                        .textContentType(.password)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Button("Save token") {
                        if store.save(entry) { entry = ""; justSaved = true; saveFailed = false }
                        else { saveFailed = true; justSaved = false }
                    }
                    .disabled(entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("NMPR Personal Access Token")
                } footer: {
                    Text("Searches are recorded against your NMPR user account using this token. It is stored in this phone's Keychain and sent only to Recipero.")
                }

                Section("Status") {
                    if store.hasToken {
                        Label("Token saved (ending \(store.lastFour ?? "••••"))", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                        Button("Remove token", role: .destructive) { store.remove(); justSaved = false }
                    } else {
                        Label("No token saved", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    if justSaved { Text("Saved.").font(.footnote).foregroundStyle(.secondary) }
                    if saveFailed {
                        Text("The token could not be saved to the Keychain.")
                            .font(.footnote).foregroundStyle(.red)
                    }
                }

                Section("How to get a token") {
                    Text("1. Log in to The NMPR.\n2. Choose Personal Access Tokens.\n3. Enter an application name (for example Repatriate).\n4. Copy the token shown. It is only displayed once and is valid for up to a year unless you revoke it.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(Theme.red)
    }
}
