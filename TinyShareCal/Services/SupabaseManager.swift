import Foundation
import Supabase
import Combine
import WidgetKit

struct AuthorSummary: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let color: AuthorColor
}

@MainActor
class SupabaseManager: ObservableObject {
    static let shared = SupabaseManager()

    var isMockMode: Bool {
        !SupabaseConfig.isConfigured
    }

    private(set) var client: SupabaseClient

    @Published var events: [CalendarEvent] = []
    @Published var currentRoomCode: String = ""
    @Published var currentCalendarId: UUID? = nil
    @Published var isLoading = false
    @Published var errorMessage: String? = nil
    @Published var isRealtimeConnected = false
    @Published var hasNativeAuthorColumns: Bool? = nil

    // User profile & visual preferences synced across views
    @Published var profileName: String = UserProfileStore.name {
        didSet { UserProfileStore.name = profileName }
    }
    @Published var profileColor: AuthorColor = UserProfileStore.color {
        didSet { UserProfileStore.color = profileColor }
    }
    @Published var eventDisplayStyle: EventDisplayStyle = UserProfileStore.eventDisplayStyle {
        didSet { UserProfileStore.eventDisplayStyle = eventDisplayStyle }
    }
    @Published var dayLoadStyle: DayLoadStyle = UserProfileStore.dayLoadStyle {
        didSet { UserProfileStore.dayLoadStyle = dayLoadStyle }
    }

    var distinctAuthors: [AuthorSummary] {
        var seen: [String: AuthorColor] = [:]
        var ordered: [AuthorSummary] = []
        for event in events {
            let name = event.displayAuthorName
            guard !name.isEmpty, name.lowercased() != "общее" else { continue }
            if seen[name] == nil {
                let col = event.parsedMeta.authorColor ?? .blue
                seen[name] = col
                ordered.append(AuthorSummary(name: name, color: col))
            }
        }
        return ordered
    }

    private var realtimeChannel: RealtimeChannelV2?
    private var realtimeTask: Task<Void, Never>?

    init() {
        let url = URL(string: SupabaseConfig.urlString) ?? URL(string: "https://example.supabase.co")!
        self.client = SupabaseClient(supabaseURL: url, supabaseKey: SupabaseConfig.anonKey)

        if let savedCode = UserDefaults.standard.string(forKey: "saved_room_code"),
           let savedUUIDString = UserDefaults.standard.string(forKey: "saved_calendar_id"),
           let uuid = UUID(uuidString: savedUUIDString) {
            self.currentRoomCode = savedCode

            let mockUUID = "11111111-2222-3333-4444-555555555555"
            if !isMockMode && savedUUIDString.lowercased() == mockUUID {
                Task {
                    await joinOrCreateRoom(code: savedCode)
                }
            } else {
                self.currentCalendarId = uuid

                if isMockMode && loadEventsFromLocal().isEmpty {
                    seedMockEvents(for: uuid)
                } else if !isMockMode {
                    self.events = loadCachedCloudEvents(for: uuid)
                }

                Task {
                    await detectAuthorColumnsIfNeeded()
                    await fetchEvents()
                    await startRealtimeSubscription()
                }
            }
        }
    }

    func reconfigureClient() {
        stopRealtimeSubscription()
        hasNativeAuthorColumns = nil
        let url = URL(string: SupabaseConfig.urlString) ?? URL(string: "https://example.supabase.co")!
        self.client = SupabaseClient(supabaseURL: url, supabaseKey: SupabaseConfig.anonKey)

        if !currentRoomCode.isEmpty {
            Task {
                if !isMockMode {
                    await detectAuthorColumnsIfNeeded()
                    await joinOrCreateRoom(code: currentRoomCode)
                } else {
                    await fetchEvents()
                }
            }
        }
    }

    func detectAuthorColumnsIfNeeded() async {
        guard !isMockMode else {
            hasNativeAuthorColumns = true
            return
        }
        do {
            _ = try await client
                .from("events")
                .select("author_name,author_color")
                .limit(0)
                .execute()
            hasNativeAuthorColumns = true
        } catch {
            hasNativeAuthorColumns = false
        }
    }

    private func seedMockEvents(for calendarId: UUID) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let calendar = Calendar.current
        let today = Date()

