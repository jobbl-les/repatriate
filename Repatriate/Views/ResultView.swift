import SwiftUI

/// What the result screen should show.
enum ResultContent {
    /// A parsed search summary.
    case summary(NMPRSearchResult)
    /// Error or unreadable reply, shown as plain text.
    case failure(String)
}

/// One yes/no flag row in the summary list.
private struct FlagRow: Identifiable {
    /// Row label.
    let label: String
    /// SF Symbol shown beside the label.
    let icon: String
    /// Value from the API (`nil` means not reported, treated as "No").
    let value: Bool?
    /// Whether a "Yes" is an alert (red) or merely informative (grey/amber).
    let alert: Bool
    /// Identity for ForEach.
    var id: String { label }
}

/// Displays the outcome of a lookup: an at-a-glance banner plus labelled flags.
struct ResultView: View {
    /// The SIM that was looked up (only its number is shown, never the MSISDN).
    let sim: SpecialSIM
    /// Summary or error to display.
    let content: ResultContent
    /// Unprocessed API reply (or error text), offered for copying while debugging.
    let rawText: String
    /// Full request and response text for the "See raw" sheet.
    let exchange: String
    /// Return to the SIM chooser.
    let onDone: () -> Void
    /// Whether the "See raw" sheet is showing.
    @State private var showRaw = false
    /// Whether the raw text was just copied (drives the button label).
    @State private var copied = false

