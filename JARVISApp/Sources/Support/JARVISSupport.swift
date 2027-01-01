import Foundation
#if canImport(UIKit)
import UIKit
#endif

// MARK: - ProcessInfo Helpers

extension ProcessInfo {
    /// Estimated memory currently available to the app in bytes.
    /// Uses the jetsam-aware `os_proc_available_memory()` when available,
    /// falling back to half of the physical memory.
    var physicalMemoryAvailable: UInt64 {
        #if os(iOS) || os(visionOS)
        let available = os_proc_available_memory()
        if available > 0 {
            return UInt64(available)
        }
        #endif
        return physicalMemory / 2
    }

    /// Whether the process is running in the iOS Simulator.
    var isSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }
}

// MARK: - String Helpers

extension String {
    /// Returns the string trimmed of leading/trailing characters in the given set.
    func truncatingCharacters(in set: CharacterSet) -> String {
        trimmingCharacters(in: set).trimmingCharacters(in: .newlines)
    }
}
