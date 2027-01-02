import BijouCore
import SwiftUI
import UIKit

/// Our two buttons in the bar of Apple's player. Apple's own sound button, for dialogue and loud sounds, stays.
@MainActor
enum TrackMenus {
    static func items(_ tracks: Tracks, player: Player) -> [UIMenuElement] {
        [subtitles(tracks, player: player), audio(tracks, player: player)].compactMap { $0 }
    }

    private static func subtitles(_ tracks: Tracks, player: Player) -> UIMenu? {
        guard tracks.hasSubtitles else { return nil }
        func action(_ title: String, _ subtitle: Tracks.Subtitle) -> UIAction {
            UIAction(title: title, state: tracks.subtitle == subtitle ? .on : .off) { [weak player] _ in
                player?.choose(subtitle)
            }
        }
        let files = tracks.groups.map { group in
            UIMenu(
                title: group.language.name,
                children: SubtitleFile.named(group.files).map { action($0.name, .file($0.item)) })
        }
        return UIMenu(
            title: "Subtitles", image: UIImage(systemName: "captions.bubble"),
            children: [action("Off", .off)]
                + MediaTrack.named(tracks.subtitles).map { action($0.name, .track($0.item.id)) } + files
                + (tracks.subtitle == .off ? [] : [timing(player)]))
    }

    private static func timing(_ player: Player) -> UIMenu {
        // Made again every time it opens, so the title is always right.
        UIMenu(
            title: "Timing",
            children: [
                UIDeferredMenuElement.uncached { [weak player] done in
                    func action(_ title: String, _ change: @escaping @MainActor (SubtitleShift) -> SubtitleShift)
                        -> UIAction
                    {
                        UIAction(title: title) { _ in if let player { player.shift = change(player.shift) } }
                    }
                    let name = player?.shift.name
                    done([
                        UIMenu(
                            title: name.map { "Now \($0)" } ?? "", options: .displayInline,
                            children: [
                                action("Half a Second Later") { $0.later },
                                action("Half a Second Earlier") { $0.earlier },
                            ] + (name == nil ? [] : [action("As in the File") { _ in .none }]))
                    ])
                }
            ])
    }

    /// Not a waveform, because Apple's own button has that one.
    private static func audio(_ tracks: Tracks, player: Player) -> UIMenu? {
        guard tracks.sounds.count > 1 else { return nil }
        return UIMenu(
            title: "Audio", image: UIImage(systemName: "speaker.wave.2"),
            children: MediaTrack.named(tracks.sounds).map { sound in
                UIAction(title: sound.name, state: tracks.sound == sound.item.id ? .on : .off) { [weak player] _ in
                    player?.choose(sound: sound.item)
                }
            })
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
            if tracks.subtitle != .off {
                Section("Timing") {
                    Button("Half a Second Later") { player.shift = player.shift.later }
                    Button("Half a Second Earlier") { player.shift = player.shift.earlier }
                    if let name = player.shift.name {
                        Button("As in the File") { player.shift = .none }
                        Text("Now \(name)").foregroundStyle(.secondary)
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
