import SwiftUI
import WidgetKit
import AppIntents

struct SelectRoomIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Общий календарь"
    static var description = IntentDescription("Настройка комнаты для отображения событий в виджете.")

    @Parameter(title: "Код комнаты")
    var roomCode: String?

    init() {}

    init(roomCode: String?) {
        self.roomCode = roomCode
    }
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry {
        SimpleEntry(
            date: Date(),
            roomCode: "HOME24",
            events: [
                WidgetEvent(title: "Ужин и обсуждение планов", date: todayString(), time: "19:30", category: "дом", authorName: "Общее", authorColor: "purple"),
                WidgetEvent(title: "Купить билеты на субботу", date: todayString(), time: "21:00", category: "личное", authorName: "Егор", authorColor: "blue")
            ]
        )
    }

    func snapshot(for configuration: SelectRoomIntent, in context: Context) async -> SimpleEntry {
        let events = await resolveEvents(roomCode: configuration.roomCode)
        let displayEvents = events.isEmpty && context.isPreview ? placeholder(in: context).events : events
        return SimpleEntry(date: Date(), roomCode: configuration.roomCode, events: Array(displayEvents.prefix(5)))
    }

    func timeline(for configuration: SelectRoomIntent, in context: Context) async -> Timeline<SimpleEntry> {
        let events = await resolveEvents(roomCode: configuration.roomCode)
        let entry = SimpleEntry(
            date: Date(),
            roomCode: configuration.roomCode,
            events: Array(events.prefix(5))
        )

        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        return Timeline(entries: [entry], policy: .after(nextUpdate))
    }

    private func resolveEvents(roomCode: String?) async -> [WidgetEvent] {
        let cleanedCode = roomCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        if !cleanedCode.isEmpty && SupabaseConfig.isConfigured {
            if let remoteEvents = await fetchRemoteEvents(roomCode: cleanedCode) {
                return filterUpcoming(remoteEvents)
            }
        }
        return filterUpcoming(loadEventsFromSharedStorage())
    }

    private func loadEventsFromSharedStorage() -> [WidgetEvent] {
        guard let sharedDefaults = UserDefaults(suiteName: SupabaseConfig.appGroupIdentifier),
              let data = sharedDefaults.data(forKey: "cached_events"),
              let events = try? JSONDecoder().decode([WidgetEvent].self, from: data) else {
            return []
        }
        return events
    }

    private func filterUpcoming(_ events: [WidgetEvent]) -> [WidgetEvent] {
        let today = todayString()
        return events
            .filter { $0.date >= today }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date < rhs.date }
                let lTime = (lhs.time?.isEmpty == false) ? lhs.time! : "00:00"
                let rTime = (rhs.time?.isEmpty == false) ? rhs.time! : "00:00"
                return lTime < rTime
            }
    }

    private func fetchRemoteEvents(roomCode: String) async -> [WidgetEvent]? {
        guard let baseURL = URL(string: SupabaseConfig.urlString) else { return nil }
        let apiKey = SupabaseConfig.anonKey

        var roomComponents = URLComponents(url: baseURL.appendingPathComponent("rest/v1/calendars"), resolvingAgainstBaseURL: false)
        roomComponents?.queryItems = [
            URLQueryItem(name: "select", value: "id"),
            URLQueryItem(name: "code", value: "eq.\(roomCode)")
        ]
        guard let roomURL = roomComponents?.url else { return nil }

        var roomReq = URLRequest(url: roomURL)
        applySupabaseHeaders(to: &roomReq, apiKey: apiKey)

        do {
            let (roomData, _) = try await URLSession.shared.data(for: roomReq)
            struct RoomIdRow: Decodable { let id: String }
            let rooms = try JSONDecoder().decode([RoomIdRow].self, from: roomData)
            guard let calendarId = rooms.first?.id else { return [] }

            var eventsComponents = URLComponents(url: baseURL.appendingPathComponent("rest/v1/events"), resolvingAgainstBaseURL: false)
            eventsComponents?.queryItems = [
                URLQueryItem(name: "select", value: "*"),
                URLQueryItem(name: "calendar_id", value: "eq.\(calendarId)"),
                URLQueryItem(name: "date", value: "gte.\(todayString())"),
                URLQueryItem(name: "order", value: "date.asc")
            ]
            guard let eventsURL = eventsComponents?.url else { return nil }

            var eventsReq = URLRequest(url: eventsURL)
            applySupabaseHeaders(to: &eventsReq, apiKey: apiKey)

            let (eventsData, _) = try await URLSession.shared.data(for: eventsReq)
            return try JSONDecoder().decode([WidgetEvent].self, from: eventsData)
        } catch {
            return nil
        }
    }

    private func applySupabaseHeaders(to request: inout URLRequest, apiKey: String) {
        request.setValue(apiKey, forHTTPHeaderField: "apikey")
        // New-format Supabase keys (sb_publishable_...) are not JWTs and must not be sent as Bearer tokens
        if !apiKey.hasPrefix("sb_publishable_") && !apiKey.hasPrefix("sb_secret_") {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
    }

    private func todayString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}

