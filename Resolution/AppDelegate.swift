// MARK: – AppDelegate.swift
// Copyright © 2025 avenged110.
// SPDX-License-Identifier: GPL-3.0-only
// Entry point (@main) and AppDelegate for a menu-bar-only accessory app:
// bootstraps logging, the display store, the status menu and the watcher, and runs the
// controlled shutdown.

import Cocoa

// Plain AppKit entry point, as in Toggler. A SwiftUI `App` needs at least one Scene, and
// an empty WindowGroup is not free: closing its window at launch only works once, because
// SwiftUI re-creates the 0×0 window on every reopen event (launching the app again while
// it is running, e.g. from Xcode, Finder or the Dock), and Mission Control then lists
// that invisible window under "Resolution". With no Scene there is nothing to re-create.
@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, Loggable {
    nonisolated static let logTag = "[AppDelegate]"

    // MARK: - Entry point

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    let store = DisplayStore()

    private var menuController: ResolutionMenu?
    private var watcher: Watcher?

    private let quit = QuitSequence()

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        // prepareLogDirectory() reads Preferences.loggingEnabled, so the defaults and the
        // logger must be in place first.
        Preferences.ensureDefaultsRegistered()
        Logger.bootstrap(.init(fileName: "Resolution.log",
                               destination: .containerLibraryLogs,
                               isEnabled: { Preferences.loggingEnabled }))
        Logger.prepareLogDirectory()
        log("Resolution application \(Bundle.main.versionAndBuild) launched.")

        // Enumerate before installing, so the first menu open already has every display.
        store.refresh()
        let menuController = ResolutionMenu(store: store)
        menuController.install()
        self.menuController = menuController

        let watcher = Watcher { [weak self] in self?.store.refresh() }
        watcher.start()
        self.watcher = watcher
    }

    // Waits for the logger's final flush, which makes the termination lines, the most valuable
    // ones for a hang on quitting, durable; but not for long, as a menu-bar app that refuses to
    // quit has no UI to say why.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        quit.begin(work: { [self] in
            log("applicationShouldTerminate: Beginning controlled shutdown.")
            performTeardown()
            log("Resolution application \(Bundle.main.versionAndBuild) terminating.")
        })
    }

    // Safety net for termination paths that bypass applicationShouldTerminate.
    func applicationWillTerminate(_ notification: Notification) {
        performTeardown()
    }

    // Idempotent. The watcher is stopped explicitly because its C callback reaches it
    // through a static reference; that must be cleared before the last reference drops.
    private func performTeardown() {
        watcher?.stop()
        watcher = nil

        menuController?.prepareForTerminationSynchronously()
        menuController = nil
    }

    // MARK: – External helper

    // Target of the "About Resolution" item in the temporary main menu WindowKit installs
    // while the Settings window is open.
    @objc func showAboutPanel(_ sender: Any?) {
        AboutPanel.show()
    }
}
