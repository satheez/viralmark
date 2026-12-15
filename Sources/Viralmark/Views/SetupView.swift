import AppKit
import SwiftUI
import ViralmarkCore

struct SetupView: View {
    private var model: AppModel { .shared }
    @State private var confirmRemove = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(
                    title: "Suggestions and autocorrect on your Mac",
                    subtitle: "Viralmark brings the phone keyboard's word suggestions, next-word predictions and "
                        + "autocorrect to every Mac app, in English and in Tamil. Type Tamil the easy way: "
                        + "vanakkam becomes வணக்கம்.")
                install
                choose
                keys
                privacy
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
        }
    }

    // MARK: Step 1

    private var install: some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                StepNumber(number: 1, done: model.status.isInstalled && !model.status.needsUpdate)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Install Viralmark").font(.title3.bold())
                    if !model.status.isInstalled {
                        Text("One click adds Viralmark to your keyboard menu. No administrator password is needed, "
                             + "and nothing is sent anywhere.")
                            .fixedSize(horizontal: false, vertical: true)
                    } else if model.status.needsUpdate {
                        Label("A newer version is ready (installed \(model.status.installedVersion ?? "?"), "
                              + "new \(model.status.bundledVersion ?? "?")).", systemImage: "arrow.down.circle")
                    } else {
                        Label("Installed\(model.status.installedVersion.map { ", version \($0)" } ?? "").",
                              systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    HStack {
                        if !model.status.isInstalled || model.status.needsUpdate {
                            Button(model.status.isInstalled ? "Update Viralmark" : "Install Viralmark") { model.install() }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                        } else {
                            Button("Reinstall") { model.install() }
                            Button("Remove…", role: .destructive) { confirmRemove = true }
                        }
                    }
                }
            }
        }
        .confirmationDialog("Remove Viralmark?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { model.remove() }
        } message: {
            Text("Viralmark leaves the keyboard menu. Your settings and learned words are kept.")
        }
    }

    // MARK: Step 2

    private var choose: some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                StepNumber(number: 2, done: !model.status.enabled.isEmpty)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Choose your languages").font(.title3.bold())
                    Text("Each language is its own entry in the keyboard menu. Turn on the ones you type.")
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Language.allCases, id: \.self) { language in
                        Toggle(isOn: Binding(
                            get: { model.status.enabled.contains(language) },
                            set: { model.setEnabled(language, $0) })) {
                            Text(language == .english ? "Viralmark English" : "Viralmark தமிழ் (Tamil)")
                        }
                        .disabled(!model.status.isInstalled)
                    }
                    Text("Switch between them with the keyboard menu in the menu bar, or with Control-Space "
                         + "(set in System Settings → Keyboard → Keyboard Shortcuts → Input Sources).")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Keyboard Settings") { Installer.openKeyboardSettings() }
                }
            }
        }
    }

    // MARK: Keys

    private var keys: some View {
        Card {
            Text("While you type").font(.title3.bold())
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow { Key("Space"); Text("Types the highlighted suggestion (with autocorrect) and a space") }
                GridRow { Key("Tab"); Text("Takes the highlighted suggestion, or the grey word in the inline style") }
                GridRow { Key("Return"); Text("While typing a word, takes the highlighted suggestion only; press again to send or add a line") }
                GridRow { Key("← → ↑ ↓"); Text("While typing a word, moves the highlight to another suggestion") }
                GridRow { Key("⌃1 … ⌃5 or ⌥1 … ⌥5"); Text("Takes that suggestion from the bar (each one shows its number)") }
                GridRow { Key("Esc"); Text("Hides suggestions and keeps exactly what you typed") }
                GridRow { Key("⌃Z"); Text("Right after an autocorrect, puts back what you typed; while typing, keeps it as typed") }
                GridRow { Key("⌫"); Text("Right after an autocorrect, puts back what you typed") }
            }
        }
    }

    private var privacy: some View {
        Card {
            Label("Private by design", systemImage: "lock.shield").font(.title3.bold())
            Text("Everything happens on your Mac. Viralmark makes no network connections. The words it learns "
                 + "are kept in a small file on this Mac, and macOS never sends password fields to it.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
