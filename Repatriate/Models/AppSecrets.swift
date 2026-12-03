import Foundation

/// Client credentials for the NMPR API, read from a git-ignored property list.
///
/// This is a proof-of-concept arrangement: the values live in
/// `Repatriate/Secrets.plist`, which is listed in `.gitignore` and is copied
/// into the app bundle at build time. Anyone holding the built app could
/// extract them, so use this on your own devices only. The real product
/// should use per-user sign-in, not a shared secret.
struct AppSecrets {
    /// OAuth2 client ID issued by Recipero.
    let clientId: String
    /// OAuth2 client secret issued by Recipero.
    let clientSecret: String
    /// OAuth2 token endpoint for the client-credentials grant.
    let tokenURL: URL
    /// Send the token request body as JSON (Recipero's documented format)
    /// rather than form-encoded.
    let tokenBodyIsJSON: Bool

    /// Recipero's token endpoint, used unless `token_url` overrides it.
    static let defaultTokenURL = URL(string: "https://api.recipero.com/oauth/token")!

    /// Why credentials could not be loaded, for showing to the user.
    static let missingMessage =
        "NMPR client credentials are missing or still placeholders. Fill in client_id and client_secret in Repatriate/Secrets.plist (template: Secrets.example.plist) and rebuild."

    /// Loads credentials from `Secrets.plist` in the app bundle.
    ///
    /// - Returns: The credentials, or `nil` if the file is missing, a value
    ///   is empty, or a value still holds the `REPLACE_` placeholder.
    static func load() -> AppSecrets? {
        // Find and parse the property list.
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: Any] else { return nil }

        /// Reads a required, non-placeholder string value.
        func value(_ key: String) -> String? {
            guard let text = (dict[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty, !text.hasPrefix("REPLACE_") else { return nil }
            return text
        }

        guard let clientId = value("client_id"),
              let clientSecret = value("client_secret") else { return nil }
        // Optional overrides; the user's PAT is NOT kept here (see PATStore).
        let tokenURL = value("token_url").flatMap(URL.init(string:)) ?? defaultTokenURL
        let isJSON = (dict["token_body_format"] as? String) != "form"

        return AppSecrets(clientId: clientId,
                          clientSecret: clientSecret,
                          tokenURL: tokenURL,
                          tokenBodyIsJSON: isJSON)
    }
}
