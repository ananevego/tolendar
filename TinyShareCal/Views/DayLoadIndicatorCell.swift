import SwiftUI

struct DayLoadIndicatorCell: View {
    let dayText: String
    let colors: [Color]
    let isSelected: Bool
    let isToday: Bool
    let style: DayLoadStyle
    var compact: Bool = false

    var body: some View {
        switch style {
        case .rings:
            ringsView
        case .dots:
            dotsView
        case .heatmap:
            heatmapView
        }
    }

    // MARK: - 1. Activity Ring Style

    private var ringsView: some View {
        let outerSize: CGFloat = compact ? 33 : 36
        let innerSize: CGFloat = compact ? 25 : 28
        let segments = Array(colors.prefix(4))
        let totalFill: CGFloat = {
            switch colors.count {
            case 0: return 0
            case 1: return 0.36
            case 2: return 0.70
            default: return 1.0
            }
        }()

        return ZStack {
            if !segments.isEmpty {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 2.2)
                    .frame(width: outerSize, height: outerSize)

                let sliceSpan = totalFill / CGFloat(segments.count)
                let gap: CGFloat = segments.count > 1 ? 0.032 : 0.0

                ForEach(Array(segments.enumerated()), id: \.offset) { index, color in
                    let start = CGFloat(index) * sliceSpan
                    let end = max(start + 0.04, start + sliceSpan - gap)

                    Circle()
                        .trim(from: start, to: end)
                        .stroke(color, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: outerSize, height: outerSize)
                }
            }

            if isSelected {
                Circle()
                    .fill(Color.primary)
                    .frame(width: segments.isEmpty ? (compact ? 30 : 34) : innerSize,
                           height: segments.isEmpty ? (compact ? 30 : 34) : innerSize)
            } else if isToday {
                if segments.isEmpty {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.35), lineWidth: 1.2)
                        .frame(width: compact ? 30 : 34, height: compact ? 30 : 34)
                } else {
                    Circle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(width: innerSize, height: innerSize)
                }
            }

            Text(dayText)
                .font(.system(
                    size: (isSelected && !segments.isEmpty) ? (compact ? 13 : 14) : (compact ? 15 : 16),
                    weight: (isSelected || isToday) ? .semibold : .regular
                ))
                .foregroundColor(isSelected ? Color(uiColor: .systemBackground) : .primary)
        }
        .frame(height: compact ? 38 : 44)
    }

    // MARK: - 2. Multi-Dot Style

    private var dotsView: some View {
        let circleSize: CGFloat = compact ? 30 : 34

        return VStack(spacing: 3) {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(Color.primary)
                        .frame(width: circleSize, height: circleSize)
                } else if isToday {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.35), lineWidth: 1.2)
                        .frame(width: circleSize, height: circleSize)
                }

                Text(dayText)
                    .font(.system(size: compact ? 15 : 16, weight: (isSelected || isToday) ? .semibold : .regular))
                    .foregroundColor(isSelected ? Color(uiColor: .systemBackground) : .primary)
            }

            HStack(spacing: 2.5) {
                if colors.isEmpty {
                    Circle()
                        .fill(Color.clear)
                        .frame(width: 4, height: 4)
                } else {
                    ForEach(Array(colors.prefix(3).enumerated()), id: \.offset) { _, color in
                        Circle()
                            .fill(color)
                            .frame(width: 4, height: 4)
                    }
                    if colors.count > 3 {
                        Text("+\(colors.count - 3)")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .frame(height: 6)
        }
        .frame(height: compact ? 38 : 46)
    }

    // MARK: - 3. Heatmap Density Fill Style

    private var heatmapView: some View {
        let boxSize: CGFloat = compact ? 32 : 36
        let densityOpacity: Double = {
            switch colors.count {
            case 0: return 0
            case 1: return 0.14
            case 2: return 0.28
            default: return 0.44
            }
        }()

        return ZStack(alignment: .bottomTrailing) {
            ZStack {
                if !colors.isEmpty {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(colors[0].opacity(densityOpacity))
                        .frame(width: boxSize, height: boxSize)
                } else if isSelected {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color.primary)
                        .frame(width: boxSize, height: boxSize)
                } else if isToday {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color.primary.opacity(0.07))
                        .frame(width: boxSize, height: boxSize)
                }

                if isSelected && !colors.isEmpty {
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(Color.primary, lineWidth: 2)
                        .frame(width: boxSize, height: boxSize)
                } else if isToday && !isSelected {
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(Color.primary.opacity(0.35), lineWidth: 1.2)
                        .frame(width: boxSize, height: boxSize)
                }

                Text(dayText)
                    .font(.system(size: compact ? 15 : 16, weight: (isSelected || isToday || colors.count >= 2) ? .semibold : .regular))
                    .foregroundColor((isSelected && colors.isEmpty) ? Color(uiColor: .systemBackground) : .primary)
            }

            if colors.count >= 2 {
                Circle()
                    .fill(colors[1])
                    .frame(width: 5, height: 5)
                    .padding(3)
            }
        }
        .frame(height: compact ? 38 : 44)
    }
}
