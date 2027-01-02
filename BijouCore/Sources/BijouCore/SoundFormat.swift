/// What the sound in a file is called, such as "Dolby 5.1". Only names that people know from their receiver.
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
            default: nil
            }
        return [maker, speakers].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
