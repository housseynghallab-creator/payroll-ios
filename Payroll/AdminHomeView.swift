import SwiftUI
import SwiftData

/// Admin home: the full driver list with details, the "Who got paid"
/// report per 2-week period, adding/editing drivers, and changing the
/// Admin PIN. Only reachable after entering the Admin PIN.
struct AdminHomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Driver.name) private var drivers: [Driver]
    @Query(sort: \Payment.date, order: .reverse) private var payments: [Payment]

    @State private var showingAddDriver = false
    @State private var selectedDriver: Driver?
    @State private var showingChangePIN = false
    @State private var currentPeriod = PayPeriod.current()

    var onLock: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("Pay period") {
                    Picker("Pay period", selection: $currentPeriod) {
                        ForEach(PayPeriod.recent(count: 6)) { period in
                            Text(period.shortLabel).tag(period)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section("Drivers") {
                    if drivers.isEmpty {
                        Text("No drivers yet. Tap Add driver to add the first one.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(drivers) { driver in
                        let t = totals(for: driver, period: currentPeriod)
                        Button {
                            selectedDriver = driver
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(driver.name).bold()
                                    Text("Route \(driver.routeNumber)  ·  Truck \(driver.truckNumber)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Text(driver.payBasis.label + " · " + money(driver.rateCents))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(money(t.owedCents)).bold()
                                    Text("owed").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section("Who got paid") {
                    let report = payReport()
                    if report.isEmpty {
                        Text("No payments recorded yet.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(report, id: \.period.index) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.period.label).bold()
                            ForEach(entry.lines, id: \.self) { line in
                                Text(line).font(.subheadline)
                            }
                        }
                    }
                }

                Section {
                    Button("Change Admin PIN") {
                        showingChangePIN = true
                    }
                }
            }
            .navigationTitle("Admin")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Lock", action: onLock)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add driver") {
                        showingAddDriver = true
                    }
                }
            }
            .sheet(isPresented: $showingAddDriver) {
                DriverFormView(driver: nil)
            }
            .sheet(item: $selectedDriver) { driver in
                DriverDetailView(driver: driver)
            }
            .sheet(isPresented: $showingChangePIN) {
                ChangeAdminPINView()
            }
        }
    }

    // MARK: - Pay report

    private struct ReportEntry {
        let period: PayPeriod
        let lines: [String]
    }

    private func payReport() -> [ReportEntry] {
        var byPeriod: [Int: [String: Int]] = [:]
        for payment in payments {
            let index = PayPeriod.index(for: payment.date)
            let name = payment.driver?.name ?? "Unknown driver"
            byPeriod[index, default: [:]][name, default: 0] += payment.amountCents
        }
        return byPeriod.keys.sorted(by: >).map { index in
            let period = PayPeriod(index: index)
            let lines = byPeriod[index]!.keys.sorted().map { name in
                "\(name) — paid \(money(byPeriod[index]![name]!))"
            }
            return ReportEntry(period: period, lines: lines)
        }
    }
}

/// Admin view of one driver: work log, expenses, payments, and recording
/// a payment (with a "fill in full amount owed" shortcut).
struct DriverDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var driver: Driver

    @State private var selectedPeriod = PayPeriod.current()
    @State private var paymentAmountText = ""
    @State private var paymentDate = Date()
    @State private var paymentMessage = ""
    @State private var showingEditDriver = false
    @State private var showingDeleteConfirm = false

    private var periodTotals: PeriodTotals {
        totals(for: driver, period: selectedPeriod)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(driver.name).font(.title3.bold())
                            Text("Route \(driver.routeNumber)  ·  Truck \(driver.truckNumber)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text("\(driver.payBasis.label) · \(money(driver.rateCents))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if !driver.phone.isEmpty {
                                Text(driver.phone).font(.subheadline)
                            }
                            if !driver.email.isEmpty {
                                Text(driver.email).font(.subheadline)
                            }
                        }
                        Spacer()
                    }
                }

                Section("Pay period") {
                    Picker("Pay period", selection: $selectedPeriod) {
                        ForEach(PayPeriod.recent(count: 6)) { period in
                            Text(period.shortLabel).tag(period)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section("This period") {
                    summaryRow("Earned", value: money(periodTotals.earnedCents))
                    summaryRow("Expenses", value: money(periodTotals.expensesCents))
                    summaryRow("Paid", value: money(periodTotals.paidCents))
                    HStack {
                        Text("Still owed").bold()
                        Spacer()
                        Text(money(periodTotals.owedCents)).bold()
                    }
                }

                Section("Work log") {
                    let entries = driver.workEntries.filter { selectedPeriod.contains($0.date) }
                        .sorted(by: { $0.date > $1.date })
                    if entries.isEmpty {
                        Text("No work logged this period.").foregroundStyle(.secondary)
                    }
                    ForEach(entries) { entry in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(entry.date, style: .date)
                                Text(entry.payBasis == .hourly
                                     ? "\(hoursString(entry.hours)) hours @ \(money(entry.rateCents))/hr"
                                     : "\(daysString(entry.days)) day(s) @ \(money(entry.rateCents))/day")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(money(entry.amountCents))
                        }
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                            modelContext.delete(entries[index])
                        }
                        try? modelContext.save()
                    }
                }

                Section("Expenses") {
                    let expenses = driver.expenses.filter { selectedPeriod.contains($0.date) }
                        .sorted(by: { $0.date > $1.date })
                    if expenses.isEmpty {
                        Text("No expenses this period.").foregroundStyle(.secondary)
                    }
                    ForEach(expenses) { expense in
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(expense.category.rawValue) — \(expense.details.isEmpty ? "No details" : expense.details)")
                                Text(expense.date, style: .date)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(money(expense.amountCents))
                        }
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                            modelContext.delete(expenses[index])
                        }
                        try? modelContext.save()
                    }
                }

                Section("Record a payment") {
                    DatePicker("Date", selection: $paymentDate, displayedComponents: .date)
                    TextField("Amount", text: $paymentAmountText)
                        .keyboardType(.decimalPad)
                    Button("Fill in full amount owed") {
                        paymentAmountText = centsToMoneyInput(max(periodTotals.owedCents, 0))
                    }
                    Button("Record payment") {
                        recordPayment()
                    }
                    .disabled(paymentAmountText.isEmpty)
                    if !paymentMessage.isEmpty {
                        Text(paymentMessage).foregroundStyle(.secondary)
                    }
                    let payments = driver.payments.filter { selectedPeriod.contains($0.date) }
                        .sorted(by: { $0.date > $1.date })
                    if !payments.isEmpty {
                        ForEach(payments) { payment in
                            HStack {
                                Text(payment.date, style: .date)
                                Spacer()
                                Text(money(payment.amountCents))
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                modelContext.delete(payments[index])
                            }
                            try? modelContext.save()
                        }
                    }
                }

                Section {
                    Button("Edit driver") {
                        showingEditDriver = true
                    }
                    Button("Delete driver", role: .destructive) {
                        showingDeleteConfirm = true
                    }
                }
            }
            .navigationTitle(driver.name)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $showingEditDriver) {
                DriverFormView(driver: driver)
            }
            .alert("Delete this driver?", isPresented: $showingDeleteConfirm) {
                Button("Delete", role: .destructive) {
                    modelContext.delete(driver)
                    try? modelContext.save()
                    dismiss()
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This also deletes all of \(driver.name)'s work, expenses and payments.")
            }
        }
    }

    private func recordPayment() {
        guard let amountCents = moneyInputToCents(paymentAmountText), amountCents > 0 else {
            paymentMessage = "Enter a valid amount."
            return
        }
        let payment = Payment(date: paymentDate, amountCents: amountCents, driver: driver)
        modelContext.insert(payment)
        do {
            try modelContext.save()
        } catch {
            paymentMessage = "Could not save. Try again."
            return
        }
        paymentAmountText = ""
        paymentMessage = "Payment recorded."
    }

    private func summaryRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
        }
    }

    private func hoursString(_ hours: Double) -> String {
        hours.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", hours)
            : String(format: "%.2f", hours)
    }

    private func daysString(_ days: Double) -> String {
        days.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", days)
            : String(format: "%.2f", days)
    }
}

