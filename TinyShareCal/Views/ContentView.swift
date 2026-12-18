import SwiftUI

struct ContentView: View {
    @ObservedObject var supabase = SupabaseManager.shared

    var body: some View {
        Group {
            if supabase.currentCalendarId != nil {
                CalendarView()
            } else {
                OnboardingView()
            }
        }
    }
}
