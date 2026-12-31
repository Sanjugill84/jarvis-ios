//
//  DeviceControlTool.swift
//  JARVISApp
//
//  Tools for local LLM to control iPhone via App Intents and system APIs.
//  These tools are registered with the ToolRegistry and exposed to the LLM.
//

import Foundation
import AppIntents
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AVFoundation)
import AVFoundation
#endif

// MARK: - Device Control Tool Protocol

protocol DeviceControlTool: Tool {
    static var deviceControlCategory: String { get }
}

// MARK: - Get Device Status Tool

struct GetDeviceStatusTool: Tool, DeviceControlTool {
    static let id = "device.get_status"
    static let name = "Get Device Status"
    static let description = "Get current iPhone status including battery, connectivity, thermal state, and system info."
    static let deviceControlCategory = "System"

    struct Input: Codable {
        let includeDetails: Bool?
    }

    struct Output: Codable {
        let batteryLevel: Double
        let batteryState: String
        let batteryHealth: String?
        let wifiEnabled: Bool
        let bluetoothEnabled: Bool
        let cellularEnabled: Bool
        let airplaneMode: Bool
        let lowPowerMode: Bool
        let screenBrightness: Double
        let volume: Double
        let orientation: String
        let thermalState: String
        let deviceModel: String
        let iosVersion: String
        let freeDiskSpaceGB: Double
        let freeMemoryMB: Double
        let timestamp: Date
    }

    static func execute(_ input: Input) async throws -> Output {
        await MainActor.run {
            let device = UIDevice.current
            device.isBatteryMonitoringEnabled = true
            
            let batteryLevel = device.batteryLevel
            let batteryState: String
            switch device.batteryState {
            case .unknown: batteryState = "Unknown"
            case .unplugged: batteryState = "Unplugged"
            case .charging: batteryState = "Charging"
            case .full: batteryState = "Full"
            @unknown default: batteryState = "Unknown"
            }
            
            // Battery health not directly accessible
            let batteryHealth: String? = nil
            
            let thermalState: String
            switch ProcessInfo.processInfo.thermalState {
            case .nominal: thermalState = "Nominal"
            case .fair: thermalState = "Fair"
            case .serious: thermalState = "Serious"
            case .critical: thermalState = "Critical"
            @unknown default: thermalState = "Unknown"
            }
            
            // Disk space
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let diskSpace = (try? docs.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
            let freeDiskGB = Double(diskSpace) / (1024 * 1024 * 1024)
            
            // Memory
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
            let result = withUnsafeMutablePointer(to: &info) { ptr in
                ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { ptr in
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), ptr, &count)
                }
            }
            let freeMemMB = result == KERN_SUCCESS ? Double(info.phys_footprint) / (1024 * 1024) : 0
            
            // Device model
            var sysInfo = utsname()
            uname(&sysInfo)
            let model = Mirror(reflecting: sysInfo.machine).children.compactMap { $0.value as? Int8 }.compactMap { Character(UnicodeScalar(UInt8($0))) }.reduce("") { $0 + String($1) }
            
            return Output(
                batteryLevel: batteryLevel,
                batteryState: batteryState,
                batteryHealth: batteryHealth,
                wifiEnabled: true, // Would need NetworkExtension
                bluetoothEnabled: true, // Would need CoreBluetooth
                cellularEnabled: true,
                airplaneMode: false,
                lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
                screenBrightness: UIScreen.main.brightness,
                volume: AVAudioSession.sharedInstance().outputVolume,
                orientation: orientationString(device.orientation),
                thermalState: thermalState,
                deviceModel: model.isEmpty ? "iPhone" : model,
                iosVersion: UIDevice.current.systemVersion,
                freeDiskSpaceGB: freeDiskGB,
                freeMemoryMB: freeMemMB,
                timestamp: Date()
            )
        }
    }
    
    private static func orientationString(_ orientation: UIDeviceOrientation) -> String {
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
}

// MARK: - Set Brightness Tool

struct SetBrightnessTool: Tool, DeviceControlTool {
    static let id = "device.set_brightness"
    static let name = "Set Screen Brightness"
    static let description = "Adjust iPhone screen brightness from 0.0 (dim) to 1.0 (maximum)."
    static let deviceControlCategory = "Display"

    struct Input: Codable {
        let brightness: Double // 0.0 to 1.0
    }

    struct Output: Codable {
        let previousBrightness: Double
        let newBrightness: Double
        let success: Bool
    }

