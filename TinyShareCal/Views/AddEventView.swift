import SwiftUI

struct AddEventView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var supabase = SupabaseManager.shared

    let editingEvent: CalendarEvent?

    @State private var title: String = ""
    @State private var selectedDate: Date = Date()
    @State private var hasTime: Bool = true
    @State private var selectedTime: Date = Date()
    @State private var category: String = "личное"
    @State private var selectedAuthorMode: AuthorSelection = .mine
    @State private var preservedAuthorName: String = ""
    @State private var preservedAuthorColor: AuthorColor = .pink
    @State private var isSaving: Bool = false

    enum AuthorSelection: Hashable {
        case mine
        case shared
        case preserved
    }

    let categories = ["личное", "дом", "работа", "важно"]

    init(defaultDate: String, editingEvent: CalendarEvent? = nil) {
        self.editingEvent = editingEvent

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"

        if let event = editingEvent {
            _title = State(initialValue: event.title)
            let parsedCat = event.displayCategory.lowercased()
            _category = State(initialValue: categories.contains(parsedCat) ? parsedCat : "личное")

            let existingAuthor = event.displayAuthorName
            let existingColor = event.parsedMeta.authorColor ?? .blue
            if event.isSharedEvent {
                _selectedAuthorMode = State(initialValue: .shared)
            } else if existingAuthor.isEmpty || existingAuthor == SupabaseManager.shared.profileName {
                _selectedAuthorMode = State(initialValue: .mine)
            } else {
                _selectedAuthorMode = State(initialValue: .preserved)
                _preservedAuthorName = State(initialValue: existingAuthor)
                _preservedAuthorColor = State(initialValue: existingColor)
            }

            if let parsedDate = dateFormatter.date(from: event.date) {
                _selectedDate = State(initialValue: parsedDate)
            }

            if let timeStr = event.time, !timeStr.isEmpty {
                let timeFormatter = DateFormatter()
                timeFormatter.dateFormat = "HH:mm"
                if let parsedTime = timeFormatter.date(from: timeStr) {
                    _hasTime = State(initialValue: true)
                    _selectedTime = State(initialValue: parsedTime)
                } else {
                    _hasTime = State(initialValue: false)
                }
            } else {
                _hasTime = State(initialValue: false)
            }
        } else if let parsedDate = dateFormatter.date(from: defaultDate) {
            _selectedDate = State(initialValue: parsedDate)
        }
    }

    private var resolvedAuthor: (name: String, color: String) {
        switch selectedAuthorMode {
        case .mine:
            return (supabase.profileName, supabase.profileColor.rawValue)
        case .shared:
            return ("Общее", AuthorColor.purple.rawValue)
        case .preserved:
            return (preservedAuthorName, preservedAuthorColor.rawValue)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Событие")) {
                    TextField("Название", text: $title)
                }

                Section(header: Text("Профиль")) {
                    Picker("Для кого", selection: $selectedAuthorMode) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(supabase.profileColor.color)
                                .frame(width: 8, height: 8)
                            Text(supabase.profileName)
                        }
                        .tag(AuthorSelection.mine)

                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(uiColor: .systemIndigo))
                                .frame(width: 8, height: 8)
                            Text("Общее")
                        }
                        .tag(AuthorSelection.shared)

                        if !preservedAuthorName.isEmpty {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(preservedAuthorColor.color)
                                    .frame(width: 8, height: 8)
                                Text(preservedAuthorName)
                            }
                            .tag(AuthorSelection.preserved)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section(header: Text("Дата и время")) {
                    DatePicker("Дата", selection: $selectedDate, displayedComponents: [.date])
                        .environment(\.locale, Locale(identifier: "ru_RU"))

                    Toggle("Указать время", isOn: $hasTime.animation())

                    if hasTime {
                        DatePicker("Время", selection: $selectedTime, displayedComponents: [.hourAndMinute])
                            .environment(\.locale, Locale(identifier: "ru_RU"))
                    }
                }

                Section(header: Text("Категория")) {
                    Picker("Категория", selection: $category) {
                        ForEach(categories, id: \.self) { cat in
                            Text(cat.capitalized).tag(cat)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if let event = editingEvent {
                    Section {
                        Button(role: .destructive) {
                            Task {
                                isSaving = true
                                await supabase.deleteEvent(id: event.id)
                                isSaving = false
                                dismiss()
                            }
                        } label: {
                            HStack {
                                Spacer()
                                Text("Удалить событие")
                                    .fontWeight(.medium)
                                Spacer()
                            }
                        }
                        .disabled(isSaving)
                    }
                }
            }
            .navigationTitle(editingEvent == nil ? "Новая запись" : "Редактировать")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") {
                        dismiss()
                    }
                    .disabled(isSaving)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(editingEvent == nil ? "Добавить" : "Сохранить") {
                        let dateFormatter = DateFormatter()
                        dateFormatter.dateFormat = "yyyy-MM-dd"
                        let dateStr = dateFormatter.string(from: selectedDate)

                        var timeStr: String? = nil
                        if hasTime {
                            let timeFormatter = DateFormatter()
                            timeFormatter.dateFormat = "HH:mm"
                            timeStr = timeFormatter.string(from: selectedTime)
                        }

                        let author = resolvedAuthor

                        Task {
                            isSaving = true
                            if let event = editingEvent {
                                await supabase.updateEvent(
                                    id: event.id,
                                    title: title,
                                    date: dateStr,
                                    time: timeStr,
                                    category: category,
                                    authorName: author.name,
                                    authorColor: author.color
                                )
                            } else {
                                await supabase.addEvent(
                                    title: title,
                                    date: dateStr,
                                    time: timeStr,
                                    category: category,
                                    authorName: author.name,
                                    authorColor: author.color
                                )
                            }
                            isSaving = false
                            dismiss()
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
    }
}
