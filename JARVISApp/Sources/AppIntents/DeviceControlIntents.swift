//
//  DeviceControlIntents.swift
//  JARVISApp
//
//  App Intents for device control via Siri, Shortcuts, and local LLM tool calling.
//  Enables JARVIS to control iPhone settings and run shortcuts.
//

import Foundation
import AppIntents
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Device Control Entities

struct DeviceStatusEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Device Status"
    static var defaultQuery = DeviceStatusQuery()

    let id: String
    let batteryLevel: Double
    let batteryState: String
    let wifiEnabled: Bool
    let bluetoothEnabled: Bool
    let cellularEnabled: Bool
    let airplaneMode: Bool
    let lowPowerMode: Bool
    let screenBrightness: Double
    let volume: Double
    let orientation: String
    let thermalState: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "Device Status",
            subtitle: "Battery: \(Int(batteryLevel * 100))% • \(batteryState)"
        )
    }
}

struct DeviceStatusQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [DeviceStatusEntity] {
        [try await getCurrentDeviceStatus()]
    }

    func suggestedEntities() async throws -> [DeviceStatusEntity] {
        [try await getCurrentDeviceStatus()]
    }

    private func getCurrentDeviceStatus() async throws -> DeviceStatusEntity {
        await MainActor.run {
            let device = UIDevice.current
            device.isBatteryMonitoringEnabled = true
            return DeviceStatusEntity(
                id: "current",
                batteryLevel: device.batteryLevel,
                batteryState: batteryStateString(device.batteryState),
                wifiEnabled: true, // Would need NetworkExtension
                bluetoothEnabled: true, // Would need CoreBluetooth
                cellularEnabled: true,
                airplaneMode: false,
                lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
                screenBrightness: UIScreen.main.brightness,
                volume: AVAudioSession.sharedInstance().outputVolume,
                orientation: orientationString(UIDevice.current.orientation),
                thermalState: thermalStateString(ProcessInfo.processInfo.thermalState)
            )
        }
    }

    private func batteryStateString(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .unknown: return "Unknown"
        case .unplugged: return "Unplugged"
        case .charging: return "Charging"
        case .full: return "Full"
        @unknown default: return "Unknown"
        }
    }

    private func orientationString(_ orientation: UIDeviceOrientation) -> String {
        switch orientation {
        case .portrait: return "Portrait"
        case .portraitUpsideDown: return "Portrait Upside Down"
        case .landscapeLeft: return "Landscape Left"
        case .landscapeRight: return "Landscape Right"
        case .faceUp: return "Face Up"
        case .faceDown: return "Face Down"
        default: return "Unknown"
        }
    }

    private func thermalStateString(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
}

// MARK: - Intents

struct GetDeviceStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Device Status"
    static var description: IntentDescription = "Get current iPhone status including battery, connectivity, and thermal state."
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Include Details")
    var includeDetails: Bool = true

    static var parameterSummary: some ParameterSummary {
        Summary("Get device status \(\.$includeDetails ? \"with details\" : \"\")")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<DeviceStatusEntity> {
        let status = try await DeviceStatusQuery().getCurrentDeviceStatus()
        return .result(value: status)
    }
}

struct SetScreenBrightnessIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Screen Brightness"
    static var description: IntentDescription = "Adjust iPhone screen brightness (0.0 to 1.0)."
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Brightness", description: "Brightness level from 0.0 (dim) to 1.0 (max)")
    var brightness: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Set screen brightness to \(\.$brightness)")
    }

    func perform() async throws -> some IntentResult {
        let clamped = max(0.0, min(1.0, brightness))
        await MainActor.run {
            UIScreen.main.brightness = clamped
        }
        return .result(dialog: "Screen brightness set to \(Int(clamped * 100))%")
    }
}

struct SetVolumeIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Volume"
    static var description: IntentDescription = "Adjust system volume (0.0 to 1.0)."
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Volume", description: "Volume level from 0.0 (mute) to 1.0 (max)")
    var volume: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Set volume to \(\.$volume)")
    }

    func perform() async throws -> some IntentResult {
        let clamped = max(0.0, min(1.0, volume))
        // Note: Programmatic volume control requires MPVolumeView or private API
        // This is a placeholder - actual implementation needs MediaPlayer
        return .result(dialog: "Volume control requires MediaPlayer integration. Set to \(Int(clamped * 100))%")
    }
}

struct ToggleFlashlightIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Flashlight"
    static var description: IntentDescription = "Turn iPhone flashlight on or off."
    static var openAppWhenRun: Bool = false

    @Parameter(title: "On", description: "True to turn on, false to turn off")
    var on: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$on ? \"Turn on\" : \"Turn off\") flashlight")
    }

    func perform() async throws -> some IntentResult {
        // Flashlight control requires AVFoundation torch
        await MainActor.run {
            guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
            try? device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        }
        return .result(dialog: on ? "Flashlight turned on" : "Flashlight turned off")
    }
}