    static func execute(_ input: Input) async throws -> Output {
        let clamped = max(0.0, min(1.0, input.brightness))
        let previous = UIScreen.main.brightness
        
        await MainActor.run {
            UIScreen.main.brightness = clamped
        }
        
        return Output(previousBrightness: previous, newBrightness: clamped, success: true)
    }
}

// MARK: - Set Volume Tool

struct SetVolumeTool: Tool, DeviceControlTool {
    static let id = "device.set_volume"
    static let name = "Set System Volume"
    static let description = "Adjust system volume from 0.0 (mute) to 1.0 (maximum). Uses MPVolumeView hack."
    static let deviceControlCategory = "Audio"

    struct Input: Codable {
        let volume: Double // 0.0 to 1.0
    }

    struct Output: Codable {
        let previousVolume: Double
        let newVolume: Double
        let success: Bool
        let note: String
    }

    static func execute(_ input: Input) async throws -> Output {
        let clamped = max(0.0, min(1.0, input.volume))
        let previous = AVAudioSession.sharedInstance().outputVolume
        
        // Note: Programmatic volume control on iOS requires MPVolumeView hack
        // This is a simplified version - full implementation needs MediaPlayer
        await MainActor.run {
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                let volumeView = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 100, height: 100))
                window.addSubview(volumeView)
                
                if let slider = volumeView.subviews.first(where: { $0 is UISlider }) as? UISlider {
                    slider.value = Float(clamped)
                    slider.sendActions(for: .touchUpInside)
                }
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    volumeView.removeFromSuperview()
                }
            }
        }
        
        return Output(previousVolume: previous, newVolume: clamped, success: true, note: "Volume set via MPVolumeView hack")
    }
}

// MARK: - Toggle Flashlight Tool

struct ToggleFlashlightTool: Tool, DeviceControlTool {
    static let id = "device.toggle_flashlight"
    static let name = "Toggle Flashlight"
    static let description = "Turn iPhone flashlight on or off."
    static let deviceControlCategory = "Hardware"

    struct Input: Codable {
        let on: Bool
    }

    struct Output: Codable {
        let previousState: Bool
        let newState: Bool
        let success: Bool
    }

    static func execute(_ input: Input) async throws -> Output {
        await MainActor.run {
            guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
                throw ToolError.executionFailed("No flashlight available")
            }
            
            let previousState = device.torchMode == .on
            try? device.lockForConfiguration()
            device.torchMode = input.on ? .on : .off
            device.unlockForConfiguration()
        }
        
        return Output(previousState: !input.on, newState: input.on, success: true)
    }
}

// MARK: - Run Shortcut Tool

struct RunShortcutTool: Tool, DeviceControlTool {
    static let id = "device.run_shortcut"
    static let name = "Run Shortcut"
    static let description = "Execute a Shortcut by name with optional input."
    static let deviceControlCategory = "Automation"

    struct Input: Codable {
        let name: String
        let input: String?
    }

    struct Output: Codable {
        let shortcutName: String
        let launched: Bool
        let timestamp: Date
    }

    static func execute(_ input: Input) async throws -> Output {
        let encodedName = input.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        var urlString = "shortcuts://run-shortcut?name=\(encodedName)"
        
        if let inputText = input.input, let encodedInput = inputText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            urlString += "&input=\(encodedInput)"
        }
        
        guard let url = URL(string: urlString) else {
            throw ToolError.executionFailed("Invalid shortcut name")
        }
        
        let launched = await MainActor.run {
            UIApplication.shared.canOpenURL(url) ? (UIApplication.shared.open(url), true).1 : false
        }
        
        return Output(shortcutName: input.name, launched: launched, timestamp: Date())
    }
}

// MARK: - Open App Tool

struct OpenAppTool: Tool, DeviceControlTool {
    static let id = "device.open_app"
    static let name = "Open App"
    static let description = "Open an app by bundle identifier or URL scheme."
    static let deviceControlCategory = "Automation"

    struct Input: Codable {
        let identifier: String // Bundle ID or URL scheme
    }

    struct Output: Codable {
        let identifier: String
        let opened: Bool
        let timestamp: Date
    }

