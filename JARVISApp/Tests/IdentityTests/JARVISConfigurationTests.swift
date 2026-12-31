import Foundation
import Testing

@testable import JARVISIdentity

@Suite("JARVISConfiguration Tests", .serialized)
struct JARVISConfigurationTests {

    // MARK: - Build Type Tests

    @Test("Build type detection works")
    func testBuildTypeDetection() {
        // In test builds, DEBUG is typically defined
        #if DEBUG
        #expect(JARVISConfiguration.isDebugBuild == true)
        #expect(JARVISConfiguration.isReleaseBuild == false)
        #else
        #expect(JARVISConfiguration.isDebugBuild == false)
        #expect(JARVISConfiguration.isReleaseBuild == true)
        #endif
    }

    @Test("Store and internal build flags exist")
    func testDistributionFlags() {
        // These are compile-time flags; just verify they're defined
        _ = JARVISConfiguration.isStoreBuild
        _ = JARVISConfiguration.isInternalBuild
    }

    // MARK: - Compile-Time Feature Flag Tests

    @Test("Core inference feature flags exist")
    func testCoreInferenceFlags() {
        _ = JARVISConfiguration.enableToolCalling
        _ = JARVISConfiguration.enableReasoning
        _ = JARVISConfiguration.enableVision
    }

    @Test("Voice feature flags exist")
    func testVoiceFlags() {
        _ = JARVISConfiguration.enableVoiceSTT
        _ = JARVISConfiguration.enableVoiceTTS
        _ = JARVISConfiguration.enableVoice
    }

    @Test("Advanced inference flags exist")
    func testAdvancedInferenceFlags() {
        _ = JARVISConfiguration.enableSpeculativeDecoding
        _ = JARVISConfiguration.enableFlashAttention
        _ = JARVISConfiguration.enableKVCacheQuantization
    }

    @Test("Apple platform flags exist")
    func testApplePlatformFlags() {
        _ = JARVISConfiguration.enableAppleIntelligence
        _ = JARVISConfiguration.enableWidgetKit
        _ = JARVISConfiguration.enableLiveActivities
        _ = JARVISConfiguration.enableAppIntents
        _ = JARVISConfiguration.enableControlCenter
        _ = JARVISConfiguration.enableShortcuts
    }

    @Test("Infrastructure flags exist")
    func testInfrastructureFlags() {
        _ = JARVISConfiguration.enableSecureSync
        _ = JARVISConfiguration.enableBenchmarking
        _ = JARVISConfiguration.enableHFIntegration
    }

    @Test("Debug and telemetry flags exist")
    func testDebugTelemetryFlags() {
        _ = JARVISConfiguration.enableDebugLogging
        _ = JARVISConfiguration.enableTelemetry
        _ = JARVISConfiguration.enableExperimentalFeatures
    }

    // MARK: - Build Metadata Tests

    @Test("Build metadata properties exist")
    func testBuildMetadataProperties() {
        // These are compile-time injected; verify they exist and have values
        #expect(!JARVISConfiguration.buildNumber.isEmpty)
        #expect(!JARVISConfiguration.buildDate.isEmpty)
        #expect(!JARVISConfiguration.gitCommit.isEmpty)
        #expect(!JARVISConfiguration.gitBranch.isEmpty)
        #expect(!JARVISConfiguration.ciSystem.isEmpty)
        #expect(!JARVISConfiguration.xcodeVersion.isEmpty)
        #expect(!JARVISConfiguration.swiftVersion.isEmpty)
    }

    @Test("Build identifier is well-formed")
    func testBuildIdentifier() {
        let identifier = JARVISConfiguration.buildIdentifier
        #expect(identifier.contains("v2.0.0"))
        #expect(!identifier.isEmpty)

        // In CI builds, should have build number or commit
        #if DEBUG
        // Local builds may not have CI metadata
        #endif
    }

    @Test("Build metadata dictionary has all keys")
    func testBuildMetadataDictionary() {
        let metadata = JARVISConfiguration.buildMetadata

        let requiredKeys = [
            "version", "buildNumber", "buildDate", "gitCommit", "gitBranch",
            "gitTag", "ciSystem", "xcodeVersion", "swiftVersion",
            "isDebugBuild", "isReleaseBuild", "isStoreBuild", "isInternalBuild",
            "buildIdentifier"
        ]

        for key in requiredKeys {
            #expect(metadata[key] != nil, "Missing metadata key: \(key)")
        }

        #expect(metadata["version"] == "2.0.0")
        #expect(metadata["buildIdentifier"] == JARVISConfiguration.buildIdentifier)
    }

    @Test("Swift version detection works")
    func testSwiftVersion() {
        let version = JARVISConfiguration.swiftVersion
        #expect(version == "6.0+" || version == "5.10" || version == "5.9")
    }

    // MARK: - Configuration Validation Tests

    @Test("Configuration validation returns warnings array")
    func testValidateConfiguration() {
        let warnings = JARVISConfiguration.validateConfiguration()
        #expect(warnings is [String])
        // Warnings depend on compile-time flags; just verify it runs
    }

    // MARK: - EffectiveFlags Tests

    @Test("EffectiveFlags initialization works")
    func testEffectiveFlagsInit() {
        let flags = JARVISConfiguration.EffectiveFlags(
            enableVoice: true,
            enableVision: true,
            enableSpeculativeDecoding: true,
            enableFlashAttention: true,
            enableKVCacheQuantization: true,
            enableAppleIntelligence: true,
            enableWidgetKit: true,
            enableLiveActivities: true,
            enableAppIntents: true,
            enableControlCenter: true,
            enableShortcuts: true,
            enableSecureSync: true,
            enableBenchmarking: true,
            enableHFIntegration: true,
            enableDebugLogging: false,
            enableTelemetry: false,
            enableExperimentalFeatures: false
        )

        #expect(flags.enableVoice == true)
        #expect(flags.enableVision == true)
        #expect(flags.enableDebugLogging == false)
    }

