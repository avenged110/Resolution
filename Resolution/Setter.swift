// MARK: – Setter.swift
// Copyright © 2025 avenged110.
// SPDX-License-Identifier: GPL-3.0-only
// Applies a display mode, so that it stays after the app quits.

import CoreGraphics
import Foundation

enum SetterError: Error, LocalizedError {
    case noMatchingMode
    case failedToSetMode(CGError)

    var errorDescription: String? {
        switch self {
        case .noMatchingMode:
            "The requested display mode is no longer available"
        case .failedToSetMode(let error):
            "CoreGraphics failed to set the display mode (CGError \(error.rawValue))"
        }
    }
}

@MainActor
enum Setter: Loggable {
    nonisolated static let logTag = "[Setter]"

    /// Applies `mode` to `displayID`. The live CGDisplayMode is looked up again, so a
    /// display that has since been unplugged or re-enumerated fails with `.noMatchingMode`.
    ///
    /// Not `CGDisplaySetDisplayMode`: it configures for this app only, and macOS puts the
    /// display back in its earlier mode as soon as the app quits. `.permanently` keeps the
    /// mode. Part of what that saves is the user's own record of display settings
    /// (com.apple.windowserver.displays), which this process writes itself; the sandbox
    /// allows it only because of the exception in Resolution.entitlements.
    ///
    /// A mode that macOS calls unusable is kept only until the next login: should it leave
    /// the screen black, restarting the Mac brings the picture back.
    ///
    /// Synchronous: once it returns, CoreGraphics reports the new mode as the current one.
    static func apply(_ mode: DisplayMode, to displayID: CGDirectDisplayID) throws {
        guard let cgMode = Enumerator.cgDisplayMode(matching: mode, on: displayID)
        else { throw SetterError.noMatchingMode }

        var configuration: CGDisplayConfigRef?
        try check(unsafe CGBeginDisplayConfiguration(&configuration))
        do {
            try check(unsafe CGConfigureDisplayWithDisplayMode(configuration, displayID, cgMode, nil))
        } catch {
            unsafe CGCancelDisplayConfiguration(configuration)
            throw error
        }
        try check(unsafe CGCompleteDisplayConfiguration(configuration,
                                                        mode.isUsableForDesktopGUI ? .permanently : .forSession))

        log("Display \(displayID) set to \(mode.title).")
    }

    private static func check(_ error: CGError) throws {
        guard error == .success else { throw SetterError.failedToSetMode(error) }
    }
}
