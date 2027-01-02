import Foundation

/// What the picture in a file is called, for one line with facts.
public enum PictureFormat {
    /// "4K", "1080p" and so on. Wide films have fewer lines, so the width counts too.
    public static func size(width: Int, height: Int) -> String? {
        guard width > 0, height > 0 else { return nil }
        if width >= 3200 || height >= 1800 { return "4K" }
        if width >= 1800 || height >= 1000 { return "1080p" }
        if width >= 1200 || height >= 700 { return "720p" }
        return "\(height)p"
    }

    /// `name` is FFmpeg's.
    public static func codec(_ name: String) -> String {
        switch name.lowercased() {
        case "hevc", "h265": "HEVC"
        case "h264": "H.264"
        case "mpeg2video": "MPEG-2"
        default: name.uppercased()
        }
    }

    /// Such as "23.976 fps".
    public static func frames(_ rate: Double) -> String? {
        guard rate.isFinite, rate > 1, rate < 1000 else { return nil }
        return number(rate, digits: 3) + " fps"
    }

    public static func bytes(_ count: Double) -> String? {
        guard count.isFinite, count > 0, count < 1e15 else { return nil }
        let gigabytes = count / 1_073_741_824
        return gigabytes >= 1
            ? number(gigabytes, digits: 1) + " GB" : number((count / 1_048_576).rounded(.up), digits: 0) + " MB"
    }

    /// How heavy the whole file is, such as "14.6 Mbps".
    /// - Parameters:
    ///   - size: In bytes.
    ///   - length: In seconds.
    public static func speed(size: Double, length: Double) -> String? {
        let bits = size * 8 / length / 1_000_000
        guard bits.isFinite, size > 0, length > 0, bits < 10_000 else { return nil }
        return number(bits, digits: 1) + " Mbps"
    }

    private static func number(_ value: Double, digits: Int) -> String {
        value.formatted(
            .number.precision(.fractionLength(0...digits)).grouping(.never).locale(Locale(identifier: "en_US")))
    }
}
