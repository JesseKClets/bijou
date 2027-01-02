// The names of languages and tracks are the same everywhere in Bijou.
@_exported import PlayerRules

/// The thinking part of Bijou. It never opens a connection, reads a clock or writes a file:
/// the app asks, the core answers with what to do or show. It builds on Linux, so no Apple-only frameworks.
public enum BijouCore {
    /// Version of this package. The app has its own, in `project.yml`.
    public static let version = "0.0.1"
}
