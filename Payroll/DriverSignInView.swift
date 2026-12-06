import SwiftUI
import SwiftData

/// Driver sign-in: the driver types their 3-digit route number (their PIN)
/// and sees only their own information. The driver list is never shown here.
struct DriverSignInView: View {
    @Query(sort: \Driver.name) private var drivers: [Driver]

    @State private var route = ""
    @State private var errorMessage = ""

    var onSignedIn: (Driver) -> Void
    var onBack: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Enter your 3-digit route number to see your pay.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    TextField("Route number", text: $route)
                        .keyboardType(.numberPad)
                        .onChange(of: route) { _, newValue in
                            route = String(newValue.filter(\.isNumber).prefix(3))
                        }
                    if !errorMessage.isEmpty {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
                Button("Continue") {
                    if let driver = drivers.first(where: { $0.routeNumber == route }) {
                        onSignedIn(driver)
                    } else {
                        errorMessage = "No driver with route number \(route). Check the number and try again."
                    }
                }
                .disabled(route.count != 3)
            }
            .navigationTitle("Driver sign-in")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back", action: onBack)
                }
            }
        }
    }
}
