import Foundation

/// Build-time feature flags and configuration for JARVIS.
///
/// This struct centralizes all compile-time and runtime feature toggles,
/// debug/release configurations, and CI/CD build metadata injection.
/// Feature flags use Swift compiler conditions for zero-cost abstraction in release builds.
///
/// ## Build Configuration
///
/// Configure via Xcode build settings or `xcodebuild`:
/// - `JARVIS_ENABLE_VOICE` - Enable voice STT/TTS (default: 1)
/// - `JARVIS_ENABLE_VISION` - Enable vision models (default: 1)
/// - `JARVIS_ENABLE_SPECULATIVE` - Enable speculative decoding (default: 1)
/// - `JARVIS_ENABLE_FLASH_ATTENTION` - Enable Flash Attention (default: 1)
/// - `JARVIS_ENABLE_KV_QUANT` - Enable KV cache quantization (default: 1)
/// - `JARVIS_ENABLE_APPLE_INTELLIGENCE` - Enable Foundation Models (default: 1)
/// - `JARVIS_ENABLE_WIDGETS` - Enable WidgetKit (default: 1)
/// - `JARVIS_ENABLE_LIVE_ACTIVITIES` - Enable Live Activities (default: 1)
/// - `JARVIS_ENABLE_APP_INTENTS` - Enable App Intents (default: 1)
/// - `JARVIS_ENABLE_CONTROL_CENTER` - Enable Control Center (default: 1)
/// - `JARVIS_ENABLE_SHORTCUTS` - Enable App Shortcuts (default: 1)
/// - `JARVIS_ENABLE_SECURE_SYNC` - Enable Tailscale sync (default: 1)
/// - `JARVIS_ENABLE_BENCHMARKING` - Enable benchmarking (default: 1)
/// - `JARVIS_ENABLE_HF_INTEGRATION` - Enable Hugging Face (default: 1)
/// - `JARVIS_DEBUG_LOGGING` - Enable debug logging (default: 0 in Release)
/// - `JARVIS_TELEMETRY` - Enable anonymous telemetry (default: 0)
///
/// ## CI/CD Metadata
///
/// Injected at build time via `xcodebuild` or CI scripts:
/// - `JARVIS_BUILD_NUMBER` - CI build number
/// - `JARVIS_BUILD_DATE` - ISO 8601 build timestamp
/// - `JARVIS_GIT_COMMIT` - Git commit SHA
/// - `JARVIS_GIT_BRANCH` - Git branch name
/// - `JARVIS_GIT_TAG` - Git tag (if any)
/// - `JARVIS_CI_SYSTEM` - CI system name (GitHub Actions, etc.)
///
/// - SeeAlso: `JARVISIdentity`, `JARVISCapabilities`, `DeviceCapabilities`
public struct JARVISConfiguration: Sendable {

    // MARK: - Build Type Detection

    /// Whether this is a debug build (DEBUG=1).
    ///
    /// In debug builds, additional logging, assertions, and diagnostics are enabled.
    public static let isDebugBuild: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()

    /// Whether this is a release build (DEBUG=0).
    public static let isReleaseBuild: Bool = !isDebugBuild

    /// Whether this is a TestFlight / App Store build.
    public static let isStoreBuild: Bool = {
        #if APP_STORE
        return true
        #else
        return false
        #endif
    }()

    /// Whether this is an internal/enterprise distribution build.
    public static let isInternalBuild: Bool = {
        #if ENTERPRISE
        return true
        #else
        return false
        #endif
    }()

    // MARK: - Feature Flags (Compile-Time)

    // Core Inference Features

    /// Enable tool/function calling support.
    public static let enableToolCalling: Bool = {
        #if JARVIS_ENABLE_TOOL_CALLING
        return true
        #else
        return false
        #endif
    }()

    /// Enable step-by-step reasoning / chain-of-thought.
    public static let enableReasoning: Bool = {
        #if JARVIS_ENABLE_REASONING
        return true
        #else
        return false
        #endif
    }()

    /// Enable vision/image understanding models.
    public static let enableVision: Bool = {
        #if JARVIS_ENABLE_VISION
        return true
        #else
        return false
        #endif
    }()

    // Voice Features

    /// Enable speech-to-text (Whisper.cpp).
    public static let enableVoiceSTT: Bool = {
        #if JARVIS_ENABLE_VOICE_STT
        return true
        #else
        return false
        #endif
    }()

