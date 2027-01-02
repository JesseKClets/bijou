import BijouCore
import SwiftUI
import UIKit

/// The buttons for subtitles and sound in the bar of Apple's player.
@MainActor
enum TrackMenus {
    static func items(_ tracks: Tracks, player: Player) -> [UIMenuElement] {
        var menus: [UIMenu] = []
        if tracks.hasSubtitles {
            func action(_ title: String, _ subtitle: Tracks.Subtitle) -> UIAction {
                UIAction(title: title, state: tracks.subtitle == subtitle ? .on : .off) { [weak player] _ in
                    player?.choose(subtitle)
                }
            }
            let files = tracks.groups.map { group in
                UIMenu(
                    title: group.language.name,
                    children: group.files.enumerated().map { action($1.name(number: $0 + 1), .file($1)) })
            }
            menus.append(
                UIMenu(
                    title: "Subtitles", image: UIImage(systemName: "captions.bubble"),
                    children: [action("Off", .off)] + tracks.subtitles.map { action($0.label, .track($0.id)) } + files))
        }
        if tracks.sounds.count > 1 {
            menus.append(
                UIMenu(
                    title: "Audio", image: UIImage(systemName: "waveform"),
                    children: tracks.sounds.map { track in
                        UIAction(title: track.label, state: tracks.sound == track.id ? .on : .off) { [weak player] _ in
                            player?.choose(sound: track)
                        }
                    }))
        }
        return menus
    }
}

/// The same choices as a list, for our own player view.
struct TrackList: View {
    @ObservedObject var player: Player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let tracks = player.tracks
        List {
            if tracks.sounds.count > 1 {
                Section("Audio") {
                    ForEach(tracks.sounds) { track in
                        row(track.label, isOn: tracks.sound == track.id) { player.choose(sound: track) }
                    }
                }
            }
            Section("Subtitles") {
                row("Off", isOn: tracks.subtitle == .off) { player.choose(.off) }
                ForEach(tracks.subtitles) { track in
                    row(track.label, isOn: tracks.subtitle == .track(track.id)) { player.choose(.track(track.id)) }
                }
            }
            ForEach(tracks.groups) { group in
                Section(group.language.name) {
                    ForEach(Array(group.files.enumerated()), id: \.element.id) { index, file in
                        row(file.name(number: index + 1), isOn: tracks.subtitle == .file(file)) {
                            player.choose(.file(file))
                        }
                    }
                }
            }
        }
        .saysReady("tracks", !tracks.groups.isEmpty)
    }

    private func row(_ title: String, isOn: Bool, pick: @escaping () -> Void) -> some View {
        Button {
            pick()
            dismiss()
        } label: {
            HStack {
                Text(title).lineLimit(1)
                Spacer()
                if isOn { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension SubtitleFile {
    fileprivate func name(number: Int) -> String { release ?? "Subtitles \(number)" }
}
