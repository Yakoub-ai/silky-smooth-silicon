import SilkyCore
import SwiftUI

@main
enum Main {
    static func main() {
        // Used by the installer and uninstaller; these never open the app.
        let arguments = CommandLine.arguments
        for (flag, enabled) in [("--register-login-item", true), ("--unregister-login-item", false)] where arguments.contains(flag) {
            do {
                try LaunchAtLogin.setEnabled(enabled)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
                exit(1)
            }
        }
        #if DEBUG
        if let index = arguments.firstIndex(of: "--render"), arguments.count > index + 1 {
            MainActor.assumeIsolated { Previews.render(to: arguments[index + 1]) }
        }
        #endif
        SilkySmoothSiliconApp.main()
    }
}

struct SilkySmoothSiliconApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(model: model)
        } label: {
            Image(systemName: model.liveMode.symbol)
                .accessibilityLabel("Silky Smooth Silicon, \(model.title(of: model.liveMode)) mode")
        }
        .menuBarExtraStyle(.window)

        Window("Silky Smooth Silicon", id: "main") {
            MainView(model: model)
        }
        .defaultSize(width: 760, height: 560)
        .windowResizability(.contentMinSize)
    }
}
