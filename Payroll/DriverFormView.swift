import SwiftUI
import SwiftData

/// Add or edit a driver. Admin only. The route number is exactly 3 digits,
/// is the driver's sign-in PIN, and must be unique. Only the admin can
/// change it.
struct DriverFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Driver.name) private var drivers: [Driver]

    var driver: Driver?

    @State private var name = ""
    @State private var routeNumber = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var truckNumber = ""
    @State private var payBasis: PayBasis = .hourly
    @State private var rateText = ""
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Driver") {
                    TextField("Name", text: $name)
                    TextField("Route number (3 digits — this is the driver's PIN)", text: $routeNumber)
                        .keyboardType(.numberPad)
                        .onChange(of: routeNumber) { _, newValue in
                            routeNumber = String(newValue.filter(\.isNumber).prefix(3))
                        }
                    TextField("Phone number", text: $phone)
                        .keyboardType(.phonePad)
                    TextField("Email address", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    TextField("Truck number", text: $truckNumber)
                }
                Section("Pay") {
                    Picker("Paid by", selection: $payBasis) {
                        ForEach(PayBasis.allCases) { basis in
                            Text(basis.label).tag(basis)
                        }
                    }
                    .pickerStyle(.segmented)
                    TextField("Rate (\(payBasis == .hourly ? "per hour" : "per day"))", text: $rateText)
                        .keyboardType(.decimalPad)
                }
                if !errorMessage.isEmpty {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
                Section {
                    Button(driver == nil ? "Save driver" : "Save changes") {
                        save()
                    }
                }
            }
            .navigationTitle(driver == nil ? "New driver" : "Edit driver")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                if let driver {
                    name = driver.name
                    routeNumber = driver.routeNumber
                    phone = driver.phone
                    email = driver.email
                    truckNumber = driver.truckNumber
                    payBasis = driver.payBasis
                    rateText = centsToMoneyInput(driver.rateCents)
                }
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else {
            errorMessage = "Enter the driver's name."
            return
        }
        guard routeNumber.count == 3 else {
            errorMessage = "The route number must be exactly 3 digits."
            return
        }
        let taken = drivers.contains { other in
            other.routeNumber == routeNumber && other.id != driver?.id
        }
        if taken {
            errorMessage = "That route number is already used by another driver."
            return
        }
        guard let rateCents = moneyInputToCents(rateText), rateCents > 0 else {
            errorMessage = "Enter a valid rate."
            return
        }
        if let driver {
            driver.name = trimmedName
            driver.routeNumber = routeNumber
            driver.phone = phone.trimmingCharacters(in: .whitespaces)
            driver.email = email.trimmingCharacters(in: .whitespaces)
            driver.truckNumber = truckNumber.trimmingCharacters(in: .whitespaces)
            driver.payBasis = payBasis
            driver.rateCents = rateCents
        } else {
            let newDriver = Driver(
                name: trimmedName,
                routeNumber: routeNumber,
                phone: phone.trimmingCharacters(in: .whitespaces),
                email: email.trimmingCharacters(in: .whitespaces),
                truckNumber: truckNumber.trimmingCharacters(in: .whitespaces),
                payBasis: payBasis,
                rateCents: rateCents
            )
            modelContext.insert(newDriver)
        }
        do {
            try modelContext.save()
        } catch {
            errorMessage = "Could not save. Try again."
            return
        }
        dismiss()
    }
}
