import Foundation

/// Fetches and caches OAuth2 access tokens (client-credentials grant).
///
/// The token is requested on first use and reused until shortly before it
/// expires, then requested again. An actor keeps concurrent callers from
/// triggering duplicate token requests.
actor TokenProvider {
    /// A token and the moment it stops being usable.
    private struct CachedToken {
        let value: String
        let expires: Date
    }

    /// The cached token, if any.
    private var cached: CachedToken?
    /// Session used for requests; injectable for tests.
    private let session: URLSession

    /// - Parameter session: Session used for the token request.
    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Returns a valid access token, requesting a new one if needed.
    ///
    /// - Parameter secrets: The client credentials and token endpoint.
    /// - Returns: The bearer token string.
    /// - Throws: `NMPRError` if the token request fails.
    func token(using secrets: AppSecrets) async throws -> String {
        // Reuse the cached token while it has more than a minute left.
        if let cached, cached.expires.timeIntervalSinceNow > 60 { return cached.value }

        // Build the token request.
        var request = URLRequest(url: secrets.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let fields = [
            "grant_type": "client_credentials",
            "client_id": secrets.clientId,
            "client_secret": secrets.clientSecret
        ]
        if secrets.tokenBodyIsJSON {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: fields)
        } else {
            // Standard form encoding; percent-encode everything but unreserved characters.
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
            let body = fields
                .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
                .joined(separator: "&")
            request.httpBody = Data(body.utf8)
        }

        // Send it.
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw NMPRError.transport(error)
        }
        guard let http = response as? HTTPURLResponse else { throw NMPRError.invalidResponse }

        // Parse the standard response: access_token plus expires_in seconds.
        guard (200..<300).contains(http.statusCode),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = object["access_token"] as? String else {
            throw NMPRError.tokenRequestFailed(status: http.statusCode, body: NMPRClient.prettyPrint(data))
        }
        // expires_in may arrive as a number or a string; default to 5 minutes.
        let lifetime = (object["expires_in"] as? Double)
            ?? Double(object["expires_in"] as? String ?? "") ?? 300
        cached = CachedToken(value: token, expires: Date().addingTimeInterval(lifetime))
        return token
    }
}
