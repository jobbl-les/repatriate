import Foundation

/// Static (non-secret) configuration for talking to the NMPR web service.
///
/// Credentials live separately in `AppSecrets` (git-ignored `Secrets.plist`).
enum AppConfig {
    /// Base URL of the NMPR API (from the `servers` block of nmpr-v2.yaml).
    static let baseURL = URL(string: "https://api.recipero.com/nmpr/v2")!

    /// Reason code recorded against each search. Must be one of the enum
    /// values accepted by the API (`training` is the safest default while
    /// the app is a proof of concept).
    static let reasonCode = "training"

    /// Reference recorded against each search for traceability.
    static let reference = "lwg-repatriate-demo"

    /// Ask the API to refresh network / SIM-swap / IMEI data for the MSISDN.
    /// Requires Number Intel permission on the account.
    static let updateMobileNetworkStatus = true

    /// Also return events for identifiers related to the MSISDN (e.g. IMEIs).
    static let includeRelatedEvents = true
}
