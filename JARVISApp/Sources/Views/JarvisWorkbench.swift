import SwiftUI
import SafariServices

private struct WorkPage: Identifiable {
    let id = UUID()
    let url: URL
}

private struct WorkBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

struct JarvisWorkbench: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var client = MCPClient.shared
    @State private var address = ""
    @State private var page: WorkPage?
    @State private var history: [String] = []
    @State private var busy = false
    @State private var input = ""
    @State private var problem = ""
    private let commands = ["vm_status", "system_uptime", "list_workspace", "llm_status", "kali_health"]

    var body: some View {
        NavigationStack {
            List {
                Section("Browser") {
                    HStack {
                        TextField("HTTPS address", text: $address)
                            .keyboardType(.URL).textInputAutocapitalization(.never)
                            .autocorrectionDisabled().onSubmit(openPage)
                        Button("Open", action: openPage).buttonStyle(.bordered)
                    }
                    if !problem.isEmpty { Text(problem).foregroundStyle(.orange) }
                }
                Section {
                    Label(client.isConnected ? "Connected" : "Offline", systemImage: client.isConnected ? "checkmark.circle" : "wifi.slash")
                    if !client.isConnected {
                        Button("Connect to MCP") {
                            Task { await client.connectToJarvisMCP(token: MCPKeychain.load()) }
                        }
                        if let message = client.lastError { Text(message).font(.caption) }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(commands, id: \.self) { name in
                                Button(name) { run(name) }
                                    .buttonStyle(.bordered)
                                    .disabled(busy || !available(name))
                            }
                        }
                    }
                    HStack {
                        TextField("Type help", text: $input)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .onSubmit { run(input) }
                        Button("Run") { run(input) }.buttonStyle(.borderedProminent).disabled(busy)
                    }
                    if busy { ProgressView("Waiting for MCP") }
                    if !history.isEmpty {
                        Text(history.joined(separator: "\n\n"))
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                        Button("Clear output") { history.removeAll() }
                    }
                } header: { Text("Terminal  /  Read-only MCP") }
                footer: { Text("Commands use connected tools. Shell scripts are not executed.") }
                Section("Tool catalog · \(client.availableTools.count)") {
                    ForEach(client.availableTools) { tool in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(tool.name).font(.headline)
                            Text(tool.description).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Workspace")
            .toolbar { Button("Done") { dismiss() } }
            .sheet(item: $page) { item in WorkBrowser(url: item.url).ignoresSafeArea() }
        }
    }

    private func available(_ name: String) -> Bool {
        client.isConnected && client.availableTools.contains { $0.name == name }
    }

    private func openPage() {
        let raw = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = raw.contains("://") ? raw : "https://" + raw
        guard let url = URL(string: target), url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else {
            problem = "Enter an HTTPS address without credentials."
            return
        }
        problem = ""
        page = WorkPage(url: url)
    }

    private func run(_ raw: String) {
        guard !busy else { return }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        input = ""
        history = Array(history.prefix(11))
        if name == "help" {
            history.insert(commands.joined(separator: "  "), at: 0)
            return
        }
        guard commands.contains(name), available(name) else {
            history.insert("Unavailable command. Type help or connect MCP.", at: 0)
            return
        }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            let result = await client.callTool(name, arguments: [:])
            let output = result.success ? (result.output ?? "No output") : (result.error ?? "Tool failed")
            history.insert("$ \(name)\n\(output.prefix(4096))", at: 0)
        }
    }
}
