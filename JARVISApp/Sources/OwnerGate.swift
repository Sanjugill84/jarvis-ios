import SwiftUI
import LocalAuthentication

@MainActor
final class OwnerGate: ObservableObject {
    @Published var open = false
    @Published var busy = false
    @Published var notice = ""
    private var request: LAContext?

    func relock() {
        open = false
        request?.invalidate()
        request = nil
        busy = false
        notice = ""
    }

    func authorize(_ reason: String, success: @escaping @MainActor () -> Void) {
        guard !busy else { return }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            notice = "Set up a device passcode in iPhone Settings first."
            return
        }
        busy = true
        notice = ""
        request = context
        Task { @MainActor in
            let ok = (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
            guard self.request === context else { return }
            self.request = nil
            self.busy = false
            if ok { success() } else { self.notice = "Verification cancelled or failed. Try again." }
        }
    }
}

struct OwnerScreen<Content: View>: View {
    @AppStorage("jarvis.uiLock.v1") private var enabled = false
    @Environment(\.scenePhase) private var phase
    @StateObject private var gate = OwnerGate()
    @ViewBuilder let content: () -> Content

    var body: some View {
        Group {
            if enabled && !gate.open {
                VStack(spacing: 16) {
                    Image(systemName: "lock.fill").font(.largeTitle)
                    Text("JARVIS locked").font(.title2.bold())
                    Button("Unlock") {
                        gate.authorize("Unlock JARVIS") { gate.open = true }
                    }.buttonStyle(.borderedProminent).disabled(gate.busy)
                    Text(gate.notice).font(.footnote)
                }.padding()
            } else {
                content().environmentObject(gate)
            }
        }
        .overlay {
            if enabled && phase != .active { Color.black.ignoresSafeArea() }
        }
        .onChange(of: phase) { _, next in
            if next == .background { gate.relock() }
        }
    }
}

struct OwnerLockControl: View {
    @EnvironmentObject var gate: OwnerGate
    @AppStorage("jarvis.uiLock.v1") private var enabled = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Lock JARVIS", isOn: Binding(get: { enabled }, set: { value in
                gate.authorize(value ? "Enable JARVIS lock" : "Disable JARVIS lock") {
                    gate.open = true
                    enabled = value
                }
            })).disabled(gate.busy)
            Text("Use Face ID or your device passcode after leaving the app. Protects the app screen only.").font(.footnote)
            if enabled { Button("Lock now") { gate.relock() } }
            if !gate.notice.isEmpty { Text(gate.notice).font(.footnote) }
        }.padding(.horizontal)
    }
}