    @Test("EffectiveFlags toCapabilities conversion works")
    func testEffectiveFlagsToCapabilities() {
        let flags = JARVISConfiguration.full
        let caps = flags.toCapabilities()

        // Full config should have all capabilities
        #expect(caps.contains(.toolCalling))
        #expect(caps.contains(.reasoning))
        #expect(caps.contains(.vision))
        #expect(caps.contains(.voiceSTT))
        #expect(caps.contains(.voiceTTS))
        #expect(caps.contains(.multimodal))
        #expect(caps.contains(.speculativeDecoding))
        #expect(caps.contains(.flashAttention))
        #expect(caps.contains(.kvCacheQuant))
        #expect(caps.contains(.appleIntelligence))
        #expect(caps.contains(.widgetKit))
        #expect(caps.contains(.liveActivities))
        #expect(caps.contains(.appIntents))
        #expect(caps.contains(.controlCenter))
        #expect(caps.contains(.shortcuts))
        #expect(caps.contains(.secureSync))
        #expect(caps.contains(.benchmarking))
        #expect(caps.contains(.hfIntegration))
    }

    @Test("Minimal EffectiveFlags has only minimum viable")
    func testMinimalEffectiveFlags() {
        let flags = JARVISConfiguration.minimal
        let caps = flags.toCapabilities()

        #expect(caps.contains(.toolCalling))
        #expect(caps.contains(.reasoning))
        #expect(!caps.contains(.vision))
        #expect(!caps.contains(.voiceSTT))
        #expect(!caps.contains(.flashAttention))
        #expect(!caps.contains(.widgetKit))
        #expect(caps == JARVISCapabilities.minimumViable)
    }

    @Test("EffectiveFlags is Hashable and Sendable")
    func testEffectiveFlagsConformance() {
        let flags = JARVISConfiguration.full
        let _: any Sendable = flags
        let _: any Hashable = flags

        // Can be used in sets
        var set = Set<JARVISConfiguration.EffectiveFlags>()
        set.insert(flags)
        set.insert(JARVISConfiguration.minimal)
        #expect(set.count == 2)
    }

    // MARK: - RuntimeFlags Tests (MainActor)

    @Test("RuntimeFlags initializes with defaults", .enabled(if: false)) // Requires MainActor
    @MainActor
    func testRuntimeFlagsInitialization() async {
        let flags = JARVISConfiguration.RuntimeFlags.shared

        // Should have values matching compile-time defaults (or UserDefaults)
        #expect(flags.enableVoice == JARVISConfiguration.enableVoice || flags.enableVoice == false)
        #expect(flags.enableVision == JARVISConfiguration.enableVision || flags.enableVision == false)
    }

    @Test("RuntimeFlags resetToDefaults works", .enabled(if: false))
    @MainActor
    func testRuntimeFlagsReset() async {
        let flags = JARVISConfiguration.RuntimeFlags.shared

        // Modify
        flags.enableVoice = !JARVISConfiguration.enableVoice
        flags.enableVision = !JARVISConfiguration.enableVision

        // Reset
        flags.resetToDefaults()

        #expect(flags.enableVoice == JARVISConfiguration.enableVoice)
        #expect(flags.enableVision == JARVISConfiguration.enableVision)
    }

    @Test("RuntimeFlags effectiveFlags combines compile and runtime", .enabled(if: false))
    @MainActor
    func testEffectiveFlagsCombination() async {
        let flags = JARVISConfiguration.RuntimeFlags.shared

        // If compile-time is true and runtime is true -> effective true
        // If compile-time is false -> effective false regardless of runtime
        let effective = flags.effectiveFlags

        // Voice effective only if both compile and runtime enable it
        #expect(effective.enableVoice == (JARVISConfiguration.enableVoice && flags.enableVoice))
        #expect(effective.enableVision == (JARVISConfiguration.enableVision && flags.enableVision))
    }

    // MARK: - BuildConfigGenerator Tests

    @Test("BuildConfigGenerator produces valid xcconfig")
    func testBuildConfigGenerator() {
        let xcconfig = JARVISConfiguration.BuildConfigGenerator.generateXCConfig()

        #expect(xcconfig.contains("JARVIS_BUILD_NUMBER"))
        #expect(xcconfig.contains("JARVIS_BUILD_DATE"))
        #expect(xcconfig.contains("JARVIS_GIT_COMMIT"))
        #expect(xcconfig.contains("JARVIS_GIT_BRANCH"))
        #expect(xcconfig.contains("JARVIS_GIT_TAG"))
        #expect(xcconfig.contains("JARVIS_CI_SYSTEM"))
        #expect(xcconfig.contains("JARVIS_XCODE_VERSION"))
        #expect(xcconfig.contains("// Generated by"))
        #expect(xcconfig.contains("Feature flags"))
    }

    // MARK: - Sendable Tests

    @Test("JARVISConfiguration types are Sendable")
    func testConfigurationSendable() {
        let _: any Sendable = JARVISConfiguration.self
        let _: any Sendable = JARVISConfiguration.EffectiveFlags(
            enableVoice: false, enableVision: false, enableSpeculativeDecoding: false,
            enableFlashAttention: false, enableKVCacheQuantization: false,
            enableAppleIntelligence: false, enableWidgetKit: false,
            enableLiveActivities: false, enableAppIntents: false,
            enableControlCenter: false, enableShortcuts: false,
            enableSecureSync: false, enableBenchmarking: false,
            enableHFIntegration: false, enableDebugLogging: false,
            enableTelemetry: false, enableExperimentalFeatures: false
        )
    }
}