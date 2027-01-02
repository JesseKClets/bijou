import AetherEngine
import BijouCore
import Combine
import Foundation

/// The sound and subtitles of a video, and which are on.
struct Tracks: Equatable {
    enum Subtitle: Hashable {
        case off
        case track(MediaTrack.ID)
        case file(SubtitleFile)
    }

    var sounds: [MediaTrack] = []
    var sound: MediaTrack.ID?
    /// In the video itself.
    var subtitles: [MediaTrack] = []
    /// From add-ons.
    var groups: [SubtitleGroup] = []
    var subtitle = Subtitle.off

    var hasSubtitles: Bool { !subtitles.isEmpty || !groups.isEmpty }
}

extension MediaTrack {
    init(sound track: TrackInfo) {
        self.init(
            id: track.id, language: Language(track.language), title: track.name,
            sound: SoundFormat.label(codec: track.codec, channels: track.channels), isCommentary: track.isCommentary,
            isDefault: track.isDefault)
    }

    init(subtitle track: TrackInfo) {
        self.init(
            id: track.id, language: Language(track.language), title: track.name, isForced: track.isForced,
            isHearingImpaired: track.isHearingImpaired, isCommentary: track.isCommentary)
    }
}
