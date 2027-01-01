/// What the sound in a file is called, such as "Dolby 5.1".
public enum SoundFormat {
    /// `codec` is FFmpeg's name for it.
    public static func label(codec: String, channels: Int) -> String {
        let speakers =
            switch channels {
            case 1: "Mono"
            case 2: "Stereo"
            case 6: "5.1"
            case 7: "6.1"
            case 8: "7.1"
            default: channels > 0 ? "\(channels) channels" : ""
            }
        let maker: String? =
            switch codec.lowercased() {
            case "ac3", "eac3": "Dolby"
            case "truehd", "mlp": "Dolby TrueHD"
            case "dts", "dca": "DTS"
            case "aac": "AAC"
            case "flac": "FLAC"
            case "opus": "Opus"
            case "mp3", "mp3float": "MP3"
            case let other where other.hasPrefix("pcm"): "PCM"
            default: nil
            }
        return [maker, speakers].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
