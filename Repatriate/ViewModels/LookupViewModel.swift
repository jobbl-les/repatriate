import Foundation

/// Drives the SIM lookup flow: pick SIM -> insert & wait -> search -> result.
@MainActor
final class LookupViewModel: ObservableObject {
    /// Where the user currently is in the flow.
    enum Phase: Equatable {
        /// Choosing which numbered SIM is being used.
        case selecting
        /// Instructed to insert the SIM and wait for the network symbol.
        case waitingForNetwork(SpecialSIM)
        /// API call in flight.
        case searching(SpecialSIM)
        /// Search succeeded; the parsed summary to display.
        case summary(SpecialSIM, NMPRSearchResult, raw: String, exchange: String)
        /// Search failed or returned something unreadable; text to display.
        case failure(SpecialSIM, String, exchange: String)
    }

    /// Current step of the flow; the views switch on this.
    @Published private(set) var phase: Phase = .selecting

    /// Client used for the search call.
    private let client: NMPRClient

    /// - Parameter client: The NMPR client (injectable for tests/previews).
    init(client: NMPRClient = NMPRClient()) {
        self.client = client
    }

    /// The user picked a numbered SIM; show the insert-and-wait instructions.
    /// - Parameter sim: The selected special SIM.
    func select(_ sim: SpecialSIM) {
        phase = .waitingForNetwork(sim)
    }

    /// The user confirms the network symbol is showing; run the search.
    /// - Parameter sim: The SIM whose MSISDN should be looked up.
    func networkSymbolAppeared(for sim: SpecialSIM) async {
        phase = .searching(sim)
        do {
            let result = try await client.search(msisdn: sim.msisdn)
            if (200..<300).contains(result.statusCode),
               let parsed = NMPRSearchResult.parse(body: result.body) {
                phase = .summary(sim, parsed, raw: result.body, exchange: result.exchange)
            } else {
                // Non-2xx or no summary block: show the raw reply so nothing is hidden.
                phase = .failure(sim, "HTTP \(result.statusCode)\n\n\(result.body)", exchange: result.exchange)
            }
        } catch {
            phase = .failure(sim, error.localizedDescription, exchange: error.localizedDescription)
        }
    }

    /// Return to the SIM chooser to identify another phone.
    func reset() {
        phase = .selecting
    }
}
