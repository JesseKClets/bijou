import BijouCore
import BijouPlayer
import SwiftUI

/// Which version this is, in the player under Version. Never the link.
struct VersionInfo: View {
    @ObservedObject var player: Player
    let video: Video
    @State private var details: TitleDetails?

    var body: some View {
        HStack(alignment: .top, spacing: 32) {
            WebImage(url: video.playable?.title.poster ?? details?.poster) { Rectangle().fill(.quaternary) }
                .frame(width: 200, height: 300)
                .clipShape(.rect(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(video.name).font(.headline).lineLimit(1)
                if let description = details?.description { Text(description).font(.caption).lineLimit(2) }
                if let film = details?.facts, !film.isEmpty {
                    Text(film.joined(separator: "  ·  ")).font(.caption).lineLimit(1)
                }
                // The length and the picture can be known a little later, and the player does not say when.
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(facts.joined(separator: "  ·  ")).font(.caption).bold().lineLimit(1)
                }
                if !sounds.isEmpty { Text("Audio: " + sounds.joined(separator: ", ")).font(.caption).lineLimit(1) }
                // The name as the add-on writes it.
                Text(lines.joined(separator: "\n")).font(.caption2).foregroundStyle(.secondary).lineLimit(5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(24)
        .accessibilityElement(children: .combine)
        .task {
            // Every time the tab opens, but what is there already stays.
            guard details == nil, let playable = video.playable else { return }
            details = try? await Fetch.details(playable.kind, playable.title.id, from: video.catalogs)
        }
    }

    private var facts: [String] {
        let size = video.size
        return [size.flatMap(PictureFormat.bytes)].compactMap { $0 }
            + player.pictureFacts
            + [player.sound, size.flatMap { PictureFormat.speed(size: $0, length: player.duration) }].compactMap { $0 }
    }

    private var sounds: [String] { MediaTrack.named(player.tracks.sounds).map(\.name) }

    private var lines: [String] {
        var lines: [String] = []
        for line in video.about.flatMap({ $0.split(whereSeparator: \.isNewline) }).map(String.init)
        where !lines.contains(line) { lines.append(line) }
        return lines
    }
}
