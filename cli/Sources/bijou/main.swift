import BijouCore
import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// Links can contain keys, so this only ever prints `hidden` addresses, and no error details.

func fetch(_ url: URL) async throws -> Data {
    let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10))
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    return data
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func showAddon(_ link: String) async {
    guard let address = try? AddonAddress(pasted: link) else { fail("That is not an add-on link.") }
    guard let data = try? await fetch(address.url) else { fail("No answer from \(address.hidden).") }
    guard let manifest = try? Manifest(json: data) else { fail("\(address.hidden) is not an add-on.") }
    print("\(manifest.name) at \(address.hidden)")
    print("Offers: \(manifest.summary.isEmpty ? "nothing Bijou uses" : manifest.summary)")
    if manifest.needsSetup { print("Must be set up on its website first.") }
    for row in CatalogRow.rows(of: manifest, at: address, for: .films)
        + CatalogRow.rows(
            of: manifest, at: address, for: .series)
    {
        let titles = (try? await fetch(row.url)).flatMap { try? Title.list(json: $0) } ?? []
        let names = titles.prefix(3).map(\.name).joined(separator: ", ")
        print("  \(row.title): \(titles.count) titles\(names.isEmpty ? "" : ", such as \(names)")")
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch (arguments.first, arguments.count) {
case ("--version", 1):
    print(BijouCore.version)
case ("addon", 1):
    print("Paste the link:")
    await showAddon(readLine() ?? "")
case ("addon", 2):
    await showAddon(arguments[1])
default:
    print(
        """
        Usage:
          bijou addon [link]   What an add-on offers. Without a link it asks, so the key stays out of your shell history.
          bijou --version
        """)
}