/// Change the Admin PIN from inside the Admin view (old PIN required).
struct ChangeAdminPINView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var oldPin = ""
    @State private var newPin = ""
    @State private var confirmPin = ""
    @State private var message = ""
    @State private var done = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Current Admin PIN", text: $oldPin)
                        .keyboardType(.numberPad)
                    SecureField("New Admin PIN (4-6 digits)", text: $newPin)
                        .keyboardType(.numberPad)
                        .onChange(of: newPin) { _, newValue in
                            newPin = String(newValue.filter(\.isNumber).prefix(6))
                        }
                    SecureField("Confirm new Admin PIN", text: $confirmPin)
                        .keyboardType(.numberPad)
                        .onChange(of: confirmPin) { _, newValue in
                            confirmPin = String(newValue.filter(\.isNumber).prefix(6))
                        }
                    if !message.isEmpty {
                        Text(message).foregroundStyle(done ? .green : .red)
                    }
                }
                Button("Change PIN") {
                    guard AdminPIN.verify(oldPin) else {
                        message = "Current PIN is wrong."
                        return
                    }
                    guard AdminPIN.isValidFormat(newPin) else {
                        message = "The new PIN must be 4 to 6 digits."
                        return
                    }
                    guard newPin == confirmPin else {
                        message = "The two new PINs do not match."
                        return
                    }
                    AdminPIN.set(pin: newPin)
                    message = "Admin PIN changed."
                    done = true
                }
                .disabled(oldPin.isEmpty || newPin.isEmpty || confirmPin.isEmpty)
            }
            .navigationTitle("Change Admin PIN")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
