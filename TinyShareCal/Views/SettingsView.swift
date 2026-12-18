import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var supabase = SupabaseManager.shared
    @State private var showingLogoutAlert = false
    @State private var copiedCode = false
    @State private var copiedSQL = false

    private let authorMigrationSQL = """
    alter table events add column if not exists author_name text default '';
    alter table events add column if not exists author_color text default 'blue';
    """

    var body: some View {
        NavigationStack {
            Form {
                // 1. User Profile
                Section(
                    header: Text("Ваш профиль"),
                    footer: Text("Ваше имя и цвет отображаются рядом с событиями у обоих участников.")
                ) {
                    HStack {
                        Text("Имя")
                        Spacer()
                        TextField("Ваше имя", text: $supabase.profileName)
                            .multilineTextAlignment(.trailing)
                            .foregroundColor(.secondary)
                    }

                    HStack(spacing: 12) {
                        Text("Цвет")
                        Spacer()
                        ForEach(AuthorColor.allCases) { item in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                supabase.profileColor = item
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(item.color)
                                        .frame(width: 24, height: 24)
                                    if supabase.profileColor == item {
                                        Circle()
                                            .strokeBorder(Color(uiColor: .systemBackground), lineWidth: 2)
                                            .frame(width: 18, height: 18)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }

                // 2. Appearance Variants (Profiles & Day Workload)
                Section(
                    header: Text("Оформление записей"),
                    footer: Text(supabase.eventDisplayStyle.subtitle)
                ) {
                    Picker("Вид записей", selection: $supabase.eventDisplayStyle) {
                        ForEach(EventDisplayStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .pickerStyle(.menu)

                    eventStylePreview
                }

                Section(
                    header: Text("Нагруженность дней"),
                    footer: Text(supabase.dayLoadStyle.subtitle)
                ) {
                    Picker("Индикатор", selection: $supabase.dayLoadStyle) {
                        ForEach(DayLoadStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .pickerStyle(.menu)

                    dayLoadPreview
                }

                // 3. Room
                Section(
                    header: Text("Комната"),
                    footer: Text("Отправьте этот код близкому человеку, чтобы видеть и редактировать общие события.")
                ) {
                    Button {
                        UIPasteboard.general.string = supabase.currentRoomCode
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        copiedCode = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            copiedCode = false
                        }
                    } label: {
                        HStack {
                            Text("Код комнаты")
                                .foregroundColor(.primary)
                            Spacer()
                            Text(copiedCode ? "Скопировано" : supabase.currentRoomCode)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .foregroundColor(copiedCode ? .green : .secondary)
                            Image(systemName: copiedCode ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 13))
                                .foregroundColor(copiedCode ? .green : .secondary)
                        }
                    }
                }

                // 4. Sync & SQL Helper
                Section(header: Text("Синхронизация")) {
                    HStack {
                        Text("Режим")
                        Spacer()
                        Text(supabase.isMockMode ? "Локальный (офлайн)" : "Supabase Cloud")
                            .foregroundColor(.secondary)
                    }

                    if !supabase.isMockMode {
                        HStack {
                            Text("Realtime")
                            Spacer()
                            Text(supabase.isRealtimeConnected ? "Подключен" : "Ожидание")
                                .foregroundColor(supabase.isRealtimeConnected ? .green : .secondary)
                        }

                        if supabase.hasNativeAuthorColumns == false {
                            Button {
                                UIPasteboard.general.string = authorMigrationSQL
                                copiedSQL = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                                    copiedSQL = false
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Колонки профилей в БД")
                                            .foregroundColor(.primary)
                                        Text("Опционально: скопировать SQL для таблицы events")
                                            .font(.system(size: 11))
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Text(copiedSQL ? "Скопировано" : "SQL")
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundColor(copiedSQL ? .green : .accentColor)
                                }
                            }
                        }
                    }

                    NavigationLink("Настройка Supabase") {
                        CloudSettingsView()
                    }
                }

                // 5. Widget Guide
                Section(
                    header: Text("Виджет"),
                    footer: Text("Зажмите экран блокировки или рабочий стол iPhone -> Изменить -> Добавить виджет -> TinyShareCal. Зажмите виджет, чтобы указать код комнаты.")
                ) {
                    HStack {
                        Text("Версия")
                        Spacer()
                        Text("1.1")
                            .foregroundColor(.secondary)
                    }
                }

                // 6. Logout
                Section {
                    Button(role: .destructive) {
                        showingLogoutAlert = true
                    } label: {
                        HStack {
                            Spacer()
                            Text("Выйти из комнаты")
                                .fontWeight(.medium)
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        dismiss()
                    }
                }
            }
            .alert("Выйти из комнаты?", isPresented: $showingLogoutAlert) {
                Button("Отмена", role: .cancel) {}
                Button("Выйти", role: .destructive) {
                    supabase.logout()
                    dismiss()
                }
            } message: {
                Text("Для возврата потребуется снова ввести код комнаты.")
            }
        }
    }

    // MARK: - Live Previews

    @ViewBuilder
    private var eventStylePreview: some View {
        let p1Color = supabase.profileColor.color
        let p2Color = AuthorColor.pink.color
        let p1Name = supabase.profileName

        VStack(spacing: 6) {
            switch supabase.eventDisplayStyle {
            case .strip:
                previewStripRow(time: "18:00", title: "Созвон по проекту", author: p1Name, color: p1Color)
                previewStripRow(time: "20:00", title: "Сходить на ужин", author: "Алина", color: p2Color)
            case .tinted:
                previewTintedRow(time: "18:00", title: "Созвон по проекту", author: p1Name, color: p1Color)
                previewTintedRow(time: "20:00", title: "Сходить на ужин", author: "Алина", color: p2Color)
            case .grouped:
                previewGroupedRow(initial: String(p1Name.prefix(1)).uppercased(), time: "18:00", title: "Созвон по проекту", author: p1Name, color: p1Color)
                previewGroupedRow(initial: "А", time: "20:00", title: "Сходить на ужин", author: "Алина", color: p2Color)
            }
        }
        .padding(.vertical, 4)
    }

    private func previewStripRow(time: String, title: String, author: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Text(time)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .frame(width: 40, alignment: .leading)
            RoundedRectangle(cornerRadius: 1.5)
                .fill(color)
                .frame(width: 3, height: 20)
            Text(title)
                .font(.system(size: 13))
                .lineLimit(1)
            Spacer()
            Text(author)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(color)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(color.opacity(0.12))
                .clipShape(Capsule())
        }
    }

    private func previewTintedRow(time: String, title: String, author: String, color: Color) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(color)
                .frame(width: 3, height: 20)
            Text(time)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
            Text(title)
                .font(.system(size: 13))
                .lineLimit(1)
            Spacer()
            Text(author)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(color.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func previewGroupedRow(initial: String, time: String, title: String, author: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(color.opacity(0.16))
                .frame(width: 24, height: 24)
                .overlay(
                    Text(initial)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(color)
                )
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text("\(author) • \(time)")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
    }

    private var dayLoadPreview: some View {
        let c1 = supabase.profileColor.color
        let c2 = AuthorColor.pink.color
        let c3 = Color(uiColor: .systemIndigo)

        return HStack(spacing: 0) {
            dayPreviewCell(day: "14", colors: [], label: "0 дел")
            dayPreviewCell(day: "15", colors: [c1], label: "1 дело")
            dayPreviewCell(day: "16", colors: [c1, c2], label: "2 дела")
            dayPreviewCell(day: "17", colors: [c1, c2, c3], label: "3+ дел")
        }
        .padding(.vertical, 4)
    }

    private func dayPreviewCell(day: String, colors: [Color], label: String) -> some View {
        VStack(spacing: 4) {
            DayLoadIndicatorCell(
                dayText: day,
                colors: colors,
                isSelected: false,
                isToday: false,
                style: supabase.dayLoadStyle,
                compact: true
            )
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct CloudSettingsView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var supabase = SupabaseManager.shared

    @State private var urlInput: String = SupabaseConfig.isConfigured ? SupabaseConfig.urlString : ""
    @State private var keyInput: String = SupabaseConfig.isConfigured ? SupabaseConfig.anonKey : ""

    var body: some View {
        Form {
            Section(
                header: Text("Параметры проекта Supabase"),
                footer: Text("Project URL и Publishable / anon public ключ из Project Settings на supabase.com.")
            ) {
                TextField("Project URL", text: $urlInput)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)

                TextField("Publishable / Anon Key", text: $keyInput)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }

            Section {
                Button("Сохранить и подключить") {
                    if urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        SupabaseConfig.clearCustomCredentials()
                    } else {
                        SupabaseConfig.saveCustomCredentials(url: urlInput, anonKey: keyInput)
                    }
                    supabase.reconfigureClient()
                    dismiss()
                }
                .fontWeight(.semibold)

                if SupabaseConfig.isConfigured {
                    Button("Сбросить пользовательские ключи", role: .destructive) {
                        SupabaseConfig.clearCustomCredentials()
                        urlInput = SupabaseConfig.isConfigured ? SupabaseConfig.urlString : ""
                        keyInput = SupabaseConfig.isConfigured ? SupabaseConfig.anonKey : ""
                        supabase.reconfigureClient()
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle("Supabase")
        .navigationBarTitleDisplayMode(.inline)
    }
}