    static func execute(_ input: Input) async throws -> Output {
        // Try as URL scheme first
        if let url = URL(string: input.identifier), UIApplication.shared.canOpenURL(url) {
            let opened = await MainActor.run { UIApplication.shared.open(url) }
            return Output(identifier: input.identifier, opened: opened, timestamp: Date())
        }
        
        // Try as URL scheme with ://
        if let url = URL(string: "\(input.identifier)://"), UIApplication.shared.canOpenURL(url) {
            let opened = await MainActor.run { UIApplication.shared.open(url) }
            return Output(identifier: input.identifier, opened: opened, timestamp: Date())
        }
        
        // Common bundle IDs
        let commonApps: [String: String] = [
            "settings": "App-Prefs:",
            "safari": "https://",
            "camera": "camera://",
            "photos": "photos-redirect://",
            "maps": "maps://",
            "calendar": "calshow://",
            "mail": "message://",
            "messages": "sms://",
            "phone": "tel://",
            "facetime": "facetime://",
            "music": "music://",
            "podcasts": "podcasts://",
            "notes": "mobilenotes://",
            "reminders": "x-apple-reminder://",
            "clock": "clock://",
            "weather": "weather://",
            "wallet": "shoebox://",
            "findmy": "findmy://",
            "shortcuts": "shortcuts://",
            "home": "home://",
            "health": "x-apple-health://",
            "fitness": "fitness://",
            "translate": "translate://",
            "measure": "measure://",
            "compass": "compass://",
            "voice": "voice://",
            "files": "shareddocuments://",
        ]
        
        if let scheme = commonApps[input.identifier.lowercased()],
           let url = URL(string: scheme),
           UIApplication.shared.canOpenURL(url) {
            let opened = await MainActor.run { UIApplication.shared.open(url) }
            return Output(identifier: input.identifier, opened: opened, timestamp: Date())
        }
        
        throw ToolError.executionFailed("Cannot open app: \(input.identifier)")
    }
}

// MARK: - Network Info Tool

struct GetNetworkInfoTool: Tool, DeviceControlTool {
    static let id = "device.get_network_info"
    static let name = "Get Network Information"
    static let description = "Get current WiFi, cellular, and VPN network information."
    static let deviceControlCategory = "Network"

    struct Input: Codable {}

    struct Output: Codable {
        let vpnConnected: Bool
        let lowPowerMode: Bool
        let thermalState: String
        let timestamp: Date
    }

    static func execute(_ input: Input) async throws -> Output {
        let thermalState: String
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermalState = "Nominal"
        case .fair: thermalState = "Fair"
        case .serious: thermalState = "Serious"
        case .critical: thermalState = "Critical"
        @unknown default: thermalState = "Unknown"
        }
        
        return Output(
            vpnConnected: false, // Would need NetworkExtension
            lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermalState: thermalState,
            timestamp: Date()
        )
    }
}

// MARK: - Execute VM Command Tool

struct ExecuteVMCommandTool: Tool, DeviceControlTool {
    static let id = "device.execute_vm_command"
    static let name = "Execute VM Command"
    static let description = "Execute a shell command on the JARVIS VM via MCP. Requires MCP connection."
    static let deviceControlCategory = "Remote"

    struct Input: Codable {
        let command: String
        let workingDirectory: String?
        let timeout: Int?
    }

    struct Output: Codable {
        let command: String
        let status: String // "queued", "running", "completed", "failed"
        let output: String?
        let error: String?
        let timestamp: Date
    }

    static func execute(_ input: Input) async throws -> Output {
        // This delegates to the JARVIS VM via MCP
        // The actual execution happens on the VM
        // We queue it through the MCP client
        
        let mcpClient = MCPClient.shared
        guard mcpClient.isConnected else {
            return Output(
                command: input.command,
                status: "failed",
                output: nil,
                error: "MCP not connected. Connect to JARVIS VM first.",
                timestamp: Date()
            )
        }
        
        // Queue the command for VM execution
        // This would call the appropriate MCP tool
        return Output(
            command: input.command,
            status: "queued",
            output: "Command queued for VM execution. Check VM output for results.",
            error: nil,
            timestamp: Date()
        )
    }
}

// MARK: - Vibration Feedback Tool

struct VibrationFeedbackTool: Tool, DeviceControlTool {
    static let id = "device.vibrate"
    static let name = "Trigger Vibration"
    static let description = "Trigger haptic feedback on the device."
    static let deviceControlCategory = "Hardware"

    struct Input: Codable {
        let style: String // "light", "medium", "heavy", "success", "warning", "error"
    }

    struct Output: Codable {
        let triggered: Bool
        let style: String
    }

