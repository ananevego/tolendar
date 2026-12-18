import SwiftUI

struct CalendarRoom: Codable, Identifiable, Hashable {
    let id: UUID
    let code: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case code
        case createdAt = "created_at"
    }
}

struct CalendarEvent: Codable, Identifiable, Equatable, Hashable {
    let id: UUID
    let calendarId: UUID
    let title: String
    let date: String // YYYY-MM-DD
    let time: String? // HH:mm
    let category: String
    let authorName: String?
    let authorColor: String?
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case calendarId = "calendar_id"
        case title
        case date
        case time
        case category
        case authorName = "author_name"
        case authorColor = "author_color"
        case createdAt = "created_at"
    }

    init(
        id: UUID,
        calendarId: UUID,
        title: String,
        date: String,
        time: String?,
        category: String,
        authorName: String? = nil,
        authorColor: String? = nil,
        createdAt: Date? = nil
    ) {
        self.id = id
        self.calendarId = calendarId
        self.title = title
        self.date = date
        self.time = time
        self.category = category
        self.authorName = authorName
        self.authorColor = authorColor
        self.createdAt = createdAt
    }

    var parsedMeta: EventMetaCodec.Parsed {
        EventMetaCodec.parse(rawCategory: category, authorName: authorName, authorColor: authorColor)
    }

    var displayCategory: String {
        parsedMeta.category
    }

    var displayAuthorName: String {
        parsedMeta.authorName
    }

    var isSharedEvent: Bool {
        displayAuthorName.lowercased() == "общее"
    }

    var displayColor: Color {
        if isSharedEvent {
            return Color(uiColor: .systemIndigo)
        }
        if let profileColor = parsedMeta.authorColor {
            return profileColor.color
        }
        return Theme.Colors.categoryColor(displayCategory)
    }
}
