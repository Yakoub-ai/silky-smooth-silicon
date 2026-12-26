#if DEBUG
import AppKit
import SilkyCore
import SwiftUI

/// Draws every screen to PNG files: SilkySmoothSilicon --render <folder>
@MainActor
enum Previews {
    static func render(to folder: String) -> Never {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let model = AppModel(live: false)
        Task { @MainActor in
            await model.loadCapabilities()
            let pmset = await Command.run("/usr/bin/pmset", ["-g", "custom"])
            model.profiles = PowerProfiles(pmset.output)
            await model.scan()
            await model.loadApps()
            await model.loadInstalledApps()
            await model.loadTuneUp()
            await model.loadFolders()
            await model.loadReport()
            for dark in [false, true] {
                await save(MenuBarView(model: model), nil, "\(folder)/menu-\(dark ? "dark" : "light").png", dark)
            }
            for pane in Pane.allCases {
                model.pane = pane
                await save(PaneContent(model: model).frame(minWidth: 590, minHeight: 620), NSSize(width: 590, height: 620), "\(folder)/\(pane).png", false)
            }
            exit(0)
        }
        NSApp.run()
        exit(0)
    }

    private static func save(_ view: some View, _ size: NSSize?, _ path: String, _ dark: Bool) async {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.setContentSize(size ?? host.fittingSize)
        try? await Task.sleep(for: .milliseconds(700))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
#endif
