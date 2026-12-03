import SwiftUI

/// Root view: intro animation -> Face ID gate -> SIM lookup flow.
struct ContentView: View {
    /// Owns the flow state for the lifetime of the app.
    @StateObject private var model = LookupViewModel()
    /// Face ID gate; the lookup flow is hidden until it unlocks.
    @StateObject private var auth = AuthViewModel()
    /// Keychain-backed Personal Access Token store, edited in Settings.
    @StateObject private var pat = PATStore()
    /// Whether the Settings sheet is showing.
    @State private var showSettings = false
    /// Whether the opening animation has finished (plays once per launch).
    @State private var introFinished = false
    /// Used to re-lock the app when it goes to the background.
    @Environment(\.scenePhase) private var scenePhase

    /// Intro first, then the brand bar above either the lock screen or the lookup flow.
    var body: some View {
        Group {
            if !introFinished {
                IntroView {
                    introFinished = true
                    // Prompt for Face ID as soon as the intro ends.
                    Task { await auth.authenticate() }
                }
            } else {
                VStack(spacing: 0) {
                    // Brand bar with a Settings gear once signed in.
                    BrandBar()
                        .overlay(alignment: .trailing) {
                            if auth.state == .unlocked {
                                Button { showSettings = true } label: {
                                    Image(systemName: "gearshape")
                                        .font(.title3)
                                        .padding(.horizontal, 16)
                                        .frame(maxHeight: .infinity)
                                }
                                .accessibilityLabel("Settings")
                            }
                        }
                    if auth.state == .unlocked {
                        lookupFlow
                    } else {
                        LockView(state: auth.state) { Task { await auth.authenticate() } }
                    }
                }
                .background(Color.white)
                .tint(Theme.red)
                .sheet(isPresented: $showSettings) { SettingsView(store: pat) }
            }
        }
        // Re-lock on background; prompt again when returning to the app.
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: auth.lock()
            case .active where introFinished: Task { await auth.authenticate() }
            default: break
            }
        }
    }

    /// The SIM lookup flow, shown once authenticated.
    private var lookupFlow: some View {
        Group {
            switch model.phase {
            case .selecting:
                SIMPickerView(onSelect: model.select)
            case .waitingForNetwork(let sim):
                InstructionsView(sim: sim,
                                 onConfirm: { Task { await model.networkSymbolAppeared(for: sim) } },
                                 onCancel: model.reset)
            case .searching(let sim):
                ProgressView("Looking up \(sim.title)…")
            case .summary(let sim, let result, let raw, let exchange):
                ResultView(sim: sim, content: .summary(result), rawText: raw, exchange: exchange, onDone: model.reset)
            case .failure(let sim, let text, let exchange):
                ResultView(sim: sim, content: .failure(text), rawText: text, exchange: exchange, onDone: model.reset)
            }
        }
        // Fill the space under the brand bar so the bar stays pinned at the top
        // on screens that are not scrollable.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    ContentView()
}
