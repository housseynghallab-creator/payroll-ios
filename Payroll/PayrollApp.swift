import SwiftUI
import SwiftData

@main
struct PayrollApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Driver.self, WorkEntry.self, Expense.self, Payment.self])
    }
}