    /// Header, scrolling content and a Done button.
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(sim.title).font(.headline)
            ScrollView {
                switch content {
                case .summary(let result): summaryBody(result)
                case .failure(let text):
                    Text(text)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            // Debug aid: copy the raw API response to the clipboard.
            Button {
                UIPasteboard.general.string = rawText
                copied = true
            } label: {
                Label(copied ? "Copied" : "Copy raw response",
                      systemImage: copied ? "checkmark" : "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button { showRaw = true } label: {
                Label("See raw", systemImage: "chevron.left.forwardslash.chevron.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
        }
        .padding()
        .sheet(isPresented: $showRaw) { RawExchangeView(text: exchange) }
    }

    /// The flag rows, ordered most serious first.
    private func rows(_ s: NMPRSearchSummary) -> [FlagRow] {
        [
            FlagRow(label: "Reported lost", icon: "questionmark.circle.fill", value: s.lost, alert: true),
            FlagRow(label: "Crime report (e.g. stolen)", icon: "exclamationmark.shield.fill", value: s.crime, alert: true),
            FlagRow(label: "Blocked on mobile network", icon: "nosign", value: s.blocked, alert: true),
            FlagRow(label: "Reported found", icon: "magnifyingglass.circle.fill", value: s.found, alert: false),
            FlagRow(label: "Insurance claim", icon: "doc.text.fill", value: s.insurance, alert: false),
            FlagRow(label: "Information report", icon: "info.circle.fill", value: s.information, alert: false),
            FlagRow(label: "Registered to an owner", icon: "person.crop.circle.fill", value: s.registered, alert: false),
            FlagRow(label: "Protected by AssetWatch", icon: "lock.shield.fill", value: s.asset, alert: false)
        ]
    }

    /// Banner colour, headline and subtitle derived from the flags.
    private func banner(_ s: NMPRSearchSummary) -> (Color, String, String) {
        let alerts = rows(s).filter { $0.alert && $0.value == true }.map(\.label)
        if !alerts.isEmpty {
            return (Theme.red, "ALERT", alerts.joined(separator: " • "))
        }
        if rows(s).contains(where: { $0.value == true }) {
            return (.orange, "RECORDS FOUND", "No loss, crime or block reported")
        }
        return (.green, "CLEAR", "No lost, stolen or blocked reports")
    }

    /// Banner, only the flags that are set, then detail cards.
    @ViewBuilder
    private func summaryBody(_ result: NMPRSearchResult) -> some View {
        let s = result.summary ?? NMPRSearchSummary(
            asset: nil, blocked: nil, crime: nil, found: nil, information: nil,
            insurance: nil, lost: nil, registered: nil, makeModel: nil, searchHistory: nil)
        let (colour, title, subtitle) = banner(s)
        VStack(alignment: .leading, spacing: 16) {
            // At-a-glance status.
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.largeTitle.weight(.heavy))
                Text(subtitle).font(.subheadline)
            }
            .foregroundStyle(.white)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(colour, in: RoundedRectangle(cornerRadius: 14))

            // Only flags that are "Yes".
            VStack(spacing: 0) {
                ForEach(rows(s).filter { $0.value == true }) { row in
                    HStack {
                        Image(systemName: row.icon)
                            .foregroundStyle(row.alert ? Theme.red : .orange)
                            .frame(width: 28)
                        Text(row.label)
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    Divider()
                }
            }

            if let model = s.makeModel, !model.isEmpty {
                detail("Make / model", [model])
            }
            networkCard(result)
            if s.registered == true { ownerCard(result) }
            if s.blocked == true { blockCard(result) }
            if s.crime == true { crimeCard(result) }
            if s.asset == true { assetCard(result) }
        }
    }

    /// Registered owner's name, email and phone numbers from ownership events.
    @ViewBuilder
    private func ownerCard(_ result: NMPRSearchResult) -> some View {
        // The live API reports owners as "account" events (newest first); show the latest.
        let accounts = (result.events(ofType: "account") + result.events(ofType: "ownership"))
            .sorted { ($0.parsedDate ?? .distantPast) > ($1.parsedDate ?? .distantPast) }
            .compactMap(\.account)
        if let latest = accounts.first {
            let name = latest.name?.trimmingCharacters(in: .whitespaces) ?? ""
            let lines = unique([name, latest.email ?? ""]
                               + (latest.phone ?? []).compactMap(\.number))
            if !lines.isEmpty {
                detail(accounts.count > 1 ? "Registered owner (latest of \(accounts.count) records)"
                                          : "Registered owner", lines)
            }
        }
    }

    /// The most recent network block: network name and date.
    @ViewBuilder
    private func blockCard(_ result: NMPRSearchResult) -> some View {
        if let block = result.events(ofType: "block").first {
            let dateLine = block.parsedDate.map { $0.formatted(date: .long, time: .shortened) }
            detail("Last network block",
                   [block.organisation?.name ?? "Network not stated"] + [dateLine].compactMap { $0 })
        }
    }

    /// Crime report number and force from the latest crime event.
    @ViewBuilder
    private func crimeCard(_ result: NMPRSearchResult) -> some View {
        if let crime = result.events(ofType: "crime").first {
            detail("Crime report", [
                "Number: " + (crime.reference ?? "not provided"),
                "Force: " + (crime.organisation?.name ?? "not provided")
            ])
        }
    }

    /// AssetWatch organisation contact details.
    @ViewBuilder
    private func assetCard(_ result: NMPRSearchResult) -> some View {
        if let org = result.events(ofType: "asset").first?.organisation {
            let lines = [org.name, org.contactEmail, org.contactNumber]
                .compactMap { $0 }.filter { !$0.isEmpty }
            if !lines.isEmpty { detail("AssetWatch contact", lines) }
        }
    }

    /// Current network, IMEI etc. from Number Intel, when the API returns it.
    @ViewBuilder
    private func networkCard(_ result: NMPRSearchResult) -> some View {
        let infos = (result.results ?? result.events ?? []).compactMap(\.msisdnInfo)
        if let info = infos.first {
            let lines = [
                info.onNetwork.map { "Current network: \($0)" },
                info.originNetwork.map { "Original network: \($0)" },
                info.isPorted.map { "Ported: " + ($0 ? "Yes" : "No") },
                info.imei.map { "IMEI: \($0)" },
                info.lastSimChange.map { "Last SIM change: \($0)" },
                info.lastDeviceChange.map { "Last device change: \($0)" }
            ].compactMap { $0 }
            if !lines.isEmpty { detail("Network & device", lines) }
        }
    }

    /// De-duplicates while keeping order.
    private func unique(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// A titled card of text lines.
    private func detail(_ label: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            ForEach(lines, id: \.self) { Text($0).textSelection(.enabled) }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.grey05, in: RoundedRectangle(cornerRadius: 12))
    }
}

#Preview("Alert") {
    ResultView(sim: SpecialSIM(id: 100, msisdn: ""),
               content: .summary(NMPRSearchResult(
                   summary: NMPRSearchSummary(
                       asset: true, blocked: true, crime: true, found: false,
                       information: false, insurance: false, lost: true, registered: true,
                       makeModel: "Apple iPhone 15", searchHistory: nil),
                   results: nil, events: [
                       NMPREvent(msisdnInfo: nil, type: "block", date: "2024-03-02T10:00:00Z", reference: nil,
                                 organisation: NMPROrganisation(name: "EE", contactEmail: nil, contactNumber: nil), account: nil),
                       NMPREvent(msisdnInfo: nil, type: "crime", date: nil, reference: "CR/12345/24",
                                 organisation: NMPROrganisation(name: "Met Police", contactEmail: nil, contactNumber: nil), account: nil),
                       NMPREvent(msisdnInfo: nil, type: "asset", date: nil, reference: nil,
                                 organisation: NMPROrganisation(name: "Acme Ltd", contactEmail: "a@acme.com", contactNumber: "0123"), account: nil),
                       NMPREvent(msisdnInfo: nil, type: "ownership", date: nil, reference: nil, organisation: nil,
                                 account: NMPRAccount(name: "Jo Bloggs", email: "jo@x.com", phone: [NMPRPhone(number: "07700900000")]))
                   ])),
               rawText: "{}", exchange: "", onDone: {})
}

#Preview("Clear") {
    ResultView(sim: SpecialSIM(id: 101, msisdn: ""),
               content: .summary(NMPRSearchResult(
                   summary: NMPRSearchSummary(
                       asset: nil, blocked: nil, crime: nil, found: nil, information: nil,
                       insurance: nil, lost: nil, registered: nil, makeModel: nil, searchHistory: []),
                   results: nil, events: [])),
               rawText: "{}", exchange: "", onDone: {})
}

/// Debug sheet showing the raw HTTP request and response, with a copy button.
struct RawExchangeView: View {
    /// The combined request/response text.
    let text: String
    /// Dismisses the sheet.
    @Environment(\.dismiss) private var dismiss
    /// Whether the text was just copied.
    @State private var copied = false

    /// Scrolling monospaced text with Copy and Close buttons.
    var body: some View {
        VStack(spacing: 12) {
            ScrollView {
                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                UIPasteboard.general.string = text
                copied = true
            } label: {
                Label(copied ? "Copied" : "Copy request and response", systemImage: "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            Button("Close") { dismiss() }
        }
        .padding()
    }
}