    /// Enable text-to-speech (Kokoro/Phonon).
    public static let enableVoiceTTS: Bool = {
        #if JARVIS_ENABLE_VOICE_TTS
        return true
        #else
        return false
        #endif
    }()

    /// Enable combined voice features.
    public static let enableVoice: Bool = enableVoiceSTT && enableVoiceTTS

    // Advanced Inference Optimizations

    /// Enable speculative decoding with draft model.
    public static let enableSpeculativeDecoding: Bool = {
        #if JARVIS_ENABLE_SPECULATIVE
        return true
        #else
        return false
        #endif
    }()

    /// Enable Flash Attention v2/v3.
    public static let enableFlashAttention: Bool = {
        #if JARVIS_ENABLE_FLASH_ATTENTION
        return true
        #else
        return false
        #endif
    }()

    /// Enable KV cache quantization (q8_0, q4_0, F16).
    public static let enableKVCacheQuantization: Bool = {
        #if JARVIS_ENABLE_KV_QUANT
        return true
        #else
        return false
        #endif
    }()

    // Apple Platform Integrations

    /// Enable Apple Intelligence / Foundation Models integration.
    public static let enableAppleIntelligence: Bool = {
        #if JARVIS_ENABLE_APPLE_INTELLIGENCE
        return true
        #else
        return false
        #endif
    }()

    /// Enable WidgetKit home screen widgets.
    public static let enableWidgetKit: Bool = {
        #if JARVIS_ENABLE_WIDGETS
        return true
        #else
        return false
        #endif
    }()

    /// Enable Live Activities (Dynamic Island, Lock Screen).
    public static let enableLiveActivities: Bool = {
        #if JARVIS_ENABLE_LIVE_ACTIVITIES
        return true
        #else
        return false
        #endif
    }()

    /// Enable App Intents (Siri, Shortcuts, Spotlight).
    public static let enableAppIntents: Bool = {
        #if JARVIS_ENABLE_APP_INTENTS
        return true
        #else
        return false
        #endif
    }()

    /// Enable Control Center controls.
    public static let enableControlCenter: Bool = {
        #if JARVIS_ENABLE_CONTROL_CENTER
        return true
        #else
        return false
        #endif
    }()

    /// Enable App Shortcuts.
    public static let enableShortcuts: Bool = {
        #if JARVIS_ENABLE_SHORTCUTS
        return true
        #else
        return false
        #endif
    }()

    // Infrastructure Features

    /// Enable secure Tailscale mesh sync.
    public static let enableSecureSync: Bool = {
        #if JARVIS_ENABLE_SECURE_SYNC
        return true
        #else
        return false
        #endif
    }()

    /// Enable benchmarking engine.
    public static let enableBenchmarking: Bool = {
        #if JARVIS_ENABLE_BENCHMARKING
        return true
        #else
        return false
        #endif
    }()

    /// Enable Hugging Face integration.
    public static let enableHFIntegration: Bool = {
        #if JARVIS_ENABLE_HF_INTEGRATION
        return true
        #else
        return false
        #endif
    }()

    // Debug & Telemetry

    /// Enable debug logging (verbose, file output, console).
    public static let enableDebugLogging: Bool = {
        #if JARVIS_DEBUG_LOGGING
        return true
        #else
        return false
        #endif
    }()

    /// Enable anonymous usage telemetry.
    public static let enableTelemetry: Bool = {
        #if JARVIS_TELEMETRY
        return true
        #else
        return false
        #endif
    }()

    /// Enable experimental features (hidden behind settings).
    public static let enableExperimentalFeatures: Bool = {
        #if JARVIS_EXPERIMENTAL
        return true
        #else
        return false
        #endif
    }()

    // MARK: - Runtime Feature Flags (Configurable)

    /// Runtime feature toggles that can be changed without recompilation.
    ///
    /// These are stored in UserDefaults and can be modified via Settings UI.
    @MainActor
    public final class RuntimeFlags: ObservableObject, Sendable {
        public static let shared = RuntimeFlags()

