import Foundation

/// A user-defined group / tag for organizing marks.
struct MarkGroup: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var symbolName: String   // SF Symbol used in menu / preferences

    init(id: UUID = UUID(), name: String, symbolName: String = "folder.fill") {
        self.id = id
        self.name = name
        self.symbolName = symbolName
    }
}

/// Three-state filter for what marks are "visible" — replaces the previous
/// `activeGroupID: UUID?` representation which couldn't distinguish "all" from "ungrouped".
enum ActiveGroupFilter: Equatable, Hashable {
    case all
    case ungrouped
    case group(UUID)
}

extension ActiveGroupFilter: Codable {
    private enum Kind: String, Codable {
        case all, ungrouped, group
    }
    private enum CodingKeys: String, CodingKey {
        case kind, groupID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(Kind.self, forKey: .kind)
        switch kind {
        case .all:       self = .all
        case .ungrouped: self = .ungrouped
        case .group:
            let id = try c.decode(UUID.self, forKey: .groupID)
            self = .group(id)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .all:
            try c.encode(Kind.all, forKey: .kind)
        case .ungrouped:
            try c.encode(Kind.ungrouped, forKey: .kind)
        case .group(let id):
            try c.encode(Kind.group, forKey: .kind)
            try c.encode(id, forKey: .groupID)
        }
    }
}
