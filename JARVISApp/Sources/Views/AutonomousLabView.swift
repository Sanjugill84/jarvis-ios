import SwiftUI

/// Autonomous Lab View - Automated research and experimentation
struct AutonomousLabView: View {
    @EnvironmentObject var appState: AppState
    @State private var researchTopic = ""
    @State private var isRunning = false
    @State private var progress: Double = 0
    @State private var currentStep = ""
    @State private var results: [ResearchResult] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Autonomous Lab")
                            .font(JARVISFont.display)
                            .foregroundColor(Color.jarvisTextPrimary)
                        Text("Automated research, experimentation, and analysis")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)

                    // Research Input
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Research Topic")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextPrimary)

                        TextField("Enter research topic...", text: $researchTopic, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(3...6)

                        Button(action: startResearch) {
                            HStack {
                                if isRunning {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                }
                                Text(isRunning ? "Researching..." : "Start Research")
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.jarvisCyan)
                        .disabled(researchTopic.isEmpty || isRunning)
                    }
                    .padding(20)
                    .glassPanel(cornerRadius: 16)
                    .padding(.horizontal, 24)

                    // Progress
                    if isRunning || progress > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Progress")
                                    .font(JARVISFont.headline)
                                Spacer()
                                Text("\(Int(progress * 100))%")
                                    .font(JARVISFont.caption)
                            }
                            ProgressView(value: progress)
                                .tint(Color.jarvisCyan)
                            Text(currentStep)
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        .padding(20)
                        .glassPanel(cornerRadius: 16)
                        .padding(.horizontal, 24)
                    }

                    // Results
                    if !results.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Results")
                                .font(JARVISFont.headline)
                                .foregroundColor(Color.jarvisTextPrimary)

                            ForEach(results) { result in
                                ResearchResultCard(result: result)
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                }
            }
            .background(Color.jarvisBackground.ignoresSafeArea())
            .navigationTitle("Autonomous Lab")
        }
    }

    private func startResearch() {
        isRunning = true
        progress = 0
        currentStep = "Initializing..."
        results.removeAll()

        Task {
            let steps = [
                "Planning research approach",
                "Gathering sources",
                "Analyzing content",
                "Synthesizing findings",
                "Generating report"
            ]

            for (index, step) in steps.enumerated() {
                await MainActor.run {
                    currentStep = step
                    progress = Double(index) / Double(steps.count)
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }

            // Simulate results
            await MainActor.run {
                results = [
                    ResearchResult(
                        title: "Key Finding 1",
                        summary: "Research indicates significant correlation...",
                        sources: ["source1.com", "source2.com"],
                        confidence: 0.85
                    ),
                    ResearchResult(
                        title: "Key Finding 2",
                        summary: "Alternative approach shows promise...",
                        sources: ["source3.com"],
                        confidence: 0.72
                    )
                ]
                progress = 1.0
                currentStep = "Complete"
                isRunning = false
            }
        }
    }
}

struct ResearchResult: Identifiable {
    let id = UUID()
    let title: String
    let summary: String
    let sources: [String]
    let confidence: Double
}

struct ResearchResultCard: View {
    let result: ResearchResult

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(result.title)
                    .font(JARVISFont.headline)
                Spacer()
                ConfidenceBadge(confidence: result.confidence)
            }
            Text(result.summary)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(result.sources, id: \.self) { source in
                        Text(source)
                            .font(.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.jarvisSurfaceElevated)
                            .cornerRadius(8)
                    }
                }
            }
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
    }
}

struct ConfidenceBadge: View {
    let confidence: Double

    var body: some View {
        Text("\(Int(confidence * 100))%")
            .font(.caption.weight(.bold))
            .foregroundColor(Color.jarvisBackground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(confidenceColor)
            .cornerRadius(8)
    }

    private var confidenceColor: Color {
        if confidence >= 0.8 { return Color.jarvisOnline }
        else if confidence >= 0.6 { return Color.jarvisAmber }
        else { return Color.jarvisOffline }
    }
}