        private enum Keys {
            static let enableVoice = "jarvis.runtime.enableVoice"
            static let enableVision = "jarvis.runtime.enableVision"
            static let enableSpeculativeDecoding = "jarvis.runtime.enableSpeculativeDecoding"
            static let enableFlashAttention = "jarvis.runtime.enableFlashAttention"
            static let enableKVCacheQuant = "jarvis.runtime.enableKVCacheQuant"
            static let enableAppleIntelligence = "jarvis.runtime.enableAppleIntelligence"
            static let enableWidgets = "jarvis.runtime.enableWidgets"
            static let enableLiveActivities = "jarvis.runtime.enableLiveActivities"
            static let enableAppIntents = "jarvis.runtime.enableAppIntents"
            static let enableSecureSync = "jarvis.runtime.enableSecureSync"
            static let enableBenchmarking = "jarvis.runtime.enableBenchmarking"
            static let enableHFIntegration = "jarvis.runtime.enableHFIntegration"
            static let enableTelemetry = "jarvis.runtime.enableTelemetry"
            static let enableExperimental = "jarvis.runtime.enableExperimental"
        }

        private let defaults: UserDefaults

        @Published public var enableVoice: Bool
        @Published public var enableVision: Bool
        @Published public var enableSpeculativeDecoding: Bool
        @Published public var enableFlashAttention: Bool
        @Published public var enableKVCacheQuant: Bool
        @Published public var enableAppleIntelligence: Bool
        @Published public var enableWidgets: Bool
        @Published public var enableLiveActivities: Bool
        @Published public var enableAppIntents: Bool
        @Published public var enableSecureSync: Bool
        @Published public var enableBenchmarking: Bool
        @Published public var enableHFIntegration: Bool
        @Published public var enableTelemetry: Bool
        @Published public var enableExperimental: Bool

        private init(defaults: UserDefaults = .standard) {
            self.defaults = defaults

            self.enableVoice = defaults.object(forKey: Keys.enableVoice) as? Bool ?? JARVISConfiguration.enableVoice
            self.enableVision = defaults.object(forKey: Keys.enableVision) as? Bool ?? JARVISConfiguration.enableVision
            self.enableSpeculativeDecoding = defaults.object(forKey: Keys.enableSpeculativeDecoding) as? Bool ?? JARVISConfiguration.enableSpeculativeDecoding
            self.enableFlashAttention = defaults.object(forKey: Keys.enableFlashAttention) as? Bool ?? JARVISConfiguration.enableFlashAttention
            self.enableKVCacheQuant = defaults.object(forKey: Keys.enableKVCacheQuant) as? Bool ?? JARVISConfiguration.enableKVCacheQuantization
            self.enableAppleIntelligence = defaults.object(forKey: Keys.enableAppleIntelligence) as? Bool ?? JARVISConfiguration.enableAppleIntelligence
            self.enableWidgets = defaults.object(forKey: Keys.enableWidgets) as? Bool ?? JARVISConfiguration.enableWidgetKit
            self.enableLiveActivities = defaults.object(forKey: Keys.enableLiveActivities) as? Bool ?? JARVISConfiguration.enableLiveActivities
            self.enableAppIntents = defaults.object(forKey: Keys.enableAppIntents) as? Bool ?? JARVISConfiguration.enableAppIntents
            self.enableSecureSync = defaults.object(forKey: Keys.enableSecureSync) as? Bool ?? JARVISConfiguration.enableSecureSync
            self.enableBenchmarking = defaults.object(forKey: Keys.enableBenchmarking) as? Bool ?? JARVISConfiguration.enableBenchmarking
            self.enableHFIntegration = defaults.object(forKey: Keys.enableHFIntegration) as? Bool ?? JARVISConfiguration.enableHFIntegration
            self.enableTelemetry = defaults.object(forKey: Keys.enableTelemetry) as? Bool ?? JARVISConfiguration.enableTelemetry
            self.enableExperimental = defaults.object(forKey: Keys.enableExperimental) as? Bool ?? JARVISConfiguration.enableExperimentalFeatures
        }

        public func update(_ key: String, value: Bool) {
            defaults.set(value, forKey: key)
            objectWillChange.send()
        }

        public func resetToDefaults() {
            enableVoice = JARVISConfiguration.enableVoice
            enableVision = JARVISConfiguration.enableVision
            enableSpeculativeDecoding = JARVISConfiguration.enableSpeculativeDecoding
            enableFlashAttention = JARVISConfiguration.enableFlashAttention
            enableKVCacheQuant = JARVISConfiguration.enableKVCacheQuantization
            enableAppleIntelligence = JARVISConfiguration.enableAppleIntelligence
            enableWidgets = JARVISConfiguration.enableWidgetKit
            enableLiveActivities = JARVISConfiguration.enableLiveActivities
            enableAppIntents = JARVISConfiguration.enableAppIntents
            enableSecureSync = JARVISConfiguration.enableSecureSync
            enableBenchmarking = JARVISConfiguration.enableBenchmarking
            enableHFIntegration = JARVISConfiguration.enableHFIntegration
            enableTelemetry = JARVISConfiguration.enableTelemetry
            enableExperimental = JARVISConfiguration.enableExperimentalFeatures
        }

