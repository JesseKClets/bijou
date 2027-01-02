/// What the sound in a file is called, such as "Dolby Digital 5.1". Only names that people know from their receiver.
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
            case "ac3": "Dolby Digital"
            case "eac3": "Dolby Digital Plus"
            case "truehd", "mlp": "TrueHD"
            case "dts", "dca": "DTS"
            case "aac": "AAC"
            case "flac": "FLAC"
            default: nil
            }
        return [maker, speakers].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
