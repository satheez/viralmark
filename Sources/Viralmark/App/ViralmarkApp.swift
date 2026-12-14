import AppKit
import SwiftUI

@main
enum Entry {
    @MainActor
    static func main() {
        ViralmarkApp.main()
    }
}

@MainActor
struct ViralmarkApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Viralmark", id: "main") {
            MainView()
        }
        .defaultSize(width: 860, height: 620)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .toolbar) { SectionCommands() }
        }
    }
}

/// ⌘1 to ⌘4 switch between the sections.
@MainActor
private struct SectionCommands: View {
    var body: some View {
        ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
            Button(section.title) { AppModel.shared.section = section }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
        }
        Divider()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
