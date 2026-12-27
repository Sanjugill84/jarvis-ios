import Foundation
import Network

/// Network connectivity monitoring (Tailscale, LAN, WiFi).
@MainActor
final class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()

    @Published var isConnected = false
    @Published var interfaceType: InterfaceType = .unknown

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.jarvis.network")

    enum InterfaceType: String {
        case wifi = "WiFi"
        case cellular = "Cellular"
        case wired = "Ethernet"
        case vpn = "VPN/Tailscale"
        case unknown = "Unknown"
    }

    private init() {}

    func startMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isConnected = path.status == .satisfied
                if path.usesInterfaceType(.wifi) {
                    self?.interfaceType = .wifi
                } else if path.usesInterfaceType(.cellular) {
                    self?.interfaceType = .cellular
                } else if path.usesInterfaceType(.wiredEthernet) {
                    self?.interfaceType = .wired
                } else if path.usesInterfaceType(.loopback) {
                    self?.interfaceType = .unknown
                } else {
                    self?.interfaceType = .vpn
                }
            }
        }
        monitor.start(queue: queue)
    }

    func stopMonitoring() {
        monitor.cancel()
    }
}