        func dateString(offsetDays: Int) -> String {
            let date = calendar.date(byAdding: .day, value: offsetDays, to: today) ?? today
            return formatter.string(from: date)
        }

        let myName = profileName.isEmpty ? "Я" : profileName
        let myColor = profileColor.rawValue

        let sampleEvents = [
            CalendarEvent(id: UUID(), calendarId: calendarId, title: "Ужин и обсуждение планов", date: dateString(offsetDays: 0), time: "19:30", category: "дом", authorName: "Общее", authorColor: "purple", createdAt: Date()),
            CalendarEvent(id: UUID(), calendarId: calendarId, title: "Купить билеты на субботу", date: dateString(offsetDays: 0), time: "21:00", category: "личное", authorName: myName, authorColor: myColor, createdAt: Date()),
            CalendarEvent(id: UUID(), calendarId: calendarId, title: "Запись на маникюр", date: dateString(offsetDays: 0), time: "16:00", category: "личное", authorName: "Алина", authorColor: "pink", createdAt: Date()),
            CalendarEvent(id: UUID(), calendarId: calendarId, title: "Поездка за город", date: dateString(offsetDays: 1), time: "11:00", category: "дом", authorName: "Общее", authorColor: "purple", createdAt: Date()),
            CalendarEvent(id: UUID(), calendarId: calendarId, title: "Созвон по проекту", date: dateString(offsetDays: 3), time: "15:00", category: "работа", authorName: myName, authorColor: myColor, createdAt: Date()),
            CalendarEvent(id: UUID(), calendarId: calendarId, title: "Встреча с подругой", date: dateString(offsetDays: 3), time: "18:30", category: "личное", authorName: "Алина", authorColor: "pink", createdAt: Date()),
            CalendarEvent(id: UUID(), calendarId: calendarId, title: "Оплатить счета", date: dateString(offsetDays: 5), time: nil, category: "важно", authorName: myName, authorColor: myColor, createdAt: Date())
        ]
        saveEventsToLocal(sampleEvents)
    }

    func saveRoom(code: String, id: UUID) {
        self.currentRoomCode = code
        self.currentCalendarId = id
        UserDefaults.standard.set(code, forKey: "saved_room_code")
        UserDefaults.standard.set(id.uuidString, forKey: "saved_calendar_id")
    }

    func logout() {
        stopRealtimeSubscription()
        if let calId = currentCalendarId {
            UserDefaults.standard.removeObject(forKey: cloudCacheKey(for: calId))
        }
        self.currentRoomCode = ""
        self.currentCalendarId = nil
        self.events = []
        self.errorMessage = nil
        UserDefaults.standard.removeObject(forKey: "saved_room_code")
        UserDefaults.standard.removeObject(forKey: "saved_calendar_id")
        saveEventsToSharedStorage()
    }

    // Join or create room by code
    func joinOrCreateRoom(code: String) async {
        let cleanedCode = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleanedCode.isEmpty else {
            errorMessage = "Код не может быть пустым"
            return
        }

        isLoading = true
        errorMessage = nil

        if isMockMode {
            let mockId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
            saveRoom(code: cleanedCode, id: mockId)
            if loadEventsFromLocal().isEmpty {
                seedMockEvents(for: mockId)
            }
            await fetchEvents()
            isLoading = false
            return
        }

        await detectAuthorColumnsIfNeeded()

        do {
            let existing: [CalendarRoom] = try await client
                .from("calendars")
                .select()
                .eq("code", value: cleanedCode)
                .execute()
                .value

            if let room = existing.first {
                saveRoom(code: room.code, id: room.id)
                await fetchEvents()
                await startRealtimeSubscription()
            } else {
                let newRoom: CalendarRoom = try await client
                    .from("calendars")
                    .insert(["code": cleanedCode])
                    .select()
                    .single()
                    .execute()
                    .value

                saveRoom(code: newRoom.code, id: newRoom.id)
                await fetchEvents()
                await startRealtimeSubscription()
            }
        } catch {
            errorMessage = "Ошибка подключения: \(error.localizedDescription)"
        }
        isLoading = false
    }

    // Fetch events for current calendar
    func fetchEvents() async {
        guard let calendarId = currentCalendarId else { return }

        if isMockMode {
            self.events = sortEvents(loadEventsFromLocal())
            saveEventsToSharedStorage()
            return
        }

        do {
            let response: [CalendarEvent] = try await client
                .from("events")
                .select()
                .eq("calendar_id", value: calendarId)
                .order("date", ascending: true)
                .execute()
                .value

            self.events = sortEvents(response)
            self.errorMessage = nil
            saveCachedCloudEvents(self.events, for: calendarId)
            saveEventsToSharedStorage()
        } catch {
            errorMessage = "Не удалось загрузить события: \(error.localizedDescription)"
        }
    }

    // Add new event
    func addEvent(
        title: String,
        date: String,
        time: String?,
        category: String,
        authorName: String? = nil,
        authorColor: String? = nil
    ) async {
        guard let calendarId = currentCalendarId else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let resolvedAuthor = (authorName ?? profileName).trimmingCharacters(in: .whitespacesAndNewlines)
        let finalAuthor = resolvedAuthor.isEmpty ? "Я" : resolvedAuthor
        let finalColor = authorColor ?? profileColor.rawValue

        if isMockMode {
            let newEvent = CalendarEvent(
                id: UUID(),
                calendarId: calendarId,
                title: trimmedTitle,
                date: date,
                time: time,
                category: category,
                authorName: finalAuthor,
                authorColor: finalColor,
                createdAt: Date()
            )
            var current = loadEventsFromLocal()
            current.append(newEvent)
            saveEventsToLocal(sortEvents(current))
            await fetchEvents()
            return
        }

        if hasNativeAuthorColumns == nil {
            await detectAuthorColumnsIfNeeded()
        }

        var newEventData: [String: AnyJSON] = [
            "calendar_id": .string(calendarId.uuidString),
            "title": .string(trimmedTitle),
            "date": .string(date),
            "time": time != nil ? .string(time!) : .null
        ]

        if hasNativeAuthorColumns == true {
            newEventData["category"] = .string(category)
            newEventData["author_name"] = .string(finalAuthor)
            newEventData["author_color"] = .string(finalColor)
        } else {
            newEventData["category"] = .string(
                EventMetaCodec.encodeCategoryWithMeta(
                    category: category,
                    authorName: finalAuthor,
                    authorColor: finalColor
                )
            )
        }

        do {
            let _: CalendarEvent = try await client
                .from("events")
                .insert(newEventData)
                .select()
                .single()
                .execute()
                .value

            await fetchEvents()
        } catch {
            errorMessage = "Ошибка добавления события: \(error.localizedDescription)"
        }
    }

    // Update existing event
    func updateEvent(
        id: UUID,
        title: String,
        date: String,
        time: String?,
        category: String,
        authorName: String? = nil,
        authorColor: String? = nil
    ) async {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let resolvedAuthor = (authorName ?? profileName).trimmingCharacters(in: .whitespacesAndNewlines)
        let finalAuthor = resolvedAuthor.isEmpty ? "Я" : resolvedAuthor
        let finalColor = authorColor ?? profileColor.rawValue

        if isMockMode {
            var current = loadEventsFromLocal()
            if let index = current.firstIndex(where: { $0.id == id }) {
                let existing = current[index]
                current[index] = CalendarEvent(
                    id: existing.id,
                    calendarId: existing.calendarId,
                    title: trimmedTitle,
                    date: date,
                    time: time,
                    category: category,
                    authorName: finalAuthor,
                    authorColor: finalColor,
                    createdAt: existing.createdAt
                )
                saveEventsToLocal(sortEvents(current))
                await fetchEvents()
            }
            return
        }

        if hasNativeAuthorColumns == nil {
            await detectAuthorColumnsIfNeeded()
        }

        var updateData: [String: AnyJSON] = [
            "title": .string(trimmedTitle),
            "date": .string(date),
            "time": time != nil ? .string(time!) : .null
        ]

        if hasNativeAuthorColumns == true {
            updateData["category"] = .string(category)
            updateData["author_name"] = .string(finalAuthor)
            updateData["author_color"] = .string(finalColor)
        } else {
            updateData["category"] = .string(
                EventMetaCodec.encodeCategoryWithMeta(
                    category: category,
                    authorName: finalAuthor,
                    authorColor: finalColor
                )
            )
        }

        do {
            try await client
                .from("events")
                .update(updateData)
                .eq("id", value: id)
                .execute()

            await fetchEvents()
        } catch {
            errorMessage = "Ошибка обновления: \(error.localizedDescription)"
        }
    }

    // Delete event
    func deleteEvent(id: UUID) async {
        if isMockMode {
            var current = loadEventsFromLocal()
            current.removeAll { $0.id == id }
            saveEventsToLocal(current)
            await fetchEvents()
            return
        }

        do {
            try await client
                .from("events")
                .delete()
                .eq("id", value: id)
                .execute()

            await fetchEvents()
        } catch {
            errorMessage = "Ошибка удаления: \(error.localizedDescription)"
        }
    }

    // MARK: - Realtime Subscription

    func startRealtimeSubscription() async {
        guard !isMockMode, let calendarId = currentCalendarId else { return }
        stopRealtimeSubscription()

        let channel = client.channel("events-\(calendarId.uuidString.lowercased())")
        let changes = channel.postgresChange(
            AnyAction.self,
            schema: "public",
            table: "events",
            filter: .eq("calendar_id", value: calendarId.uuidString.lowercased())
        )

        self.realtimeChannel = channel
        self.realtimeTask = Task { [weak self] in
            do {
                try await channel.subscribeWithError()
                await MainActor.run {
                    self?.isRealtimeConnected = true
                }
                for await _ in changes {
                    if Task.isCancelled { break }
                    await self?.fetchEvents()
                }
            } catch {
                await MainActor.run {
                    self?.isRealtimeConnected = false
                }
            }
        }
    }

    func stopRealtimeSubscription() {
        realtimeTask?.cancel()
        realtimeTask = nil
        if let channel = realtimeChannel {
            let clientRef = self.client
            Task {
                await clientRef.removeChannel(channel)
            }
        }
        realtimeChannel = nil
        isRealtimeConnected = false
    }

    // MARK: - Helpers

    private func sortEvents(_ items: [CalendarEvent]) -> [CalendarEvent] {
        items.sorted { lhs, rhs in
            if lhs.date != rhs.date {
                return lhs.date < rhs.date
            }
            let lhsTime = (lhs.time?.isEmpty == false) ? lhs.time! : "00:00"
            let rhsTime = (rhs.time?.isEmpty == false) ? rhs.time! : "00:00"
            if lhsTime != rhsTime {
                return lhsTime < rhsTime
            }
            return lhs.title < rhs.title
        }
    }

    private func cloudCacheKey(for calendarId: UUID) -> String {
        "cached_cloud_events_\(calendarId.uuidString.lowercased())"
    }

    private func loadCachedCloudEvents(for calendarId: UUID) -> [CalendarEvent] {
        guard let data = UserDefaults.standard.data(forKey: cloudCacheKey(for: calendarId)),
              let decoded = try? JSONDecoder().decode([CalendarEvent].self, from: data) else {
            return []
        }
        return sortEvents(decoded)
    }

    private func saveCachedCloudEvents(_ events: [CalendarEvent], for calendarId: UUID) {
        if let encoded = try? JSONEncoder().encode(events) {
            UserDefaults.standard.set(encoded, forKey: cloudCacheKey(for: calendarId))
        }
    }

    private func loadEventsFromLocal() -> [CalendarEvent] {
        guard let data = UserDefaults.standard.data(forKey: "mock_events"),
              let decoded = try? JSONDecoder().decode([CalendarEvent].self, from: data) else {
            return []
        }
        return decoded
    }

    private func saveEventsToLocal(_ events: [CalendarEvent]) {
        if let encoded = try? JSONEncoder().encode(events) {
            UserDefaults.standard.set(encoded, forKey: "mock_events")
        }
    }

    private func saveEventsToSharedStorage() {
        if let sharedDefaults = UserDefaults(suiteName: SupabaseConfig.appGroupIdentifier) {
            if let encoded = try? JSONEncoder().encode(events) {
                sharedDefaults.set(encoded, forKey: "cached_events")
                sharedDefaults.set(currentRoomCode, forKey: "cached_room_code")
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