        /// Returns effective flags considering both compile-time and runtime settings.
        /// A feature is enabled only if BOTH compile-time AND runtime flags are true.
        public var effectiveFlags: EffectiveFlags {
            EffectiveFlags(
                enableVoice: JARVISConfiguration.enableVoice && enableVoice,
                enableVision: JARVISConfiguration.enableVision && enableVision,
                enableSpeculativeDecoding: JARVISConfiguration.enableSpeculativeDecoding && enableSpeculativeDecoding,
                enableFlashAttention: JARVISConfiguration.enableFlashAttention && enableFlashAttention,
                enableKVCacheQuantization: JARVISConfiguration.enableKVCacheQuantization && enableKVCacheQuant,
                enableAppleIntelligence: JARVISConfiguration.enableAppleIntelligence && enableAppleIntelligence,
                enableWidgetKit: JARVISConfiguration.enableWidgetKit && enableWidgets,
                enableLiveActivities: JARVISConfiguration.enableLiveActivities && enableLiveActivities,
                enableAppIntents: JARVISConfiguration.enableAppIntents && enableAppIntents,
                enableControlCenter: JARVISConfiguration.enableControlCenter, // Compile-time only
                enableShortcuts: JARVISConfiguration.enableShortcuts, // Compile-time only
                enableSecureSync: JARVISConfiguration.enableSecureSync && enableSecureSync,
                enableBenchmarking: JARVISConfiguration.enableBenchmarking && enableBenchmarking,
                enableHFIntegration: JARVISConfiguration.enableHFIntegration && enableHFIntegration,
                enableDebugLogging: JARVISConfiguration.enableDebugLogging, // Compile-time only
                enableTelemetry: JARVISConfiguration.enableTelemetry && enableTelemetry,
                enableExperimentalFeatures: JARVISConfiguration.enableExperimentalFeatures && enableExperimental
            )
        }
    }

    /// Effective feature flags combining compile-time and runtime settings.
    public struct EffectiveFlags: Sendable, Hashable {
        public let enableVoice: Bool
        public let enableVision: Bool
        public let enableSpeculativeDecoding: Bool
        public let enableFlashAttention: Bool
        public let enableKVCacheQuantization: Bool
        public let enableAppleIntelligence: Bool
        public let enableWidgetKit: Bool
        public let enableLiveActivities: Bool
        public let enableAppIntents: Bool
        public let enableControlCenter: Bool
        public let enableShortcuts: Bool
        public let enableSecureSync: Bool
        public let enableBenchmarking: Bool
        public let enableHFIntegration: Bool
        public let enableDebugLogging: Bool
        public let enableTelemetry: Bool
        public let enableExperimentalFeatures: Bool

        /// Converts to JARVISCapabilities for the current effective configuration.
        public func toCapabilities() -> JARVISCapabilities {
            var caps = JARVISCapabilities.minimumViable
            if enableVoice { caps.insert(.voice) }
            if enableVision { caps.insert(.vision) }
            if enableSpeculativeDecoding { caps.insert(.speculativeDecoding) }
            if enableFlashAttention { caps.insert(.flashAttention) }
            if enableKVCacheQuantization { caps.insert(.kvCacheQuant) }
            if enableAppleIntelligence { caps.insert(.appleIntelligence) }
            if enableWidgetKit { caps.insert(.widgetKit) }
            if enableLiveActivities { caps.insert(.liveActivities) }
            if enableAppIntents { caps.insert(.appIntents) }
            if enableControlCenter { caps.insert(.controlCenter) }
            if enableShortcuts { caps.insert(.shortcuts) }
            if enableSecureSync { caps.insert(.secureSync) }
            if enableBenchmarking { caps.insert(.benchmarking) }
            if enableHFIntegration { caps.insert(.hfIntegration) }
            return caps
        }
    }

    // MARK: - Build Metadata (Injected at Compile Time)

