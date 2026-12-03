import Foundation

/// The `summary` block of an NMPR search response (schema `NMPR_Search_Response`).
///
/// Every property is optional because the API only returns what it knows.
struct NMPRSearchSummary: Decodable, Equatable {
    /// Protected by Recipero AssetWatch.
    let asset: Bool?
    /// A mobile network block exists.
    let blocked: Bool?
    /// A crime report exists.
    let crime: Bool?
    /// A found report exists.
    let found: Bool?
    /// An information report exists.
    let information: Bool?
    /// An insurance claim exists.
    let insurance: Bool?
    /// A loss report exists.
    let lost: Bool?
    /// An ownership record exists.
    let registered: Bool?
    /// Make/model according to ModelCheck.
    let makeModel: String?
    /// Recipero systems that have previously searched this identifier.
    let searchHistory: [String]?

    /// Top-level wrapper used only to reach the `summary` key.
    private struct Envelope: Decodable {
        /// The summary block, when present.
        let summary: NMPRSearchSummary?
    }

    /// Extracts the summary from a raw response body.
    ///
    /// - Parameter body: JSON text returned by `POST /search`.
    /// - Returns: The decoded summary, or `nil` if absent or unparseable.
    static func parse(body: String) -> NMPRSearchSummary? {
        guard let data = body.data(using: .utf8) else { return nil }
        return (try? JSONDecoder().decode(Envelope.self, from: data))?.summary
    }
}

/// A phone number attached to an account in an event.
struct NMPRPhone: Decodable, Equatable {
    /// The phone number.
    let number: String?
}

/// Owner/account details attached to an event (e.g. an ownership record).
struct NMPRAccount: Decodable, Equatable {
    /// Name on the account (as supplied; not split into first/last by the API).
    let name: String?
    /// Email address on the account.
    let email: String?
    /// Phone numbers on the account.
    let phone: [NMPRPhone]?
}

/// Organisation attached to an event (network, police force, AssetWatch owner...).
struct NMPROrganisation: Decodable, Equatable {
    /// Organisation name.
    let name: String?
    /// Contact email address.
    let contactEmail: String?
    /// Contact phone number.
    let contactNumber: String?
}

/// Number Intel details attached to an event (current network, IMEI...).
struct NMPRMsisdnInfo: Decodable, Equatable {
    /// Current network for the MSISDN.
    let onNetwork: String?
    /// Original network for the MSISDN.
    let originNetwork: String?
    /// Whether the number has been ported.
    let isPorted: Bool?
    /// IMEI associated with the MSISDN.
    let imei: String?
    /// Date of the last SIM change.
    let lastSimChange: String?
    /// Date of the last device change.
    let lastDeviceChange: String?
}

/// One history event from the search response; only the fields the app shows.
struct NMPREvent: Decodable, Equatable {
    /// Number Intel details, when the event carries them.
    let msisdnInfo: NMPRMsisdnInfo?
    /// Event type: block, unblock, crime, asset, ownership, ...
    let type: String?
    /// ISO-8601 date of the event.
    let date: String?
    /// Reference (e.g. crime report number).
    let reference: String?
    /// Organisation behind the event.
    let organisation: NMPROrganisation?
    /// Account details, for ownership-style events.
    let account: NMPRAccount?

    /// The event date parsed for sorting/display, if valid.
    var parsedDate: Date? {
        guard let date else { return nil }
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return plain.date(from: date) ?? fractional.date(from: date)
    }
}

/// The parts of a search response the result screen needs.
struct NMPRSearchResult: Decodable, Equatable {
    /// At-a-glance flags.
    let summary: NMPRSearchSummary?
    /// History events. The live API returns these under `results`.
    let results: [NMPREvent]?
    /// History events under the key the published spec uses (`events`).
    let events: [NMPREvent]?

    /// Decodes a raw response body.
    ///
    /// - Parameter body: JSON text returned by `POST /search`.
    /// - Returns: The result, or `nil` if there is no `summary` block.
    static func parse(body: String) -> NMPRSearchResult? {
        guard let data = body.data(using: .utf8),
              let result = try? JSONDecoder().decode(NMPRSearchResult.self, from: data),
              result.summary != nil else { return nil }
        return result
    }

    /// Events of one type, newest first.
    ///
    /// - Parameter type: The event type to select (e.g. "block").
    func events(ofType type: String) -> [NMPREvent] {
        (results ?? events ?? []).filter { $0.type == type }
            .sorted { ($0.parsedDate ?? .distantPast) > ($1.parsedDate ?? .distantPast) }
    }
}
