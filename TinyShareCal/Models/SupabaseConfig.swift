import Foundation

enum SupabaseConfig {
    // Вставьте сюда ваши ключи из Supabase Dashboard (Project Settings -> API),
    // либо укажите их прямо в приложении (Настройки -> Подключение к облаку).
    static let defaultURLString = "https://lbnnqbngpowtmubahqif.supabase.co"
    static let defaultAnonKey = "sb_publishable_LY6d28bk4ih9cN-1faEKyA_NCKImyk9"

    static let appGroupIdentifier = "group.com.tinysharecal.app"

    private static let customURLKey = "custom_supabase_url"
    private static let customAnonKeyKey = "custom_supabase_anon_key"

    static var urlString: String {
        let saved = UserDefaults.standard.string(forKey: customURLKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let raw = saved.isEmpty ? defaultURLString : saved
        return normalizeBaseURL(raw)
    }

    private static func normalizeBaseURL(_ raw: String) -> String {
        var result = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while result.hasSuffix("/") {
            result.removeLast()
        }
        if result.hasSuffix("/rest/v1") {
            result = String(result.dropLast("/rest/v1".count))
        }
        return result
    }

    static var anonKey: String {
        let saved = UserDefaults.standard.string(forKey: customAnonKeyKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? defaultAnonKey : saved
    }

    static var isConfigured: Bool {
        !urlString.contains("YOUR_PROJECT_ID") &&
        !anonKey.contains("YOUR_SUPABASE_ANON_KEY") &&
        URL(string: urlString) != nil &&
        !anonKey.isEmpty
    }

    static func saveCustomCredentials(url: String, anonKey: String) {
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = anonKey.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(trimmedURL, forKey: customURLKey)
        UserDefaults.standard.set(trimmedKey, forKey: customAnonKeyKey)
    }

    static func clearCustomCredentials() {
        UserDefaults.standard.removeObject(forKey: customURLKey)
        UserDefaults.standard.removeObject(forKey: customAnonKeyKey)
    }
}
