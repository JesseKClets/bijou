import BijouCore
import Testing

@Test func versionHasThreeNumericParts() {
    let parts = BijouCore.version.split(separator: ".").map { Int($0) }
    #expect(parts.count == 3)
    #expect(!parts.contains(nil))
}
