import SwiftUI

struct CalendarView: View {
    @ObservedObject var supabase = SupabaseManager.shared
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedDate = Date()
    @State private var scrolledWeekOffset: Int? = 0
    @State private var scrolledMonthOffset: Int? = 0
    @State private var isMonthExpanded = false
    @State private var selectedAuthorFilter: String? = nil

    @State private var showingAddEvent = false
    @State private var editingEvent: CalendarEvent? = nil
    @State private var showingSettings = false

    private let weekRange = -104...104
    private let monthRange = -36...36

    private var ruCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "ru_RU")
        cal.firstWeekday = 2 // Monday
        return cal
    }

    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = ruCalendar
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    private var monthYearFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = ruCalendar
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "LLLL yyyy"
        return formatter
    }

    private var daySectionFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = ruCalendar
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "EEEE, d MMMM"
        return formatter
    }

    private var shortDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = ruCalendar
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMM"
        return formatter
    }

    private var baseWeekStart: Date {
        ruCalendar.dateInterval(of: .weekOfYear, for: ruCalendar.startOfDay(for: Date()))?.start ?? ruCalendar.startOfDay(for: Date())
    }

    private var baseMonthStart: Date {
        let comps = ruCalendar.dateComponents([.year, .month], from: Date())
        return ruCalendar.date(from: comps) ?? ruCalendar.startOfDay(for: Date())
    }

    private var currentSelectedDateString: String {
        dateFormatter.string(from: selectedDate)
    }

    private var filteredEvents: [CalendarEvent] {
        guard let filter = selectedAuthorFilter else { return supabase.events }
        return supabase.events.filter { $0.displayAuthorName.caseInsensitiveCompare(filter) == .orderedSame }
    }

    private var eventsByDate: [String: [CalendarEvent]] {
        Dictionary(grouping: filteredEvents, by: { $0.date })
    }

    private var eventsForSelectedDate: [CalendarEvent] {
        eventsByDate[currentSelectedDateString] ?? []
    }

    private var upcomingOtherEvents: [CalendarEvent] {
        let todayStr = dateFormatter.string(from: Date())
        return Array(
            filteredEvents
                .filter { $0.date >= todayStr && $0.date != currentSelectedDateString }
                .prefix(5)
        )
    }

    private var authorFilterOptions: [(name: String, color: Color)] {
        var result: [(String, Color)] = []
        var seen: Set<String> = []
        for ev in supabase.events {
            let name = ev.displayAuthorName
            guard !name.isEmpty else { continue }
            let key = name.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                result.append((name, ev.displayColor))
            }
        }
        return result
    }

    private var groupedDaySections: [(author: String, color: Color, items: [CalendarEvent])] {
        var order: [String] = []
        var map: [String: (color: Color, items: [CalendarEvent])] = [:]

        for ev in eventsForSelectedDate {
            let label = ev.displayAuthorName.isEmpty ? "Без автора" : ev.displayAuthorName
            if map[label] == nil {
                order.append(label)
                map[label] = (ev.displayColor, [ev])
            } else {
                map[label]?.items.append(ev)
            }
        }

        return order.compactMap { key in
            guard let entry = map[key] else { return nil }
            return (key, entry.color, entry.items)
        }
    }

    private var displayedHeaderDate: Date {
        if isMonthExpanded {
            let offset = scrolledMonthOffset ?? 0
            return ruCalendar.date(byAdding: .month, value: offset, to: baseMonthStart) ?? selectedDate
        } else {
            return selectedDate
        }
    }

    private let weekdayHeaders = ["ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ", "ВС"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                calendarCard
                    .padding(.horizontal, Theme.Spacing.md)
                    .padding(.top, Theme.Spacing.xs)
                    .padding(.bottom, Theme.Spacing.xs)

                if authorFilterOptions.count > 1 {
                    authorFilterBar
                        .padding(.bottom, Theme.Spacing.xs)
                }

                eventsListView
            }
            .background(Theme.Colors.pageBackground.ignoresSafeArea())
            .navigationTitle("Календарь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        selectDate(Date())
                    } label: {
                        Text("Сегодня")
                            .font(.system(size: 15, weight: .medium))
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 16) {
                        Button {
                            showingSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 16, weight: .regular))
                        }

                        Button {
                            showingAddEvent = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .semibold))
                        }
                    }
                }
            }
            .sheet(isPresented: $showingAddEvent) {
                AddEventView(defaultDate: currentSelectedDateString)
                    .presentationDetents([.large])
            }
            .sheet(item: $editingEvent) { event in
                AddEventView(defaultDate: event.date, editingEvent: event)
                    .presentationDetents([.large])
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
                    .presentationDetents([.large])
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task {
                        await supabase.fetchEvents()
                    }
                }
            }
        }
    }

    // MARK: - Author Filter & Legend Bar

    private var authorFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterPill(title: "Все", color: .primary, isSelected: selectedAuthorFilter == nil) {
                    selectedAuthorFilter = nil
                }

                ForEach(authorFilterOptions, id: \.name) { item in
                    filterPill(
                        title: item.name,
                        color: item.color,
                        isSelected: selectedAuthorFilter?.caseInsensitiveCompare(item.name) == .orderedSame
                    ) {
                        if selectedAuthorFilter?.caseInsensitiveCompare(item.name) == .orderedSame {
                            selectedAuthorFilter = nil
                        } else {
                            selectedAuthorFilter = item.name
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.md)
        }
    }

    private func filterPill(title: String, color: Color, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.15)) {
                action()
            }
        } label: {
            HStack(spacing: 5) {
                if title != "Все" {
                    Circle()
                        .fill(isSelected ? Color(uiColor: .systemBackground) : color)
                        .frame(width: 7, height: 7)
                }
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundColor(isSelected ? Color(uiColor: .systemBackground) : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(isSelected ? (title == "Все" ? Color.primary : color) : Theme.Colors.surface)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Events List

    private var eventsListView: some View {
        List {
            if supabase.eventDisplayStyle == .grouped && !eventsForSelectedDate.isEmpty {
                // Grouped sections by profile
                ForEach(groupedDaySections, id: \.author) { group in
                    Section(
                        header: HStack(spacing: 6) {
                            Circle()
                                .fill(group.color)
                                .frame(width: 7, height: 7)
                            Text("\(group.author) — \(capitalizeFirst(daySectionFormatter.string(from: selectedDate)))")
                            Spacer()
                            Text("\(group.items.count)")
                                .foregroundColor(.secondary)
                        }
                    ) {
                        ForEach(group.items) { event in
                            eventButtonRow(event)
                        }
                    }
                }
            } else {
                Section(
                    header: HStack {
                        Text(capitalizeFirst(daySectionFormatter.string(from: selectedDate)))
                        Spacer()
                        Text(pluralizedEvents(count: eventsForSelectedDate.count))
                            .foregroundColor(.secondary)
                    }
                ) {
                    if eventsForSelectedDate.isEmpty {
                        VStack(spacing: 10) {
                            Text("Нет запланированных событий")
                                .font(.system(size: 15))
                                .foregroundColor(.secondary)

                            Button {
                                showingAddEvent = true
                            } label: {
                                Label("Добавить событие", systemImage: "plus")
                                    .font(.system(size: 14, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    } else {
                        ForEach(eventsForSelectedDate) { event in
                            eventButtonRow(event)
                        }
                    }
                }
            }

            if !upcomingOtherEvents.isEmpty {
                Section(header: Text("Ближайшие планы")) {
                    ForEach(upcomingOtherEvents) { event in
                        Button {
                            if let parsed = dateFormatter.date(from: event.date) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                selectDate(parsed)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(formatShortDay(event.date))
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.primary)
                                    if let time = event.time, !time.isEmpty {
                                        Text(time)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .frame(width: 54, alignment: .leading)

                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(event.displayColor)
                                    .frame(width: 3, height: 22)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(event.title)
                                        .font(.system(size: 15))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    if !event.displayAuthorName.isEmpty {
                                        Text(event.displayAuthorName)
                                            .font(.system(size: 11))
                                            .foregroundColor(event.displayColor)
                                    }
                                }

                                Spacer()

                                Image(systemName: "arrow.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(Color(uiColor: .tertiaryLabel))
                            }
                            .contentShape(Rectangle())
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await supabase.fetchEvents()
        }
    }

    private func eventButtonRow(_ event: CalendarEvent) -> some View {
        Button {
            editingEvent = event
        } label: {
            eventRow(event)
        }
        .buttonStyle(.plain)
        .listRowBackground(
            supabase.eventDisplayStyle == .tinted
                ? event.displayColor.opacity(0.09)
                : Theme.Colors.surface
        )
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                Task {
                    await supabase.deleteEvent(id: event.id)
                }
            } label: {
                Label("Удалить", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func eventRow(_ event: CalendarEvent) -> some View {
        switch supabase.eventDisplayStyle {
        case .strip:
            stripEventRow(event)
        case .tinted:
            tintedEventRow(event)
        case .grouped:
            groupedEventRow(event)
        }
    }

    private func stripEventRow(_ event: CalendarEvent) -> some View {
        HStack(alignment: .center, spacing: 12) {
            timeColumn(event)

            RoundedRectangle(cornerRadius: 1.5)
                .fill(event.displayColor)
                .frame(width: 3, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.primary)
                Text(event.displayCategory.capitalized)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(.secondary)
            }

            Spacer()

            if !event.displayAuthorName.isEmpty {
                Text(event.displayAuthorName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(event.displayColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(event.displayColor.opacity(0.12))
                    .clipShape(Capsule())
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(uiColor: .tertiaryLabel))
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    private func tintedEventRow(_ event: CalendarEvent) -> some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.displayColor)
                .frame(width: 4, height: 30)

            timeColumn(event)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                HStack(spacing: 4) {
                    if !event.displayAuthorName.isEmpty {
                        Text(event.displayAuthorName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(event.displayColor)
                        Text("•")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Text(event.displayCategory.capitalized)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(event.displayColor.opacity(0.6))
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    private func groupedEventRow(_ event: CalendarEvent) -> some View {
        let initial = event.displayAuthorName.isEmpty ? "•" : String(event.displayAuthorName.prefix(1)).uppercased()

        return HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(event.displayColor.opacity(0.15))
                .frame(width: 28, height: 28)
                .overlay(
                    Text(initial)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(event.displayColor)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.primary)
                Text(event.displayCategory.capitalized)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }

            Spacer()

            if let time = event.time, !time.isEmpty {
                Text(time)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
            } else {
                Text("Весь день")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(uiColor: .tertiaryLabel))
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func timeColumn(_ event: CalendarEvent) -> some View {
        if let time = event.time, !time.isEmpty {
            Text(time)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundColor(.primary)
                .frame(width: 50, alignment: .leading)
        } else {
            Text("Весь день")
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(.secondary)
                .frame(width: 50, alignment: .leading)
        }
    }

    // MARK: - Calendar Card

    private var calendarCard: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isMonthExpanded.toggle()
                        if isMonthExpanded {
                            scrolledMonthOffset = computedMonthOffset(for: selectedDate)
                        } else {
                            scrolledWeekOffset = computedWeekOffset(for: selectedDate)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(monthYearFormatter.string(from: displayedHeaderDate).capitalized)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.primary)

                        Image(systemName: isMonthExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("monthToggleButton")

                Spacer()

                HStack(spacing: 16) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        stepCalendar(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("prevCalendarButton")

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        stepCalendar(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("nextCalendarButton")
                }
            }
            .padding(.horizontal, 4)

            HStack(spacing: 0) {
                ForEach(weekdayHeaders, id: \.self) { label in
                    Text(label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            if isMonthExpanded {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(monthRange, id: \.self) { offset in
                            monthGridView(offset: offset)
                                .containerRelativeFrame(.horizontal)
                                .id(offset)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $scrolledMonthOffset)
                .frame(height: 256)
                .accessibilityIdentifier("monthPager")
                .onAppear {
                    scrolledMonthOffset = computedMonthOffset(for: selectedDate)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(weekRange, id: \.self) { offset in
                            weekStripView(offset: offset)
                                .containerRelativeFrame(.horizontal)
                                .id(offset)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $scrolledWeekOffset)
                .frame(height: 50)
                .accessibilityIdentifier("weekPager")
                .onAppear {
                    scrolledWeekOffset = computedWeekOffset(for: selectedDate)
                }
                .onChange(of: scrolledWeekOffset) { _, newOffset in
                    guard let newOffset else { return }
                    let days = daysInWeek(offset: newOffset)
                    if !days.contains(where: { ruCalendar.isDate($0, inSameDayAs: selectedDate) }) {
                        let currentWeekdayIdx = (ruCalendar.component(.weekday, from: selectedDate) - ruCalendar.firstWeekday + 7) % 7
                        if currentWeekdayIdx < days.count {
                            selectedDate = days[currentWeekdayIdx]
                        } else if let first = days.first {
                            selectedDate = first
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(Theme.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.md))
    }

    private func weekStripView(offset: Int) -> some View {
        let days = daysInWeek(offset: offset)
        return HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                dayCell(day: day, compact: false)
            }
        }
    }

    private func monthGridView(offset: Int) -> some View {
        let monthStart = ruCalendar.date(byAdding: .month, value: offset, to: baseMonthStart) ?? baseMonthStart
        let leadingEmpty = (ruCalendar.component(.weekday, from: monthStart) - ruCalendar.firstWeekday + 7) % 7
        let daysCount = ruCalendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let totalCells = leadingEmpty + daysCount
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(0..<totalCells, id: \.self) { index in
                if index < leadingEmpty {
                    Color.clear
                        .frame(height: 38)
                } else {
                    let dayNum = index - leadingEmpty + 1
                    if let day = ruCalendar.date(byAdding: .day, value: dayNum - 1, to: monthStart) {
                        dayCell(day: day, compact: true)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func dayCell(day: Date, compact: Bool) -> some View {
        let isSelected = ruCalendar.isDate(day, inSameDayAs: selectedDate)
        let isToday = ruCalendar.isDateInToday(day)
        let dayStr = dateFormatter.string(from: day)
        let dayEvents = eventsByDate[dayStr] ?? []
        let colors = dayEvents.map { $0.displayColor }

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            selectDate(day)
        } label: {
            DayLoadIndicatorCell(
                dayText: "\(ruCalendar.component(.day, from: day))",
                colors: colors,
                isSelected: isSelected,
                isToday: isToday,
                style: supabase.dayLoadStyle,
                compact: compact
            )
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("day-\(dayStr)")
    }

    // MARK: - Date Helpers

    private func daysInWeek(offset: Int) -> [Date] {
        guard let weekStart = ruCalendar.date(byAdding: .weekOfYear, value: offset, to: baseWeekStart) else {
            return []
        }
        return (0..<7).compactMap { ruCalendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    private func selectDate(_ date: Date) {
        let normalized = ruCalendar.startOfDay(for: date)
        withAnimation(.easeInOut(duration: 0.15)) {
            selectedDate = normalized
            scrolledWeekOffset = computedWeekOffset(for: normalized)
            scrolledMonthOffset = computedMonthOffset(for: normalized)
        }
    }

    private func stepCalendar(by delta: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if isMonthExpanded {
                let current = scrolledMonthOffset ?? computedMonthOffset(for: selectedDate)
                let targetMonth = max(monthRange.lowerBound, min(monthRange.upperBound, current + delta))
                scrolledMonthOffset = targetMonth
                if let newMonthDate = ruCalendar.date(byAdding: .month, value: targetMonth, to: baseMonthStart) {
                    selectedDate = newMonthDate
                    scrolledWeekOffset = computedWeekOffset(for: newMonthDate)
                }
            } else {
                let current = scrolledWeekOffset ?? computedWeekOffset(for: selectedDate)
                let targetWeek = max(weekRange.lowerBound, min(weekRange.upperBound, current + delta))
                scrolledWeekOffset = targetWeek
            }
        }
    }

    private func computedWeekOffset(for date: Date) -> Int {
        guard let targetWeekStart = ruCalendar.dateInterval(of: .weekOfYear, for: ruCalendar.startOfDay(for: date))?.start else {
            return 0
        }
        let diff = ruCalendar.dateComponents([.weekOfYear], from: baseWeekStart, to: targetWeekStart).weekOfYear ?? 0
        return max(weekRange.lowerBound, min(weekRange.upperBound, diff))
    }

    private func computedMonthOffset(for date: Date) -> Int {
        let comps = ruCalendar.dateComponents([.year, .month], from: date)
        guard let targetMonthStart = ruCalendar.date(from: comps) else { return 0 }
        let diff = ruCalendar.dateComponents([.month], from: baseMonthStart, to: targetMonthStart).month ?? 0
        return max(monthRange.lowerBound, min(monthRange.upperBound, diff))
    }

    private func formatShortDay(_ dateStr: String) -> String {
        guard let date = dateFormatter.date(from: dateStr) else { return dateStr }
        if ruCalendar.isDateInTomorrow(date) { return "Завтра" }
        if ruCalendar.isDateInToday(date) { return "Сегодня" }
        return shortDateFormatter.string(from: date)
    }

    private func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }

    private func pluralizedEvents(count: Int) -> String {
        if count == 0 { return "0 событий" }
        let mod10 = count % 10
        let mod100 = count % 100
        if mod10 == 1 && mod100 != 11 {
            return "\(count) событие"
        } else if (2...4).contains(mod10) && !(12...14).contains(mod100) {
            return "\(count) события"
        } else {
            return "\(count) событий"
        }
    }
}
