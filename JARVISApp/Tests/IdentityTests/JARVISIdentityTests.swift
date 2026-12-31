import Foundation
import Testing

@testable import JARVISIdentity

@Suite("JARVISIdentity Tests", .serialized)
struct JARVISIdentityTests {

    // MARK: - Static Constants Tests

    @Test("Static identity constants are correctly defined")
    func testStaticConstants() {
        #expect(JARVISIdentity.name == "JARVIS")
        #expect(JARVISIdentity.version == "2.0.0")
        #expect(JARVISIdentity.creator == "Sanjugill84")
        #expect(JARVISIdentity.buildDate == "2026-12-31")
    }

    @Test("Full version string includes all components")
    func testFullVersionString() {
        let fullVersion = JARVISIdentity.fullVersionString
        #expect(fullVersion.contains("JARVIS"))
        #expect(fullVersion.contains("2.0.0"))
        #expect(fullVersion.contains("2026-12-31"))
    }

    @Test("User agent contains platform info")
    func testUserAgent() {
        let userAgent = JARVISIdentity.userAgent
        #expect(userAgent.contains("JARVIS/2.0.0"))
        #expect(userAgent.contains("iOS"))
    }

    // MARK: - System Prompt Tests

    @Test("Default system prompt contains required elements")
    func testDefaultSystemPrompt() {
        let prompt = JARVISIdentity.systemPrompt
        #expect(prompt.contains("JARVIS"))
        #expect(prompt.contains("Sanjugill84"))
        #expect(prompt.contains("llama.cpp"))
        #expect(prompt.contains("Metal"))
        #expect(prompt.contains("iOS"))
        #expect(prompt.contains("tool"))
        #expect(prompt.contains("reasoning"))
        #expect(prompt.contains("vision"))
        #expect(prompt.contains("voice"))
        #expect(prompt.contains("privacy"))
        #expect(prompt.contains("on-device"))
    }

    @Test("Short system prompt is concise but complete")
    func testShortSystemPrompt() {
        let prompt = JARVISIdentity.systemPromptShort
        #expect(prompt.count < JARVISIdentity.systemPrompt.count)
        #expect(prompt.contains("JARVIS"))
        #expect(prompt.contains("Sanjugill84"))
        #expect(prompt.contains("llama.cpp"))
        #expect(prompt.contains("private"))
    }

    @Test("Coding system prompt emphasizes code quality")
    func testCodingSystemPrompt() {
        let prompt = JARVISIdentity.systemPromptCoding
        #expect(prompt.contains("coding"))
        #expect(prompt.contains("Swift"))
        #expect(prompt.contains("idiomatic"))
        #expect(prompt.contains("test"))
    }

    @Test("Creative system prompt encourages imagination")
    func testCreativeSystemPrompt() {
        let prompt = JARVISIdentity.systemPromptCreative
        #expect(prompt.contains("creative"))
        #expect(prompt.contains("imaginative"))
        #expect(prompt.contains("collaborate"))
    }

    @Test("Analysis system prompt emphasizes reasoning")
    func testAnalysisSystemPrompt() {
        let prompt = JARVISIdentity.systemPromptAnalysis
        #expect(prompt.contains("analytical"))
        #expect(prompt.contains("reasoning"))
        #expect(prompt.contains("Think deeply"))
        #expect(prompt.contains("Cite sources"))
    }

    // MARK: - Preset Tests

    @Test("All presets have valid prompts and descriptions")
    func testAllPresets() {
        for preset in JARVISIdentity.SystemPromptPreset.allCases {
            #expect(!preset.prompt.isEmpty)
            #expect(!preset.description.isEmpty)
            #expect(preset.prompt.count > 50) // Substantial prompt
        }
    }

    @Test("Preset raw values match display names")
    func testPresetRawValues() {
        #expect(JARVISIdentity.SystemPromptPreset.default.rawValue == "Default")
        #expect(JARVISIdentity.SystemPromptPreset.coding.rawValue == "Coding")
        #expect(JARVISIdentity.SystemPromptPreset.creative.rawValue == "Creative")
        #expect(JARVISIdentity.SystemPromptPreset.analysis.rawValue == "Analysis")
        #expect(JARVISIdentity.SystemPromptPreset.concise.rawValue == "Concise")
    }

    // MARK: - Identity Injection Tests

    @Test("Inject identity into message array")
    func testInjectIdentityIntoMessages() {
        let userMessage = JARVISIdentity.Message(
            text: "Hello",
            isUser: true,
            role: .user
        )
        let messages = [userMessage]
        let withIdentity = JARVISIdentity.injectIdentity(into: messages)

        #expect(withIdentity.count == 2)
        #expect(withIdentity[0].role == .system)
        #expect(withIdentity[0].text == JARVISIdentity.systemPrompt)
        #expect(withIdentity[1].text == "Hello")
        #expect(withIdentity[1].role == .user)
    }