    /// CI build number (injected via build script).
    public static let buildNumber: String = {
        #if JARVIS_BUILD_NUMBER
        return "\(JARVIS_BUILD_NUMBER)"
        #else
        return "local"
        #endif
    }()

    /// ISO 8601 build timestamp (injected via build script).
    public static let buildDate: String = {
        #if JARVIS_BUILD_DATE
        return "\(JARVIS_BUILD_DATE)"
        #else
        return ISO8601DateFormatter().string(from: Date())
        #endif
    }()

    /// Git commit SHA (injected via build script).
    public static let gitCommit: String = {
        #if JARVIS_GIT_COMMIT
        return "\(JARVIS_GIT_COMMIT)"
        #else
        return "unknown"
        #endif
    }()

    /// Git branch name (injected via build script).
    public static let gitBranch: String = {
        #if JARVIS_GIT_BRANCH
        return "\(JARVIS_GIT_BRANCH)"
        #else
        return "local"
        #endif
    }()

    /// Git tag (injected via build script).
    public static let gitTag: String = {
        #if JARVIS_GIT_TAG
        return "\(JARVIS_GIT_TAG)"
        #else
        return ""
        #endif
    }()

    /// CI system name (injected via build script).
    public static let ciSystem: String = {
        #if JARVIS_CI_SYSTEM
        return "\(JARVIS_CI_SYSTEM)"
        #else
        return "local"
        #endif
    }()

    /// Xcode version used for build (injected via build script).
    public static let xcodeVersion: String = {
        #if JARVIS_XCODE_VERSION
        return "\(JARVIS_XCODE_VERSION)"
        #else
        return "unknown"
        #endif
    }()

    /// Swift version used for build.
    public static let swiftVersion: String = {
        #if swift(>=6.0)
        return "6.0+"
        #elseif swift(>=5.10)
        return "5.10"
        #elseif swift(>=5.9)
        return "5.9"
        #else
        return "unknown"
        #endif
    }()

    // MARK: - Derived Build Information

    /// Full build identifier string for display and crash reports.
    public static var buildIdentifier: String {
        var components = ["v\(JARVISIdentity.version)"]
        if !buildNumber.isEmpty && buildNumber != "local" {
            components.append("b\(buildNumber)")
        }
        if !gitTag.isEmpty {
            components.append("(\(gitTag))")
        } else if gitCommit != "unknown" {
            let shortCommit = String(gitCommit.prefix(8))
            components.append("(\(shortCommit))")
        }
        if isDebugBuild { components.append("DEBUG") }
        return components.joined(separator: " ")
    }

    /// Complete build metadata dictionary for diagnostics/export.
    public static var buildMetadata: [String: String] {
        [
            "version": JARVISIdentity.version,
            "buildNumber": buildNumber,
            "buildDate": buildDate,
            "gitCommit": gitCommit,
            "gitBranch": gitBranch,
            "gitTag": gitTag,
            "ciSystem": ciSystem,
            "xcodeVersion": xcodeVersion,
            "swiftVersion": swiftVersion,
            "isDebugBuild": "\(isDebugBuild)",
            "isReleaseBuild": "\(isReleaseBuild)",
            "isStoreBuild": "\(isStoreBuild)",
            "isInternalBuild": "\(isInternalBuild)",
            "buildIdentifier": buildIdentifier
        ]
    }

    // MARK: - Feature Flag Validation

    /// Validates that the current configuration is consistent.
    ///
    /// - Returns: Array of warning messages (empty if valid).
    public static func validateConfiguration() -> [String] {
        var warnings: [String] = []

        // Voice requires both STT and TTS
        if enableVoiceSTT != enableVoiceTTS {
            warnings.append("Voice STT and TTS should be enabled together")
        }

        // Apple Intelligence requires iOS 18+
        if enableAppleIntelligence {
            #if !os(iOS)
            warnings.append("Apple Intelligence only available on iOS")
            #elseif compiler(<5.10) // rough proxy for iOS 18 SDK
            warnings.append("Apple Intelligence requires iOS 18+ SDK")
            #endif
        }

        // Flash Attention requires Metal 3
        if enableFlashAttention {
            #if !canImport(Metal)
            warnings.append("Flash Attention requires Metal framework")
            #endif
        }

        // Speculative decoding requires extra RAM
        if enableSpeculativeDecoding && !enableVoice {
            // Just a note, not a warning
        }

        // Debug logging should not be in release
        if enableDebugLogging && isReleaseBuild {
            warnings.append("Debug logging enabled in release build")
        }

        // Telemetry should be opt-in
        if enableTelemetry && isDebugBuild {
            warnings.append("Telemetry enabled in debug build")
        }

        return warnings
    }

