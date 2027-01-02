import AetherEngine
import PlayerRules
import SwiftUI

/// Only the picture.
public struct PlayerSurface: View {
    @ObservedObject private var player: Player

    public init(player: Player) { self.player = player }

    public var body: some View { AetherPlayerSurface(engine: player.engine) }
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
