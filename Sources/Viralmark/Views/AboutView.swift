import AppKit
import SwiftUI

struct AboutView: View {
    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Viralmark").font(.largeTitle.bold())
                        Text("Version \(version). விரல் means finger.").foregroundStyle(.secondary)
                    }
                }
                Card {
                    Text("Free and open source").font(.title3.bold())
                    Text("Made by Satheez. MIT licence. Source code, issues and new versions on GitHub.")
                    Link("github.com/satheez/viralmark", destination: URL(string: "https://github.com/satheez/viralmark")!)
                }
                Card {
                    Text("Word data").font(.title3.bold())
                    Text("Word frequencies from wordfreq by Robyn Speer (CC BY-SA 4.0), which draws on Wikipedia, "
                         + "OpenSubtitles, Google Books Ngrams, SUBTLEX and other sources. English spellings checked "
                         + "against the SCOWL en_US word list. Next-word data counted from Wikipedia (CC BY-SA 4.0) "
                         + "and OpenSubtitles. See THIRD_PARTY_NOTICES.md for details.")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
        }
    }
}
