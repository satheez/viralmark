import Cocoa
import InputMethodKit
import ViralmarkCore

// The input method runs as a background app that macOS starts when Viralmark is chosen in the
// keyboard menu. IMKServer connects it to the apps you type in; for each text field macOS asks
// for a ViralmarkInputController (named in Info.plist).

let connectionName = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String
    ?? "\(ViralmarkPaths.inputMethodBundleID)_Connection"

guard let server = IMKServer(name: connectionName, bundleIdentifier: Bundle.main.bundleIdentifier) else {
    NSLog("Viralmark: could not start the input method server")
    exit(1)
}
InputMethodServer.shared = server

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
Engines.shared.startWatchingSettings()
DispatchQueue.main.async {
    // Load both languages once the server is up, so the first keystroke is fast.
    _ = Engines.shared.predictor(for: .english)
    _ = Engines.shared.predictor(for: .tamil)
}
app.run()

/// Keeps the server alive for the life of the process.
enum InputMethodServer {
    static var shared: IMKServer?
}
