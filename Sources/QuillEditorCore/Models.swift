import Foundation

public struct Project: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var goal: Int
    public var color: String

    public init(id: UUID = UUID(), title: String, goal: Int = 0, color: String = "purple") {
        self.id = id
        self.title = title
        self.goal = goal
        self.color = color
    }
}

public struct WritingGroup: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var projectID: UUID
    public var parentID: UUID?
    public var title: String
    public var isExtra: Bool
    public var position: Int

    public init(id: UUID = UUID(), projectID: UUID, parentID: UUID? = nil, title: String, isExtra: Bool = false, position: Int = 0) {
        self.id = id
        self.projectID = projectID
        self.parentID = parentID
        self.title = title
        self.isExtra = isExtra
        self.position = position
    }
}

public struct Sheet: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var groupID: UUID?
    public var body: String
    public var position: Int
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(id: UUID = UUID(), groupID: UUID? = nil, body: String = "", position: Int = 0, updatedAt: Date = Date(), deletedAt: Date? = nil) {
        self.id = id
        self.groupID = groupID
        self.body = body
        self.position = position
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    public var title: String { TextMetrics.title(body) }
    public var preview: String { TextMetrics.preview(body) }
    public var wordCount: Int { TextMetrics.wordCount(body) }
}
