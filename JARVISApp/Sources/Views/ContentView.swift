import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedTab: Tab = .chat

    enum Tab: String, CaseIterable {
        case chat = "Chat"
        case models = "Models"
        case mcp = "MCP"
        case diagnostics = "Diagnostics"
        case settings = "Settings"

        var icon: String {
            switch self {
            case .chat: return "bubble.fill"
            case .models: return "cpu"
            case .mcp: return "network"
            case .diagnostics: return "gear"
            case .settings: return "slider.horizontal.3"
            }
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                ChatView()
            }
            .tabItem { Label(Tab.chat.rawValue, systemImage: Tab.chat.icon) }
            .tag(Tab.chat)

            NavigationStack {
                ModelLoaderView()
            }
            .tabItem { Label(Tab.models.rawValue, systemImage: Tab.models.icon) }
            .tag(Tab.models)

            NavigationStack {
                MCPView()
            }
            .tabItem { Label(Tab.mcp.rawValue, systemImage: Tab.mcp.icon) }
            .tag(Tab.mcp)

            NavigationStack {
                DiagnosticsView()
            }
            .tabItem { Label(Tab.diagnostics.rawValue, systemImage: Tab.diagnostics.icon) }
            .tag(Tab.diagnostics)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label(Tab.settings.rawValue, systemImage: Tab.settings.icon) }
            .tag(Tab.settings)
        }
        .tint(.blue)
        .overlay(alignment: .topTrailing) {
            VStack {
                HStack {
                    Circle()
                        .fill(appState.isOnline ? Color.green : Color.red)
                        .frame(width: 8, height: 8)
                    Text(appState.connectionModeLabel)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(6)
                .background(.thinMaterial)
                .cornerRadius(6)
                if let error = appState.mcpError, !error.isEmpty {
                    Text("MCP: \(error)")
                        .font(.caption2)
                        .foregroundColor(.orange)
                        .padding(.top, 2)
                }
            }
            .padding()
        }
    }
}
