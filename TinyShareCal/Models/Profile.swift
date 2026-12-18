import SwiftUI

enum AuthorColor: String, CaseIterable, Codable, Identifiable {
    case blue
    case pink
    case green
    case orange
    case purple
    case teal

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .blue: return "Синий"
        case .pink: return "Розовый"
        case .green: return "Зелёный"
        case .orange: return "Оранжевый"
        case .purple: return "Фиолетовый"
        case .teal: return "Бирюзовый"
        }
    }

    var color: Color {
        switch self {
        case .blue: return Color(uiColor: .systemBlue)
        case .pink: return Color(uiColor: .systemPink)
        case .green: return Color(uiColor: .systemGreen)
        case .orange: return Color(uiColor: .systemOrange)
        case .purple: return Color(uiColor: .systemPurple)
        case .teal: return Color(uiColor: .systemTeal)
        }
    }

    static func from(_ raw: String?) -> AuthorColor {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              let match = AuthorColor(rawValue: raw) else {
            return .blue
        }
        return match
    }
}

enum EventDisplayStyle: String, CaseIterable, Identifiable {
    case strip
    case tinted
    case grouped

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strip: return "Полоса и бейдж"
        case .tinted: return "Цветные карточки"
        case .grouped: return "Секции по профилям"
        }
    }

    var subtitle: String {
        switch self {
        case .strip: return "Цветная линия слева и имя автора"
        case .tinted: return "Мягкий цветной фон для каждой записи"
        case .grouped: return "Группировка дел по каждому участнику"
        }
    }
}

enum DayLoadStyle: String, CaseIterable, Identifiable {
    case rings
    case dots
    case heatmap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rings: return "Кольцо вокруг даты"
        case .dots: return "Точки участников"
        case .heatmap: return "Тепловая заливка"
        }
    }

    var subtitle: String {
        switch self {
        case .rings: return "Дуга и цвета показывают загруженность дня"
        case .dots: return "Цветные точки под числом по событиям"
        case .heatmap: return "Насыщенность фона зависит от числа дел"
        }
    }
}

enum UserProfileStore {
    private static let nameKey = "user_profile_name"
    private static let colorKey = "user_profile_color"
    private static let eventStyleKey = "appearance_event_style"
    private static let dayLoadStyleKey = "appearance_day_load_style"

    static var name: String {
        get {
            let stored = UserDefaults.standard.string(forKey: nameKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return stored.isEmpty ? "Я" : stored
        }
        set {
            UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: nameKey)
        }
    }

    static var hasCustomName: Bool {
        let stored = UserDefaults.standard.string(forKey: nameKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !stored.isEmpty
    }

    static var color: AuthorColor {
        get {
            AuthorColor.from(UserDefaults.standard.string(forKey: colorKey))
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: colorKey)
        }
    }

    static var eventDisplayStyle: EventDisplayStyle {
        get {
            let raw = UserDefaults.standard.string(forKey: eventStyleKey) ?? ""
            return EventDisplayStyle(rawValue: raw) ?? .strip
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: eventStyleKey)
        }
    }

    static var dayLoadStyle: DayLoadStyle {
        get {
            let raw = UserDefaults.standard.string(forKey: dayLoadStyleKey) ?? ""
            return DayLoadStyle(rawValue: raw) ?? .rings
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: dayLoadStyleKey)
        }
    }
}

enum EventMetaCodec {
    static let separator = "::"

    struct Parsed {
        let category: String
        let authorName: String
        let authorColor: AuthorColor?
    }

    static func parse(rawCategory: String, authorName: String?, authorColor: String?) -> Parsed {
        let parts = rawCategory.components(separatedBy: separator)
        let cleanCategory = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? rawCategory

        let explicitName = authorName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let explicitColor = authorColor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if !explicitName.isEmpty || !explicitColor.isEmpty {
            return Parsed(
                category: cleanCategory.isEmpty ? "личное" : cleanCategory,
                authorName: explicitName,
                authorColor: explicitColor.isEmpty ? nil : AuthorColor.from(explicitColor)
            )
        }

        if parts.count >= 3 {
            let parsedName = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let parsedColor = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
            return Parsed(
                category: cleanCategory.isEmpty ? "личное" : cleanCategory,
                authorName: parsedName,
                authorColor: parsedColor.isEmpty ? nil : AuthorColor.from(parsedColor)
            )
        }

        return Parsed(
            category: cleanCategory.isEmpty ? "личное" : cleanCategory,
            authorName: "",
            authorColor: nil
        )
    }

    static func encodeCategoryWithMeta(category: String, authorName: String, authorColor: String) -> String {
        let cleanCat = category.replacingOccurrences(of: separator, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = authorName.replacingOccurrences(of: separator, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanColor = authorColor.replacingOccurrences(of: separator, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(cleanCat)\(separator)\(cleanName)\(separator)\(cleanColor)"
    }
}