    // MARK: - Default Configurations

    /// Returns the default effective flags for the current build configuration.
    @MainActor
    public static var defaultEffectiveFlags: EffectiveFlags {
        RuntimeFlags.shared.effectiveFlags
    }

    /// Creates a minimal configuration for testing/ci.
    public static let minimal: EffectiveFlags = EffectiveFlags(
        enableVoice: false,
        enableVision: false,
        enableSpeculativeDecoding: false,
        enableFlashAttention: false,
        enableKVCacheQuantization: false,
        enableAppleIntelligence: false,
        enableWidgetKit: false,
        enableLiveActivities: false,
        enableAppIntents: false,
        enableControlCenter: false,
        enableShortcuts: false,
        enableSecureSync: false,
        enableBenchmarking: false,
        enableHFIntegration: false,
        enableDebugLogging: false,
        enableTelemetry: false,
        enableExperimentalFeatures: false
    )

    /// Creates a full configuration with all features enabled.
    public static let full: EffectiveFlags = EffectiveFlags(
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
}

// MARK: - Build Script Helpers

/// Generates the xcconfig content for injecting build metadata.
///
/// Run this in CI before `xcodebuild` to inject build information.
/// Usage: `swift run JARVISConfigGenerator > JARVISBuildConfig.xcconfig`
public struct BuildConfigGenerator {
    public static func generateXCConfig() -> String {
        let buildNumber = ProcessInfo.processInfo.environment["BUILD_NUMBER"] ?? "0"
        let buildDate = ISO8601DateFormatter().string(from: Date())
        let gitCommit = ProcessInfo.processInfo.environment["GITHUB_SHA"] ??
                       ProcessInfo.processInfo.environment["GIT_COMMIT"] ?? "unknown"
        let gitBranch = ProcessInfo.processInfo.environment["GITHUB_REF_NAME"] ??
                       ProcessInfo.processInfo.environment["GIT_BRANCH"] ?? "local"
        let gitTag = ProcessInfo.processInfo.environment["GITHUB_REF_TAG"] ?? ""
        let ciSystem = ProcessInfo.processInfo.environment["CI_SYSTEM"] ??
                      (ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" ? "GitHub Actions" : "local")
        let xcodeVersion = ProcessInfo.processInfo.environment["XCODE_VERSION"] ?? "unknown"

        return """
        // Generated by JARVISConfiguration.BuildConfigGenerator
        // Do not edit manually; regenerate in CI.

        JARVIS_BUILD_NUMBER = \(buildNumber)
        JARVIS_BUILD_DATE = \(buildDate)
        JARVIS_GIT_COMMIT = \(gitCommit)
        JARVIS_GIT_BRANCH = \(gitBranch)
        JARVIS_GIT_TAG = \(gitTag)
        JARVIS_CI_SYSTEM = \(ciSystem)
        JARVIS_XCODE_VERSION = \(xcodeVersion)

        // Feature flags (override in CI for specific builds)
        // JARVIS_ENABLE_VOICE = 1
        // JARVIS_ENABLE_VISION = 1
        // JARVIS_ENABLE_SPECULATIVE = 1
        // JARVIS_ENABLE_FLASH_ATTENTION = 1
        // JARVIS_ENABLE_KV_QUANT = 1
        // JARVIS_ENABLE_APPLE_INTELLIGENCE = 1
        // JARVIS_ENABLE_WIDGETS = 1
        // JARVIS_ENABLE_LIVE_ACTIVITIES = 1
        // JARVIS_ENABLE_APP_INTENTS = 1
        // JARVIS_ENABLE_CONTROL_CENTER = 1
        // JARVIS_ENABLE_SHORTCUTS = 1
        // JARVIS_ENABLE_SECURE_SYNC = 1
        // JARVIS_ENABLE_BENCHMARKING = 1
        // JARVIS_ENABLE_HF_INTEGRATION = 1
        // JARVIS_DEBUG_LOGGING = 0
        // JARVIS_TELEMETRY = 0
        // JARVIS_EXPERIMENTAL = 0
        """
    }
}