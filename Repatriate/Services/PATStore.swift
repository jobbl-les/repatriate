import Foundation

/// The user's NMPR Personal Access Token, kept in the iOS Keychain.
///
/// The PAT identifies the officer making each search (sent as `agentId`).
/// It is entered by the user in Settings and never written anywhere else.
@MainActor
final class PATStore: ObservableObject {
    /// Keychain account name for the PAT.
    static let account = "nmpr-personal-access-token"

    /// Whether a PAT is currently stored (drives the Settings UI).
    @Published private(set) var hasToken: Bool

    /// Loads the stored state.
    init() {
        hasToken = KeychainStore.read(Self.account) != nil
    }

    /// The stored PAT, read straight from the Keychain.
    /// - Returns: The PAT, or `nil` if none is stored.
    nonisolated static func current() -> String? {
        KeychainStore.read(account)
    }

    /// Last four characters of the stored PAT, for display.
    var lastFour: String? {
        guard let token = KeychainStore.read(Self.account) else { return nil }
        return String(token.suffix(4))
    }

    /// Saves a PAT, trimming whitespace.
    /// - Parameter token: The pasted token.
    /// - Returns: `true` if it was saved.
    @discardableResult
    func save(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, KeychainStore.save(trimmed, account: Self.account) else { return false }
        hasToken = true
        return true
    }

    /// Deletes the stored PAT.
    func remove() {
        KeychainStore.delete(Self.account)
        hasToken = false
    }
}
