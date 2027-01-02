import PlayerRules
import UIKit

/// What the two buttons of the player open.
@MainActor
enum TrackMenus {
    static func subtitles(_ tracks: Tracks, shift: SubtitleShift, player: Player) -> UIMenu {
        func action(_ title: String, _ subtitle: Tracks.Subtitle) -> UIAction {
            UIAction(title: title, state: tracks.subtitle == subtitle ? .on : .off) { [weak player] _ in
                player?.choose(subtitle)
            }
        }
        let files = tracks.files.map { group in
            UIMenu(
                title: group.language.name,
                children: group.files.map { action($0.name, .file($0)) })
        }
        // Always there, so nobody has to wonder where the button went.
        let none = UIAction(title: "None Found", attributes: .disabled) { _ in }
        return UIMenu(
            title: "Subtitles",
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

    /// Nothing if there is no choice.
    static func audio(_ tracks: Tracks, player: Player) -> UIMenu? {
        guard tracks.sounds.count > 1 else { return nil }
        return UIMenu(
            title: "Audio",
            children: MediaTrack.named(tracks.sounds).map { sound in
                UIAction(title: sound.name, state: tracks.sound == sound.item.id ? .on : .off) { [weak player] _ in
                    player?.choose(sound: sound.item)
                }
            })
    }
}
