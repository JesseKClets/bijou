import Foundation

extension SubtitleFile {
    /// - Parameter files: In one language, the best first.
    public static func named(_ files: [SubtitleFile]) -> [Named<SubtitleFile>] {
        Named.list(
            files.enumerated().map { ($1, $1.release.flatMap(shortName) ?? "Subtitles \($0 + 1)") })
    }

    /// "Home.Alone.1990.720p.BluRay-ABC.srt" is "720p BluRay-ABC". Everyone knows which film is on.
    private static func shortName(_ release: String) -> String? {
        let words = release.replacing(#/\.(srt|sub|ass|ssa|vtt|txt)\s*$/#.ignoresCase(), with: "")
            .split { $0 == "." || $0 == "_" || $0.isWhitespace }.map(String.init)
        let start = words.lastIndex {
            $0.lowercased().wholeMatch(of: #/[(\[]?(?:19|20)\d\d[)\]]?|s\d+e\d+|\d{1,2}x\d\d/#) != nil
        }
        let rest =
            start.map { words[($0 + 1)...] }.flatMap {
                $0.contains { $0.count > 2 && !$0.lowercased().hasPrefix("cd") } ? $0 : nil
            } ?? words[...]
        let name = rest.joined(separator: " ")
        guard name.count > MediaTrack.room else { return name.isEmpty ? nil : name }
        // Who made it is at the end, and that is what tells two files apart.
        return name.prefix(MediaTrack.room - 15) + "…" + name.suffix(14)
    }
}
