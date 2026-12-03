import Foundation

/// One of the pre-programmed "SPECIAL SIM CARDS".
///
/// Each physical card carries a printed number (100, 101, ...). The mapping of
/// card number to MSISDN lives in `Resources/SIMMapping.json`, which is part of
/// the repository and bundled into the app, so editing that file is all that is
/// needed to change which number a card stands for.
struct SpecialSIM: Identifiable, Hashable {
    /// Card number printed on the SIM. Doubles as the identity.
    let id: Int

    /// The MSISDN (international format, with leading `+`) assigned to the card.
    let msisdn: String

    /// Human-readable label for lists and headings.
    var title: String { "SIM \(id)" }

    /// One entry of `SIMMapping.json`.
    private struct Entry: Decodable {
        /// Card number printed on the SIM.
        let number: Int
        /// MSISDN provisioned on that SIM.
        let msisdn: String
    }

    /// Top-level shape of `SIMMapping.json`.
    private struct Mapping: Decodable {
        /// All mapped SIMs, in display order.
        let sims: [Entry]
    }

    /// The set of special SIMs, loaded from the bundled mapping file.
    ///
    /// An empty list results if the file is missing or malformed.
    static let all: [SpecialSIM] = load()

    /// Reads and decodes `SIMMapping.json` from the app bundle.
    ///
    /// - Returns: The SIMs in file order, or `[]` on any failure.
    private static func load() -> [SpecialSIM] {
        guard let url = Bundle.main.url(forResource: "SIMMapping", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let mapping = try? JSONDecoder().decode(Mapping.self, from: data)
        else { return [] }
        return mapping.sims.map { SpecialSIM(id: $0.number, msisdn: $0.msisdn) }
    }
}
