import SwiftUI

/// The Admin tab is locked behind a PIN. The first time anyone opens it,
/// the person in charge of payment sets their own 4-6 digit PIN. After
/// that, the PIN must be entered every time. Drivers can never open Admin.
struct AdminGateView: View {
    @State private var pin = ""
    @State private var confirmPin = ""
    @State private var errorMessage = ""
    @State private var isSettingUp = !AdminPIN.isSet

    var onUnlocked: () -> Void
    var onBack: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if isSettingUp {
                        Text("Set an Admin PIN (4-6 digits). Only the person in charge of payment should know it. You will need it every time you open Admin.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        SecureField("New Admin PIN", text: $pin)
                            .keyboardType(.numberPad)
                            .onChange(of: pin) { _, newValue in
                                pin = String(newValue.filter(\.isNumber).prefix(6))
                            }
                        SecureField("Confirm Admin PIN", text: $confirmPin)
                            .keyboardType(.numberPad)
                            .onChange(of: confirmPin) { _, newValue in
                                confirmPin = String(newValue.filter(\.isNumber).prefix(6))
                            }
                    } else {
                        Text("Enter the Admin PIN to open the Admin view.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        SecureField("Admin PIN", text: $pin)
                            .keyboardType(.numberPad)
                            .onChange(of: pin) { _, newValue in
                                pin = String(newValue.filter(\.isNumber).prefix(6))
                            }
                    }
                    if !errorMessage.isEmpty {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
                Button(isSettingUp ? "Set Admin PIN" : "Unlock Admin") {
                    if isSettingUp {
                        guard AdminPIN.isValidFormat(pin) else {
                            errorMessage = "The PIN must be 4 to 6 digits."
                            return
                        }
                        guard pin == confirmPin else {
                            errorMessage = "The two PINs do not match."
                            return
                        }
                        AdminPIN.set(pin: pin)
                        onUnlocked()
                    } else {
                        if AdminPIN.verify(pin) {
                            onUnlocked()
                        } else {
                            errorMessage = "Wrong PIN. Try again."
                        }
                    }
                }
                .disabled(pin.isEmpty || (isSettingUp && confirmPin.isEmpty))
            }
            .navigationTitle("Admin")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back", action: onBack)
                }
            }
        }
    }
}
