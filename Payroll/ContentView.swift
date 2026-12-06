import SwiftUI
import SwiftData

struct ContentView: View {
    @State private var screen: Screen = .roles
    @State private var signedInDriver: Driver?

    private enum Screen {
        case roles
        case driverSignIn
        case driverHome
        case adminGate
        case adminHome
    }

    var body: some View {
        Group {
            switch screen {
            case .roles:
                rolePicker
            case .driverSignIn:
                DriverSignInView(
                    onSignedIn: { driver in
                        signedInDriver = driver
                        screen = .driverHome
                    },
                    onBack: { screen = .roles }
                )
            case .driverHome:
                if let driver = signedInDriver {
                    DriverHomeView(
                        driver: driver,
                        onSignOut: {
                            signedInDriver = nil
                            screen = .roles
                        }
                    )
                } else {
                    rolePicker
                }
            case .adminGate:
                AdminGateView(
                    onUnlocked: { screen = .adminHome },
                    onBack: { screen = .roles }
                )
            case .adminHome:
                AdminHomeView(onLock: { screen = .roles })
            }
        }
    }

    private var rolePicker: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                Text("Payroll")
                    .font(.largeTitle.bold())
                Text("Hours and pay tracker for drivers")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
                Button("I'm a Driver") {
                    screen = .driverSignIn
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                Button("Admin") {
                    screen = .adminGate
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                Spacer()
            }
            .padding()
        }
    }
}