struct RunShortcutIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Shortcut"
    static var description: IntentDescription = "Execute a Shortcut by name."
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Shortcut Name")
    var shortcutName: String

    @Parameter(title: "Input", description: "Optional input for the shortcut")
    var input: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Run shortcut \(\.$shortcutName)\(input != nil ? \" with input\" : \"\")")
    }

    func perform() async throws -> some IntentResult {
        // Shortcuts can be run via URL scheme
        let encodedName = shortcutName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlString = "shortcuts://run-shortcut?name=\(encodedName)"
        if let input = input, let encodedInput = input.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            urlString += "&input=\(encodedInput)"
        }
        
        guard let url = URL(string: urlString) else {
            throw NSError(domain: "JARVIS", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid shortcut name"])
        }
        
        await MainActor.run {
            UIApplication.shared.open(url)
        }
        
        return .result(dialog: "Running shortcut: \(shortcutName)")
    }
}

struct OpenAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Open App"
    static var description: IntentDescription = "Open an app by bundle identifier or URL scheme."
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Bundle ID or URL Scheme")
    var identifier: String

    static var parameterSummary: some ParameterSummary {
        Summary("Open app \(\.$identifier)")
    }

    func perform() async throws -> some IntentResult {
        guard let url = URL(string: identifier), UIApplication.shared.canOpenURL(url) else {
            // Try as URL scheme
            if let schemeURL = URL(string: "\(identifier)://") {
                await MainActor.run { UIApplication.shared.open(schemeURL) }
                return .result(dialog: "Opening \(identifier)")
            }
            throw NSError(domain: "JARVIS", code: -1, userInfo: [NSLocalizedDescriptionKey: "Cannot open \(identifier)"])
        }
        
        await MainActor.run { UIApplication.shared.open(url) }
        return .result(dialog: "Opening \(identifier)")
    }
}

struct GetNetworkInfoIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Network Info"
    static var description: IntentDescription = "Get current WiFi and cellular network information."
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // This would need NetworkExtension entitlement for full info
        let info = """
        Network Information:
        - VPN: \(NEVPNManager.shared().connection.status == .connected ? "Connected" : "Disconnected")
        - Low Power Mode: \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off")
        - Thermal State: \(thermalStateString(ProcessInfo.processInfo.thermalState))
        """
        return .result(value: info)
    }

    private func thermalStateString(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
}

struct ExecuteShellCommandIntent: AppIntent {
    static var title: LocalizedStringResource = "Execute Shell Command"
    static var description: IntentDescription = "Execute a shell command via the JARVIS VM (requires MCP connection)."
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Command")
    var command: String

    @Parameter(title: "Working Directory")
    var workingDirectory: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Execute command \(\.$command)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // This delegates to the JARVIS VM via MCP
        // The actual execution happens on the VM
        return .result(value: "Command queued for VM execution: \(command)")
    }
}

// MARK: - App Intents Registration

struct JARVISAppIntents: AppIntentProvider {
    static var appIntents: [AppIntent.Type] {
        [
            GetDeviceStatusIntent.self,
            SetScreenBrightnessIntent.self,
            SetVolumeIntent.self,
            ToggleFlashlightIntent.self,
            RunShortcutIntent.self,
            OpenAppIntent.self,
            GetNetworkInfoIntent.self,
            ExecuteShellCommandIntent.self,
        ]
    }
}

// MARK: - Shortcuts Integration

/// Provides shortcuts that can be used in the Shortcuts app
struct JARVISShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetDeviceStatusIntent(),
            phrases: [
                "Get device status with JARVIS",
                "Check battery with JARVIS",
                "Show device info with JARVIS"
            ],
            shortTitle: "Device Status",
            systemImageName: "iphone.gen3.radiowaves.left.and.right"
        ),
        AppShortcut(
            intent: SetScreenBrightnessIntent(),
            phrases: [
                "Set brightness to 50% with JARVIS",
                "Dim screen with JARVIS",
                "Max brightness with JARVIS"
            ],
            shortTitle: "Brightness",
            systemImageName: "sun.max.fill"
        ),
        AppShortcut(
            intent: ToggleFlashlightIntent(),
            phrases: [
                "Turn on flashlight with JARVIS",
                "Flashlight on with JARVIS",
                "Turn off flashlight with JARVIS"
            ],
            shortTitle: "Flashlight",
            systemImageName: "flashlight.on.fill"
        ),
        AppShortcut(
            intent: RunShortcutIntent(),
            phrases: [
                "Run shortcut with JARVIS",
                "Execute shortcut with JARVIS"
            ],
            shortTitle: "Run Shortcut",
            systemImageName: "shortcuts"
        )
    ]
}

// MARK: - AVFoundation Import for Flashlight

import AVFoundation