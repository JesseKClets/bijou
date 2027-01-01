import SwiftUI

struct LicensesScreen: View {
    private struct Entry: Identifiable {
        let title: String
        let source: String
        let files: [String]
        var id: String { title }

        var paragraphs: [String] {
            files.flatMap { file -> [String] in
                guard let url = Bundle.main.url(forResource: file, withExtension: "txt", subdirectory: "Licenses"),
                    let text = try? String(contentsOf: url, encoding: .utf8)
                else { return ["\(file).txt is missing from this build."] }
                return text.components(separatedBy: "\n\n")
            }
        }
    }

    private let entries = [
        Entry(title: "This app, GPL-3.0", source: "github.com/JesseKClets/bijou", files: ["GPL-3.0"]),
        Entry(
            title: "AetherEngine 8.1.0, LGPL-3.0 with app store exception",
            source: "github.com/superuser404notfound/AetherEngine/tree/8.1.0", files: ["AetherEngine", "GPL-3.0"]),
        Entry(
            title: "FFmpeg n9.1, LGPL-2.1 or later",
            source: "github.com/superuser404notfound/FFmpegBuild/tree/4.5.0", files: ["FFmpeg"]),
        Entry(
            title: "libzvbi, LGPL-2.0 or later and MIT",
            source: "github.com/superuser404notfound/FFmpegBuild/tree/4.5.0", files: ["libzvbi-ure", "FFmpeg"]),
        Entry(title: "dav1d, BSD-2-Clause", source: "code.videolan.org/videolan/dav1d", files: ["dav1d"]),
        Entry(title: "zimg, WTFPL", source: "github.com/sekrit-twc/zimg", files: ["zimg"]),
        Entry(title: "libdovi, MIT", source: "github.com/quietvoid/dovi_tool", files: ["libdovi"]),
        Entry(title: "Anime4K, MIT", source: "github.com/bloc97/Anime4K", files: ["Anime4K"]),
    ]

    var body: some View {
        NavigationStack {
            List(entries) { entry in
                NavigationLink {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            Text(entry.title).font(.headline)
                            Text("Source: \(entry.source)")
                            // Focusable pieces, because the remote can only scroll to something focusable.
                            ForEach(Array(entry.paragraphs.enumerated()), id: \.offset) { _, text in
                                Text(text).font(.system(size: 22, design: .monospaced)).focusable()
                            }
                        }
                    }
                } label: {
                    Text(entry.title)
                }
            }
            .navigationTitle("Licenses")
        }
    }
}
