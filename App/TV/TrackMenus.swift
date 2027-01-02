import BijouCore
import SwiftUI
import UIKit

/// Our button in the bar of Apple's player. The sound tracks are in Apple's own sound button.
@MainActor
enum TrackMenus {
    static func items(_ tracks: Tracks, player: Player) -> [UIMenuElement] {
        var choices: [UIMenuElement] = []
        if tracks.hasSubtitles {
            func action(_ title: String, _ subtitle: Tracks.Subtitle) -> UIAction {
                UIAction(title: title, state: tracks.subtitle == subtitle ? .on : .off) { [weak player] _ in
                    player?.choose(subtitle)
                }
            }
            choices.append(action("Off", .off))
            choices += MediaTrack.named(tracks.subtitles).map { action($0.name, .track($0.item.id)) }
            choices += tracks.groups.map { group in
                UIMenu(
                    title: group.language.name,
                    children: SubtitleFile.named(group.files).map { action($0.name, .file($0.item)) })
            }
        }
        if !Player.usesAppleSoundMenu, tracks.sounds.count > 1 {
            let sounds = MediaTrack.named(tracks.sounds)
            let current = sounds.first { $0.item.id == tracks.sound }?.name
            choices.append(
                UIMenu(
                    title: current.map { "Audio: \($0)" } ?? "Audio",
                    children: sounds.map { sound in
                        UIAction(title: sound.name, state: tracks.sound == sound.item.id ? .on : .off) {
                            [weak player] _ in player?.choose(sound: sound.item)
                        }
                    }))
        }
        guard !choices.isEmpty else { return [] }
        return [
            UIMenu(
                title: Player.usesAppleSoundMenu ? "Subtitles" : "Subtitles and Audio",
                image: UIImage(systemName: "captions.bubble"), children: choices)
        ]
    }
}

/// The same choices as a list, for our own player view.
struct TrackList: View {
    @ObservedObject var player: Player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let tracks = player.tracks
        List {
            Section("Subtitles") {
                row("Off", isOn: tracks.subtitle == .off) { player.choose(.off) }
                ForEach(MediaTrack.named(tracks.subtitles), id: \.item.id) { track in
                    row(track.name, isOn: tracks.subtitle == .track(track.item.id)) {
                        player.choose(.track(track.item.id))
                    }
                }
            }
            ForEach(tracks.groups) { group in
                Section(group.language.name) {
                    ForEach(SubtitleFile.named(group.files), id: \.item.id) { file in
                        row(file.name, isOn: tracks.subtitle == .file(file.item)) { player.choose(.file(file.item)) }
                    }
                }
            }
            if tracks.sounds.count > 1 {
                Section("Audio") {
                    ForEach(MediaTrack.named(tracks.sounds), id: \.item.id) { track in
                        row(track.name, isOn: tracks.sound == track.item.id) { player.choose(sound: track.item) }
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