    @Test("Inject identity with custom preset")
    func testInjectIdentityWithPreset() {
        let userMessage = JARVISIdentity.Message(
            text: "Write code",
            isUser: true,
            role: .user
        )
        let withIdentity = JARVISIdentity.injectIdentity(into: [userMessage], preset: .coding)

        #expect(withIdentity[0].text == JARVISIdentity.systemPromptCoding)
        #expect(withIdentity[0].role == .system)
    }

    @Test("Inject identity into raw string prompt")
    func testInjectIdentityIntoString() {
        let userPrompt = "What is 2+2?"
        let combined = JARVISIdentity.injectIdentity(into: userPrompt)

        #expect(combined.hasPrefix(JARVISIdentity.systemPrompt))
        #expect(combined.contains("User: What is 2+2?"))
        #expect(combined.hasSuffix("Assistant:"))
    }

    @Test("Inject identity into string with custom preset")
    func testInjectIdentityIntoStringWithPreset() {
        let userPrompt = "Help me debug"
        let combined = JARVISIdentity.injectIdentity(into: userPrompt, preset: .coding)

        #expect(combined.hasPrefix(JARVISIdentity.systemPromptCoding))
        #expect(combined.contains("User: Help me debug"))
    }

    // MARK: - Attribution Tests

    @Test("Attribution string contains all identity info")
    func testAttributionString() {
        let attribution = JARVISIdentity.attributionString
        #expect(attribution.contains("JARVIS v2.0.0"))
        #expect(attribution.contains("Sanjugill84"))
        #expect(attribution.contains("2026-12-31"))
        #expect(attribution.contains(UIDevice.current.name))
        #expect(attribution.contains(UIDevice.current.systemName))
        #expect(attribution.contains(UIDevice.current.systemVersion))
    }

    @Test("Identity dictionary has all required keys")
    func testIdentityDictionary() {
        let dict = JARVISIdentity.identityDictionary
        let requiredKeys = ["name", "version", "creator", "buildDate", "deviceName", "systemName", "systemVersion", "model", "userAgent"]

        for key in requiredKeys {
            #expect(dict[key] != nil, "Missing key: \(key)")
            #expect(!dict[key]!.isEmpty, "Empty value for key: \(key)")
        }

        #expect(dict["name"] == "JARVIS")
        #expect(dict["version"] == "2.0.0")
        #expect(dict["creator"] == "Sanjugill84")
    }

    // MARK: - Message Tests

    @Test("Message initialization with all fields")
    func testMessageInitialization() {
        let message = JARVISIdentity.Message(
            text: "Test message",
            isUser: true,
            modelUsed: "Qwen 2B",
            tokensIn: 10,
            tokensOut: 20,
            latencyMs: 150.5,
            role: .user
        )

        #expect(message.text == "Test message")
        #expect(message.isUser == true)
        #expect(message.modelUsed == "Qwen 2B")
        #expect(message.tokensIn == 10)
        #expect(message.tokensOut == 20)
        #expect(message.latencyMs == 150.5)
        #expect(message.role == .user)
        #expect(message.id != UUID()) // Should generate unique ID
    }

    @Test("System message factory creates correct message")
    func testSystemMessageFactory() {
        let systemMsg = JARVISIdentity.Message.system(.coding)

        #expect(systemMsg.text == JARVISIdentity.systemPromptCoding)
        #expect(systemMsg.isUser == false)
        #expect(systemMsg.role == .system)
    }

    @Test("Message role enum has all cases")
    func testMessageRoleCases() {
        let allRoles: [JARVISIdentity.MessageRole] = [.system, .user, .assistant, .tool]
        #expect(allRoles.count == 4)
        #expect(allRoles.map(\.rawValue) == ["system", "user", "assistant", "tool"])
    }

    // MARK: - Sendable Conformance Tests

    @Test("JARVISIdentity is Sendable")
    func testSendableConformance() {
        // This compiles if Sendable is correctly implemented
        let _: any Sendable = JARVISIdentity.self
    }

    @Test("Message is Sendable")
    func testMessageSendable() {
        let _: any Sendable = JARVISIdentity.Message(
            text: "test",
            isUser: true,
            role: .user
        )
    }

    @Test("SystemPromptPreset is Sendable")
    func testPresetSendable() {
        let _: any Sendable = JARVISIdentity.SystemPromptPreset.default
    }

    @Test("MessageRole is Sendable")
    func testRoleSendable() {
        let _: any Sendable = JARVISIdentity.MessageRole.user
    }
}