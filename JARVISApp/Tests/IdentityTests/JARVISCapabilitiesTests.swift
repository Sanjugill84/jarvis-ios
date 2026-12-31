import Foundation
import Testing

@testable import JARVISIdentity

@Suite("JARVISCapabilities Tests", .serialized)
struct JARVISCapabilitiesTests {

    // MARK: - Basic OptionSet Tests

    @Test("Individual capabilities have correct bit positions")
    func testCapabilityBitPositions() {
        #expect(JARVISCapabilities.toolCalling.rawValue == 1 << 0)
        #expect(JARVISCapabilities.reasoning.rawValue == 1 << 1)
        #expect(JARVISCapabilities.vision.rawValue == 1 << 2)
        #expect(JARVISCapabilities.voiceSTT.rawValue == 1 << 3)
        #expect(JARVISCapabilities.voiceTTS.rawValue == 1 << 4)
        #expect(JARVISCapabilities.multimodal.rawValue == 1 << 5)
        #expect(JARVISCapabilities.speculativeDecoding.rawValue == 1 << 6)
        #expect(JARVISCapabilities.flashAttention.rawValue == 1 << 7)
        #expect(JARVISCapabilities.kvCacheQuant.rawValue == 1 << 8)
        #expect(JARVISCapabilities.appleIntelligence.rawValue == 1 << 9)
        #expect(JARVISCapabilities.widgetKit.rawValue == 1 << 10)
        #expect(JARVISCapabilities.liveActivities.rawValue == 1 << 11)
        #expect(JARVISCapabilities.appIntents.rawValue == 1 << 12)
        #expect(JARVISCapabilities.controlCenter.rawValue == 1 << 13)
        #expect(JARVISCapabilities.shortcuts.rawValue == 1 << 14)
        #expect(JARVISCapabilities.secureSync.rawValue == 1 << 15)
        #expect(JARVISCapabilities.benchmarking.rawValue == 1 << 16)
        #expect(JARVISCapabilities.hfIntegration.rawValue == 1 << 17)
    }

    @Test("OptionSet union and intersection work correctly")
    func testOptionSetOperations() {
        let caps1: JARVISCapabilities = [.toolCalling, .reasoning, .vision]
        let caps2: JARVISCapabilities = [.vision, .voiceSTT, .voiceTTS]

        // Union
        let union = caps1.union(caps2)
        #expect(union.contains(.toolCalling))
        #expect(union.contains(.reasoning))
        #expect(union.contains(.vision))
        #expect(union.contains(.voiceSTT))
        #expect(union.contains(.voiceTTS))
        #expect(!union.contains(.flashAttention))

        // Intersection
        let intersection = caps1.intersection(caps2)
        #expect(intersection.contains(.vision))
        #expect(!intersection.contains(.toolCalling))
        #expect(!intersection.contains(.voiceSTT))

        // Subtraction
        let subtraction = caps1.subtracting(caps2)
        #expect(subtraction.contains(.toolCalling))
        #expect(subtraction.contains(.reasoning))
        #expect(!subtraction.contains(.vision))
    }

