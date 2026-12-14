// Registers an input method bundle with macOS and lists its modes, to check that macOS accepts
// the bundle (Info.plist keys, bundle ID, mode IDs). Used by CI; safe to run locally.
//
//   swift scripts/check-input-method.swift ~/Library/Input\ Methods/ViralmarkInput.app
import Carbon
import Foundation

guard CommandLine.arguments.count == 2 else {
    print("usage: swift scripts/check-input-method.swift <path to ViralmarkInput.app>")
    exit(64)
}
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let status = TISRegisterInputSource(url as CFURL)
print("TISRegisterInputSource: \(status)")

let filter = [kTISPropertyBundleID as String: "dev.satheez.inputmethod.Viralmark"] as CFDictionary
let sources = (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]) ?? []
func property(_ source: TISInputSource, _ key: CFString) -> String {
    guard let raw = TISGetInputSourceProperty(source, key) else { return "-" }
    return "\(Unmanaged<AnyObject>.fromOpaque(raw).takeUnretainedValue())"
}
for source in sources {
    print("•", property(source, kTISPropertyInputSourceID), "|", property(source, kTISPropertyLocalizedName),
          "| category", property(source, kTISPropertyInputSourceCategory))
}
let modes = sources.map { property($0, kTISPropertyInputSourceID) }
let expected = ["dev.satheez.inputmethod.Viralmark.English", "dev.satheez.inputmethod.Viralmark.Tamil"]
let missing = expected.filter { !modes.contains($0) }
if missing.isEmpty {
    print("✓ macOS knows both modes")
} else {
    print("✗ missing: \(missing)")
    exit(1)
}