struct WidgetEvent: Codable, Identifiable {
    var id: String { "\(date)-\(time ?? "")-\(title)-\(authorName ?? "")" }
    let title: String
    let date: String
    let time: String?
    let category: String
    let authorName: String?
    let authorColor: String?

    enum CodingKeys: String, CodingKey {
        case title
        case date
        case time
        case category
        case authorName = "author_name"
        case authorColor = "author_color"
    }

    init(
        title: String,
        date: String,
        time: String?,
        category: String,
        authorName: String? = nil,
        authorColor: String? = nil
    ) {
        self.title = title
        self.date = date
        self.time = time
        self.category = category
        self.authorName = authorName
        self.authorColor = authorColor
    }

    var parsedMeta: EventMetaCodec.Parsed {
        EventMetaCodec.parse(rawCategory: category, authorName: authorName, authorColor: authorColor)
    }

    var displayAuthorName: String {
        parsedMeta.authorName
    }

    var displayColor: Color {
        if displayAuthorName.lowercased() == "общее" {
            return Color(uiColor: .systemIndigo)
        }
        if let profileColor = parsedMeta.authorColor {
            return profileColor.color
        }
        return Theme.Colors.categoryColor(parsedMeta.category)
    }
}

struct SimpleEntry: TimelineEntry {
    let date: Date
    let roomCode: String?
    let events: [WidgetEvent]
}

struct TinyShareCalWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    var entry: Provider.Entry

    private var maxVisibleCount: Int {
        switch family {
        case .systemSmall: return 2
        case .systemMedium: return 3
        case .systemLarge: return 6
        case .accessoryRectangular: return 2
        default: return 3
        }
    }

    var body: some View {
        if family == .accessoryRectangular {
            accessoryView
        } else {
            homeScreenView
        }
    }

    private var accessoryView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(dayHeaderText)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)

            if entry.events.isEmpty {
                Text("Нет событий")
                    .font(.system(size: 13, weight: .medium))
            } else {
                ForEach(entry.events.prefix(2)) { event in
                    HStack(spacing: 4) {
                        if let time = event.time, !time.isEmpty {
                            Text(time)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        }
                        Text(event.title)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var homeScreenView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(dayHeaderText)
                    .font(.system(size: family == .systemSmall ? 12 : 13, weight: .semibold))
                    .foregroundColor(.primary)

                Spacer()

                if let code = entry.roomCode, !code.isEmpty {
                    Text(code.uppercased())
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            if entry.events.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Spacer()
                    if (entry.roomCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && SupabaseConfig.isConfigured {
                        Text("Укажите код комнаты")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.primary)
                        Text("Зажмите виджет -> Настроить")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    } else if !SupabaseConfig.isConfigured {
                        Text("Локальный режим")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.primary)
                        Text("Подключите Supabase для синхронизации виджета")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    } else {
                        Text("Нет планов")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.primary)
                        Text("Нажмите, чтобы добавить событие")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(entry.events.prefix(maxVisibleCount)) { event in
                        HStack(alignment: .center, spacing: 8) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(event.displayColor)
                                .frame(width: 3, height: family == .systemSmall ? 20 : 24)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(event.title)
                                    .font(.system(size: family == .systemSmall ? 12 : 13, weight: .medium))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)

                                Text(subtitleText(for: event))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var dayHeaderText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = family == .systemSmall ? "EE, d MMM" : "EEEE, d MMMM"
        return formatter.string(from: entry.date).capitalized
    }

    private func subtitleText(for event: WidgetEvent) -> String {
        var parts = [formatEventDate(event.date)]
        if let time = event.time, !time.isEmpty {
            parts.append(time)
        }
        if !event.displayAuthorName.isEmpty && family != .systemSmall {
            parts.append(event.displayAuthorName)
        }
        return parts.joined(separator: " • ")
    }

    private func formatEventDate(_ dateStr: String) -> String {
        let inFmt = DateFormatter()
        inFmt.dateFormat = "yyyy-MM-dd"
        guard let date = inFmt.date(from: dateStr) else { return dateStr }
        if Calendar.current.isDateInToday(date) { return "Сегодня" }
        if Calendar.current.isDateInTomorrow(date) { return "Завтра" }
        let outFmt = DateFormatter()
        outFmt.locale = Locale(identifier: "ru_RU")
        outFmt.dateFormat = "d MMM"
        return outFmt.string(from: date)
    }
}

@main
struct TinyShareCalWidget: Widget {
    let kind: String = "TinyShareCalWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: SelectRoomIntent.self, provider: Provider()) { entry in
            TinyShareCalWidgetEntryView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Совместный календарь")
        .description("Ближайшие общие планы на экране домой и экране блокировки.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}