    @Test("Composite capability groups are correct")
    func testCompositeGroups() {
        // Voice group
        #expect(JARVISCapabilities.voice == [.voiceSTT, .voiceTTS])

        // Advanced inference group
        #expect(JARVISCapabilities.advancedInference == [.speculativeDecoding, .flashAttention, .kvCacheQuant])

        // Apple platform group
        #expect(JARVISCapabilities.applePlatform == [
            .appleIntelligence, .widgetKit, .liveActivities,
            .appIntents, .controlCenter, .shortcuts
        ])

        // Core AI group
        #expect(JARVISCapabilities.coreAI == [
            .toolCalling, .reasoning, .vision, .voiceSTT, .voiceTTS, .multimodal
        ])

        // Minimum viable
        #expect(JARVISCapabilities.minimumViable == [.toolCalling, .reasoning])
    }

    @Test("Convenience methods work correctly")
    func testConvenienceMethods() {
        let caps: JARVISCapabilities = [.toolCalling, .reasoning, .vision, .voiceSTT]

        // containsAll
        #expect(caps.containsAll([.toolCalling, .reasoning]))
        #expect(!caps.containsAll([.toolCalling, .flashAttention]))

        // containsAny
        #expect(caps.containsAny([.vision, .flashAttention]))
        #expect(!caps.containsAny([.flashAttention, .kvCacheQuant]))

        // missing
        let required: JARVISCapabilities = [.toolCalling, .reasoning, .vision, .flashAttention]
        let missing = caps.missing(required)
        #expect(missing == [.flashAttention])
        #expect(missing.contains(.flashAttention))
        #expect(!missing.contains(.toolCalling))
    }

    @Test("Capability names are human-readable")
    func testCapabilityNames() {
        let caps: JARVISCapabilities = [.toolCalling, .reasoning, .vision]
        let names = caps.capabilityNames

        #expect(names.contains("Tool Calling"))
        #expect(names.contains("Reasoning"))
        #expect(names.contains("Vision"))
        #expect(names.count == 3)
    }

    @Test("Debug description is informative")
    func testDebugDescription() {
        let empty = JARVISCapabilities()
        #expect(empty.debugDescription == "JARVISCapabilities: none")

        let caps: JARVISCapabilities = [.toolCalling, .reasoning]
        #expect(caps.debugDescription == "JARVISCapabilities: Tool Calling, Reasoning")
    }

    @Test("Empty capability set works correctly")
    func testEmptyCapabilities() {
        let empty = JARVISCapabilities()
        #expect(empty.isEmpty)
        #expect(empty.rawValue == 0)
        #expect(!empty.contains(.toolCalling))
        #expect(empty.capabilityNames.isEmpty)
    }

    // MARK: - Codable Tests

    @Test("Capabilities encode/decode correctly")
    func testCodable() throws {
        let original: JARVISCapabilities = [.toolCalling, .reasoning, .vision, .voiceSTT, .flashAttention]

        let encoder = JSONEncoder()
        let data = try encoder.encode(original)

        let decoder = JSONDecoder()
        let decoded = try decoder.decode(JARVISCapabilities.self, from: data)

        #expect(decoded == original)
        #expect(decoded.contains(.toolCalling))
        #expect(decoded.contains(.reasoning))
        #expect(decoded.contains(.vision))
        #expect(decoded.contains(.voiceSTT))
        #expect(decoded.contains(.flashAttention))
    }

    @Test("Empty capabilities encode/decode correctly")
    func testEmptyCodable() throws {
        let original = JARVISCapabilities()
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(JARVISCapabilities.self, from: data)
        #expect(decoded == original)
        #expect(decoded.isEmpty)
    }

    // MARK: - Hashable Tests

    @Test("Capabilities are hashable and can be used in sets")
    func testHashable() {
        let caps1: JARVISCapabilities = [.toolCalling, .reasoning]
        let caps2: JARVISCapabilities = [.vision, .voiceSTT]
        let caps3: JARVISCapabilities = [.toolCalling, .reasoning]

        var set = Set<JARVISCapabilities>()
        set.insert(caps1)
        set.insert(caps2)
        set.insert(caps3) // Duplicate of caps1

        #expect(set.count == 2)
        #expect(set.contains(caps1))
        #expect(set.contains(caps2))
    }

    // MARK: - DeviceCapabilities Tests

    @Test("DeviceCapabilities initializes without crashing")
    func testDeviceCapabilitiesInitialization() {
        let caps = DeviceCapabilities()

        #expect(caps.totalRAMBytes > 0)
        #expect(caps.totalRAMGB > 0)
        #expect(!caps.deviceModel.isEmpty)
        #expect(!caps.deviceName.isEmpty)
        #expect(!caps.iosVersion.isEmpty)
        #expect(caps.cpuCoreCount > 0)
    }

    @Test("Derived capabilities are reasonable")
    func testDerivedCapabilities() {
        let caps = DeviceCapabilities()

        // Max model size should be reasonable for device RAM
        #expect(caps.maxModelSizeBillions > 0)
        #expect(caps.maxModelSizeBillions <= 12)

        // Recommended quantization should be a known value
        let knownQuants = ["Q2_K", "Q4_K_M", "Q5_K_M", "Q8_0", "F16"]
        #expect(knownQuants.contains(caps.recommendedQuantization))

        // Boolean capabilities should not crash
        _ = caps.supportsFlashAttention
        _ = caps.supportsSpeculativeDecoding
        _ = caps.supportsVisionModels
        _ = caps.supportsVoiceSTT
        _ = caps.supportsVoiceTTS
        _ = caps.supportsAppleIntelligence
        _ = caps.supportsWidgetKit
        _ = caps.supportsLiveActivities
        _ = caps.supportsAppIntents
        _ = caps.supportsControlCenter
    }

    @Test("toJARVISCapabilities returns valid capabilities")
    func testToJARVISCapabilities() {
        let deviceCaps = DeviceCapabilities()
        let jarvisCaps = deviceCaps.toJARVISCapabilities()

        // Should always have minimum viable
        #expect(jarvisCaps.contains(.toolCalling))
        #expect(jarvisCaps.contains(.reasoning))

        // Should have software features
        #expect(jarvisCaps.contains(.secureSync))
        #expect(jarvisCaps.contains(.benchmarking))
        #expect(jarvisCaps.contains(.hfIntegration))
    }

    @Test("DeviceCapabilities summary is informative")
    func testDeviceCapabilitiesSummary() {
        let caps = DeviceCapabilities()
        let summary = caps.summary

        #expect(summary.contains("Device:"))
        #expect(summary.contains("iOS:"))
        #expect(summary.contains("RAM:"))
        #expect(summary.contains("CPU:"))
        #expect(summary.contains("GPU:"))
        #expect(summary.contains("Metal 3:"))
        #expect(summary.contains("Neural Engine:"))
        #expect(summary.contains("Max Model:"))
        #expect(summary.contains("Rec. Quant:"))
        #expect(summary.contains("Simulator:"))
    }

    @Test("Custom DeviceCapabilities initializer works")
    func testCustomInitializer() {
        let custom = DeviceCapabilities(
            totalRAMBytes: 8 * 1024 * 1024 * 1024, // 8GB
            hasMetal3: true,
            hasMPS: true,
            hasNeuralEngine: true,
            neuralEngineTOPS: 35.0,
            cpuCoreCount: 6,
            performanceCoreCount: 2,
            gpuCoreCount: 5,
            deviceModel: "iPhone17,2",
            deviceName: "iPhone 17 Pro",
            iosVersion: "26.6",
            isSimulator: false
        )

        #expect(custom.totalRAMGB == 8.0)
        #expect(custom.maxModelSizeBillions == 8)
        #expect(custom.recommendedQuantization == "Q8_0")
        #expect(custom.supportsFlashAttention == true)
        #expect(custom.supportsSpeculativeDecoding == true)
        #expect(custom.supportsVisionModels == true)
        #expect(custom.supportsVoiceSTT == true)
        #expect(custom.supportsVoiceTTS == true)
        #expect(custom.neuralEngineTOPS == 35.0)
    }

    @Test("Low RAM device gets appropriate limits")
    func testLowRAMDevice() {
        let lowRAM = DeviceCapabilities(
            totalRAMBytes: 2 * 1024 * 1024 * 1024, // 2GB
            hasMetal3: true,
            hasMPS: true,
            hasNeuralEngine: false,
            neuralEngineTOPS: nil,
            cpuCoreCount: 4,
            performanceCoreCount: 2,
            gpuCoreCount: 3,
            deviceModel: "iPhone13,1",
            deviceName: "iPhone 12",
            iosVersion: "17.0",
            isSimulator: false
        )

        #expect(lowRAM.totalRAMGB == 2.0)
        #expect(lowRAM.maxModelSizeBillions == 1)
        #expect(lowRAM.recommendedQuantization == "Q2_K")
        #expect(lowRAM.supportsFlashAttention == false) // Not enough RAM
        #expect(lowRAM.supportsSpeculativeDecoding == false) // Not enough RAM
        #expect(lowRAM.supportsVisionModels == false) // Not enough RAM
    }

    // MARK: - Sendable Tests

    @Test("JARVISCapabilities is Sendable")
    func testCapabilitiesSendable() {
        let _: any Sendable = JARVISCapabilities.toolCalling
        let _: any Sendable = JARVISCapabilities([.toolCalling, .reasoning])
    }

    @Test("DeviceCapabilities is Sendable")
    func testDeviceCapabilitiesSendable() {
        let _: any Sendable = DeviceCapabilities()
    }
}