import Foundation

/// An add-on the user has added.
public struct Addon: Sendable, Equatable, Codable, Identifiable {
    public let address: AddonAddress
    public let name: String
    public var id: AddonAddress { address }

    public init(address: AddonAddress, name: String) {
        self.address = address
        self.name = name
    }
}

/// The user's add-ons, in the order they were added.
public struct AddonList: Sendable, Equatable {
    public private(set) var addons: [Addon] = []

    public init() {}

    /// Reads what `json` wrote. An add-on that cannot be read is left out.
    public init(json: Data) throws {
        addons = try JSONDecoder().decode(LenientList<Addon>.self, from: json).items
    }

    public func json() throws -> Data { try JSONEncoder().encode(addons) }

    /// Adding the same link again only refreshes its name.
    public mutating func add(_ addon: Addon) {
        if let index = addons.firstIndex(where: { $0.id == addon.id }) {
            addons[index] = addon
        } else {
            addons.append(addon)
        }
    }

    public mutating func remove(_ id: Addon.ID) { addons.removeAll { $0.id == id } }
}
