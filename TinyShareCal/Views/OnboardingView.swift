import SwiftUI

struct OnboardingView: View {
    @ObservedObject var supabase = SupabaseManager.shared
    @State private var inputCode: String = ""
    @State private var nameInput: String = UserProfileStore.hasCustomName ? UserProfileStore.name : ""
    @State private var selectedColor: AuthorColor = UserProfileStore.color

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Image(systemName: "calendar")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("TinyShareCal")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(.primary)
                        }
                        .padding(.bottom, 2)

                        Text("Совместный календарь для двоих с цветами профилей и виджетами.")
                            .font(.system(size: 15, weight: .regular))
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 8)
                }

                Section(
                    header: Text("Ваш профиль"),
                    footer: Text("Ваши записи в общем календаре и виджете будут отмечаться выбранным именем и цветом.")
                ) {
                    TextField("Имя", text: $nameInput)
                        .textInputAutocapitalization(.words)

                    HStack(spacing: 12) {
                        Text("Цвет")
                            .foregroundColor(.primary)
                        Spacer()
                        ForEach(AuthorColor.allCases) { item in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                selectedColor = item
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(item.color)
                                        .frame(width: 24, height: 24)
                                    if selectedColor == item {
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

                Section(
                    header: Text("Общая комната"),
                    footer: Text("Введите одинаковый код на двух устройствах, чтобы связать календари.")
                ) {
                    TextField("Код комнаты", text: $inputCode)
                        .font(.system(size: 16, weight: .medium, design: .monospaced))
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)

                    if let error = supabase.errorMessage {
                        Text(error)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundColor(.red)
                    }

                    Button {
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        let cleanedName = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        supabase.profileName = cleanedName.isEmpty ? "Я" : cleanedName
                        supabase.profileColor = selectedColor
                        Task {
                            await supabase.joinOrCreateRoom(code: inputCode)
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if supabase.isLoading {
                                ProgressView()
                            } else {
                                Text("Войти в комнату")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(inputCode.trimmingCharacters(in: .whitespaces).isEmpty ? .secondary : .primary)
                            }
                            Spacer()
                        }
                    }
                    .disabled(inputCode.trimmingCharacters(in: .whitespaces).isEmpty || supabase.isLoading)
                }

                Section {
                    NavigationLink {
                        CloudSettingsView()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "icloud")
                                .font(.system(size: 18))
                                .foregroundColor(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Синхронизация Supabase")
                                    .font(.system(size: 14, weight: .medium))
                                Text(supabase.isMockMode ? "Локальный режим" : "Подключено к облаку")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Добро пожаловать")
        }
    }
}
