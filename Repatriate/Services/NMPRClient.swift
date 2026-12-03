import Foundation

/// Errors surfaced by `NMPRClient`.
enum NMPRError: LocalizedError {
    /// No credentials file has been added yet.
    case notConfigured
    /// The user has not added a Personal Access Token in Settings.
    case missingPAT
    /// Recipero rejected the user's Personal Access Token (revoked or expired).
    case invalidPAT(body: String)
    /// The OAuth2 token request was rejected or malformed.
    case tokenRequestFailed(status: Int, body: String)
    /// The server answered with something that is not an HTTP response.
    case invalidResponse
    /// Transport-level failure (offline, TLS, timeout...).
    case transport(Error)

    /// Message suitable for showing to the user.
    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return AppSecrets.missingMessage
        case .missingPAT:
            return "No Personal Access Token yet. Tap the gear icon at the top right and add your NMPR token."
        case .invalidPAT(let body):
            return "Recipero did not accept your Personal Access Token. It may have been revoked or expired. Tap the gear icon at the top right to replace it.\n\n\(body)"
        case .tokenRequestFailed(let status, let body):
            return "Token request failed (HTTP \(status)).\n\n\(body)"
        case .invalidResponse:
            return "The server returned an invalid response."
        case .transport(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}

/// The raw outcome of a search call: status code plus unparsed body text.
struct NMPRRawResult {
    /// HTTP status code returned by the service.
    let statusCode: Int
    /// Response body, pretty-printed if it was valid JSON, else verbatim.
    let body: String
    /// Full request and response as text, for the "See raw" debug view.
    /// The bearer token and the PAT are replaced by `<redacted>`.
    let exchange: String
}

/// Thin client for the NMPR v2 web service.
///
/// For now it returns the raw response so the UI can display it unparsed.
struct NMPRClient {
    /// Session used for requests; injectable so tests can stub the network.
    var session: URLSession = .shared
    /// Source of OAuth2 access tokens (shared so the token is cached).
    var tokens = TokenProvider()

    /// Perform `POST /search` for the given MSISDN.
    ///
    /// - Parameter msisdn: The identifier to search (international format).
    /// - Returns: The HTTP status code and body text, whatever they are
    ///   (non-2xx responses are returned, not thrown, so they can be shown).
    /// - Throws: `NMPRError` if unconfigured or the request cannot complete.
    func search(msisdn: String) async throws -> NMPRRawResult {
        // Refuse to call out until real credentials have been supplied.
        guard let secrets = AppSecrets.load() else { throw NMPRError.notConfigured }
        // The user's own Personal Access Token identifies them as the searcher.
        guard let pat = PATStore.current() else { throw NMPRError.missingPAT }
        // Get (or reuse) an OAuth2 access token.
        let accessToken = try await tokens.token(using: secrets)

        // Build the request from the YAML's /search definition.
        var request = URLRequest(url: AppConfig.baseURL.appendingPathComponent("search"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let payload = NMPRSearchRequest(
            identifier: msisdn,
            agentId: pat,
            reasonCode: AppConfig.reasonCode,
            reference: AppConfig.reference,
            updateMobileNetworkStatus: AppConfig.updateMobileNetworkStatus,
            includeRelatedEvents: AppConfig.includeRelatedEvents
        )
        request.httpBody = try JSONEncoder().encode(payload)

        // Text copy of the request for debugging, with secrets masked.
        var shown = payload
        shown.agentId = "<redacted>"
        let shownBody = (try? JSONEncoder().encode(shown)).map(Self.prettyPrint) ?? ""
        var requestDump = "REQUEST\n\(request.httpMethod ?? "") \(request.url?.absoluteString ?? "")\n"
        for (name, value) in (request.allHTTPHeaderFields ?? [:]).sorted(by: { $0.key < $1.key }) {
            requestDump += "\(name): \(name == "Authorization" ? "Bearer <redacted>" : value)\n"
        }
        requestDump += "\n\(shownBody)"

        // Send it, mapping transport failures into our error type.
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw NMPRError.transport(error)
        }
        guard let http = response as? HTTPURLResponse else { throw NMPRError.invalidResponse }

        let body = Self.prettyPrint(data)
        // An invalid PAT comes back as an error mentioning the agentId (per
        // Recipero's integration guide); tell the user how to fix it.
        if !(200..<300).contains(http.statusCode), body.lowercased().contains("agentid") {
            throw NMPRError.invalidPAT(body: body)
        }
        // Text copy of the response (status line, headers, body).
        var responseDump = "RESPONSE\nHTTP \(http.statusCode)\n"
        for (name, value) in http.allHeaderFields.sorted(by: { "\($0.key)" < "\($1.key)" }) {
            responseDump += "\(name): \(value)\n"
        }
        responseDump += "\n\(body)"
        return NMPRRawResult(statusCode: http.statusCode, body: body,
                             exchange: requestDump + "\n\n" + responseDump)
    }

    /// Pretty-print JSON data for display; fall back to the raw text.
    ///
    /// - Parameter data: Response body bytes.
    /// - Returns: Indented JSON if parseable, otherwise the UTF-8 string.
    static func prettyPrint(_ data: Data) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(
               withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
           let text = String(data: pretty, encoding: .utf8) {
            return text
        }
        return String(data: data, encoding: .utf8) ?? "<\(data.count) bytes, not UTF-8>"
    }
}