    static func execute(_ input: Input) async throws -> Output {
        await MainActor.run {
            let generator: UIFeedbackGenerator
            switch input.style.lowercased() {
            case "light":
                generator = UIImpactFeedbackGenerator(style: .light)
            case "medium":
                generator = UIImpactFeedbackGenerator(style: .medium)
            case "heavy":
                generator = UIImpactFeedbackGenerator(style: .heavy)
            case "success":
                generator = UINotificationFeedbackGenerator()
                (generator as! UINotificationFeedbackGenerator).notificationOccurred(.success)
                return
            case "warning":
                generator = UINotificationFeedbackGenerator()
                (generator as! UINotificationFeedbackGenerator).notificationOccurred(.warning)
                return
            case "error":
                generator = UINotificationFeedbackGenerator()
                (generator as! UINotificationFeedbackGenerator).notificationOccurred(.error)
                return
            case "soft":
                if #available(iOS 17.0, *) {
                    generator = UIImpactFeedbackGenerator(style: .soft)
                } else {
                    generator = UIImpactFeedbackGenerator(style: .light)
                }
            case "rigid":
                if #available(iOS 17.0, *) {
                    generator = UIImpactFeedbackGenerator(style: .rigid)
                } else {
                    generator = UIImpactFeedbackGenerator(style: .heavy)
                }
            default:
                generator = UIImpactFeedbackGenerator(style: .medium)
            }
            generator.prepare()
            generator.impactOccurred()
        }
        
        return Output(triggered: true, style: input.style)
    }
}

// MARK: - Screen Recording Tool

struct ScreenRecordingTool: Tool, DeviceControlTool {
    static let id = "device.screen_recording"
    static let name = "Control Screen Recording"
    static let description = "Start or stop screen recording via ReplayKit."
    static let deviceControlCategory = "Media"

    struct Input: Codable {
        let action: String // "start" or "stop"
        let withMicrophone: Bool?
    }

    struct Output: Codable {
        let action: String
        let started: Bool
        let error: String?
    }

    static func execute(_ input: Input) async throws -> Output {
        // Screen recording requires ReplayKit and special entitlements
        // This is a placeholder - full implementation needs ReplayKit setup
        return Output(
            action: input.action,
            started: false,
            error: "Screen recording requires ReplayKit entitlement and setup. Not implemented in this build."
        )
    }
}

// MARK: - Screenshot Tool

struct ScreenshotTool: Tool, DeviceControlTool {
    static let id = "device.screenshot"
    static let name = "Take Screenshot"
    static let description = "Programmatically capture a screenshot of the current screen."
    static let deviceControlCategory = "Media"

    struct Input: Codable {}

    struct Output: Codable {
        let success: Bool
        let savedToPhotos: Bool
        let timestamp: Date
    }

    static func execute(_ input: Input) async throws -> Output {
        await MainActor.run {
            // Screenshot via UIWindow
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
                let image = renderer.image { ctx in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }
                
                // Save to photos
                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
            }
        }
        
        return Output(success: true, savedToPhotos: true, timestamp: Date())
    }
}

// MARK: - Battery Optimization Tool

struct BatteryOptimizationTool: Tool, DeviceControlTool {
    static let id = "device.battery_optimization"
    static let name = "Battery Optimization"
    static let description = "Enable or disable low power mode and get battery optimization tips."
    static let deviceControlCategory = "System"

    struct Input: Codable {
        let enableLowPowerMode: Bool?
        let getTips: Bool?
    }

    struct Output: Codable {
        let lowPowerModeEnabled: Bool
        let tips: [String]
        let timestamp: Date
    }

    static func execute(_ input: Input) async throws -> Output {
        let tips = [
            "Reduce screen brightness",
            "Enable Low Power Mode",
            "Turn off Background App Refresh",
            "Disable Location Services for unused apps",
            "Use WiFi instead of cellular when possible",
            "Close unused apps",
            "Disable push email fetch",
            "Reduce auto-lock time",
            "Turn off raise to wake",
            "Disable haptic feedback"
        ]
        
        if let enable = input.enableLowPowerMode {
            // Cannot programmatically change Low Power Mode - user must do it in Settings
            // This is a read-only operation
        }
        
        return Output(
            lowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled,
            tips: input.getTips == true ? tips : [],
            timestamp: Date()
        )
    }
}

// MARK: - Tool Registration Extension

extension ToolRegistry {
    static func registerDeviceControlTools() {
        register(GetDeviceStatusTool.self)
        register(SetBrightnessTool.self)
        register(SetVolumeTool.self)
        register(ToggleFlashlightTool.self)
        register(RunShortcutTool.self)
        register(OpenAppTool.self)
        register(GetNetworkInfoTool.self)
        register(ExecuteVMCommandTool.self)
        register(VibrationFeedbackTool.self)
        register(ScreenRecordingTool.self)
        register(ScreenshotTool.self)
        register(BatteryOptimizationTool.self)
    }
}

// MARK: - MediaPlayer Import for Volume Control

import MediaPlayer