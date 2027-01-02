import BijouCore
import SwiftUI
import UIKit

/// Our two buttons in the bar of Apple's player. Apple's own sound button, for dialogue and loud sounds, stays.
@MainActor
enum TrackMenus {
    static func items(_ tracks: Tracks, shift: SubtitleShift, player: Player) -> [UIMenuElement] {
        [subtitles(tracks, shift: shift, player: player), audio(tracks, player: player)].compactMap { $0 }
    }

    private static func subtitles(_ tracks: Tracks, shift: SubtitleShift, player: Player) -> UIMenu {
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
        // Always there, so nobody has to wonder where the button went.
        let none = UIAction(title: "None Found", attributes: .disabled) { _ in }
        return UIMenu(
            title: "Subtitles", image: UIImage(systemName: "captions.bubble"),
            children: (tracks.hasSubtitles ? [action("Off", .off)] : [none])
                + MediaTrack.named(tracks.subtitles).map { action($0.name, .track($0.item.id)) } + files
                + (tracks.subtitle == .off ? [] : [timing(shift, player: player)]))
    }

    private static func timing(_ shift: SubtitleShift, player: Player) -> UIMenu {
        func action(_ title: String, _ new: SubtitleShift) -> UIAction {
            UIAction(title: title) { [weak player] _ in player?.shift = new }
        }
        return UIMenu(
            title: shift.name.map { "Timing: \($0)" } ?? "Timing",
            children: [action("Half a Second Later", shift.later), action("Half a Second Earlier", shift.earlier)]
                + (shift == .none ? [] : [action("As in the File", .none)]))
    }

    /// Not a waveform, because Apple's own button has that one.
    private static func audio(_ tracks: Tracks, player: Player) -> UIMenu? {
        guard !tracks.sounds.isEmpty else { return nil }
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
    let video: Video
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
            // For the sound test of our own player.
            Section("Sound Details") {
                Button {
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(player.facts()) { Text("\($0.name): \($0.value)").font(.caption) }
                    }
                }
            }
            if !video.about.isEmpty {
                // A button, because a list only scrolls to what can have the focus.
                Section("Version") {
                    Button {
                        dismiss()
                    } label: {
                        VersionInfo(player: player, video: video)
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
