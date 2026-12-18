import SwiftUI

enum Theme {
    enum Spacing {
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let sm: CGFloat = 10
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
    }

    // Official Apple HIG System Tokens with calm, subdued system accents
    enum Colors {
        static let pageBackground = Color(uiColor: .systemGroupedBackground)
        static let surface = Color(uiColor: .secondarySystemGroupedBackground)
        static let separator = Color(uiColor: .separator)

        static let hairline = Color(uiColor: .separator)
        static let hairlineStrong = Color(uiColor: .separator)

        // Text roles
        static let label = Color(uiColor: .label)
        static let secondaryLabel = Color(uiColor: .secondaryLabel)
        static let tertiaryLabel = Color(uiColor: .tertiaryLabel)

        static let secondaryText = Color(uiColor: .secondaryLabel)
        static let mutedText = Color(uiColor: .tertiaryLabel)
        static let primaryText = Color(uiColor: .label)

        // Subdued Apple system accents (Calm Graphite/Indigo instead of blazing orange)
        static let primaryButton = Color(uiColor: .systemIndigo)
        static let primaryButtonText = Color.white

        static let accent = Color(uiColor: .systemIndigo)

        // Specific UI aliases (calm indigo/gray tones)
        static let calendarOrange = Color(uiColor: .systemIndigo)
        static let healthRed = Color(uiColor: .systemRed)
        static let systemBlue = Color(uiColor: .systemBlue)
        static let systemGreen = Color(uiColor: .systemGreen)

        // Category marker bars (Subdued Apple palette)
        static func categoryColor(_ category: String) -> Color {
            let lower = category.lowercased()
            if lower.contains("работ") {
                return Color(uiColor: .systemBlue)
            } else if lower.contains("дом") || lower.contains("сем") {
                return Color(uiColor: .systemIndigo)
            } else if lower.contains("важн") {
                return Color(uiColor: .systemRed)
            } else {
                return Color(uiColor: .systemTeal)
            }
        }

        static func categoryMarker(_ category: String) -> Color {
            return categoryColor(category)
        }
    }
}
