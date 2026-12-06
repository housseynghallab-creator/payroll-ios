import SwiftUI
import SwiftData
import UIKit

/// The driver's own screen: their hours, days, pay and expenses for a
/// 2-week period, logging work, and sending their total for payment.
/// A driver only ever sees their own data.
struct DriverHomeView: View {
    @Environment(\.modelContext) private var modelContext

    var driver: Driver
    var onSignOut: () -> Void

    @State private var selectedPeriod = PayPeriod.current()
    @State private var selectedDays: Set<Date> = []
    @State private var logBasis: PayBasis = .hourly
    @State private var hoursText = ""
    @State private var daysText = "1"
    @State private var rateText = ""
    @State private var logMessage = ""

    @State private var expenseDate = Date()
    @State private var expenseCategory: ExpenseCategory = .gas
    @State private var expenseDetails = ""
    @State private var expenseAmountText = ""
    @State private var expenseMessage = ""

    @State private var showingSMSError = false

    private var periods: [PayPeriod] { PayPeriod.recent(count: 6) }

    private var periodTotals: PeriodTotals {
        totals(for: driver, period: selectedPeriod)
    }

    private var periodDays: [Date] {
        (0..<14).compactMap { offset in
            Calendar.current.date(byAdding: .day, value: offset, to: selectedPeriod.start)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(driver.name).font(.title3.bold())
                            Text("Truck \(driver.truckNumber)  ·  Route \(driver.routeNumber)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Sign out", action: onSignOut)
                    }
                }

                Section("Pay period") {
                    Picker("Pay period", selection: $selectedPeriod) {
                        ForEach(periods) { period in
                            Text(period.shortLabel).tag(period)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: selectedPeriod) { _, _ in
                        selectedDays = []
                        logMessage = ""
                    }
                }

                Section("This period") {
                    summaryRow("Hours worked", value: hoursString(periodTotals.hours))
                    summaryRow("Days worked", value: daysString(periodTotals.days))
                    summaryRow("Earned", value: money(periodTotals.earnedCents))
                    summaryRow("Expenses", value: money(periodTotals.expensesCents))
                    summaryRow("Paid", value: money(periodTotals.paidCents))
                    HStack {
                        Text("Still owed").bold()
                        Spacer()
                        Text(money(periodTotals.owedCents)).bold()
                    }
                }

                Section("Log days worked") {
                    dayGrid
                    Picker("Pay this work", selection: $logBasis) {
                        ForEach(PayBasis.allCases) { basis in
                            Text(basis.label).tag(basis)
                        }
                    }
                    .pickerStyle(.segmented)
                    if logBasis == .hourly {
                        TextField("Hours per day (no limit)", text: $hoursText)
                            .keyboardType(.decimalPad)
                    } else {
                        TextField("Days per date (usually 1)", text: $daysText)
                            .keyboardType(.decimalPad)
                    }
                    TextField("Rate (\(logBasis == .hourly ? "per hour" : "per day"))", text: $rateText)
                        .keyboardType(.decimalPad)
                    Button("Log selected days") {
                        logSelectedDays()
                    }
                    .disabled(selectedDays.isEmpty)
                    if !logMessage.isEmpty {
                        Text(logMessage).foregroundStyle(.secondary)
                    }
                }

                Section("Expenses") {
                    if driver.expenses.filter({ selectedPeriod.contains($0.date) }).isEmpty {
                        Text("No expenses this period.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(driver.expenses.filter { selectedPeriod.contains($0.date) }
                        .sorted(by: { $0.date > $1.date })) { expense in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(expense.category.rawValue).bold()
                                if !expense.details.isEmpty {
                                    Text(expense.details)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Text(expense.date, style: .date)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(money(expense.amountCents))
                        }
                    }
                    .onDelete { indexSet in
                        deleteExpenses(at: indexSet)
                    }
                    DatePicker("Date", selection: $expenseDate, displayedComponents: .date)
                    Picker("Category", selection: $expenseCategory) {
                        ForEach(ExpenseCategory.allCases) { category in
                            Text(category.rawValue).tag(category)
                        }
                    }
                    TextField("What was the spending for?", text: $expenseDetails)
                    TextField("Amount", text: $expenseAmountText)
                        .keyboardType(.decimalPad)
                    Button("Add expense") {
                        addExpense()
                    }
                    .disabled(expenseAmountText.isEmpty)
                    if !expenseMessage.isEmpty {
                        Text(expenseMessage).foregroundStyle(.secondary)
                    }
                }

                Section("Payments received") {
                    if driver.payments.filter({ selectedPeriod.contains($0.date) }).isEmpty {
                        Text("No payments this period.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(driver.payments.filter { selectedPeriod.contains($0.date) }
                        .sorted(by: { $0.date > $1.date })) { payment in
                        HStack {
                            Text(payment.date, style: .date)
                            Spacer()
                            Text(money(payment.amountCents))
                        }
                    }
                }

                Section {
                    Button("Send total for payment") {
                        sendTotalByTextMessage()
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity, alignment: .center)
                    Text("Opens your Messages app with the total for this period already written, ready to send to the person in charge of payment.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .alert("Could not open Messages", isPresented: $showingSMSError) {
                    Button("OK", role: .cancel) { }
                } message: {
                    Text("Copy this total instead: \(money(periodTotals.owedCents)) owed for \(selectedPeriod.label).")
                }
            }
            .navigationTitle("My pay")
            .onAppear {
                logBasis = driver.payBasis
                rateText = centsToMoneyInput(driver.rateCents)
            }
        }
    }

    // MARK: - Day grid

    private var dayGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
            ForEach(periodDays, id: \.self) { day in
                let dayStart = Calendar.current.startOfDay(for: day)
                let isSelected = selectedDays.contains(dayStart)
                let isFuture = dayStart > Calendar.current.startOfDay(for: Date())
                Button {
                    if isSelected {
                        selectedDays.remove(dayStart)
                    } else {
                        selectedDays.insert(dayStart)
                    }
                } label: {
                    Text("\(Calendar.current.component(.day, from: day))")
                        .font(.callout)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(isSelected ? Color.accentColor : Color(.systemGray6))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .disabled(isFuture)
                .opacity(isFuture ? 0.4 : 1.0)
            }
        }
    }

    // MARK: - Actions

    private func logSelectedDays() {
        guard !selectedDays.isEmpty else { return }
        guard let rateCents = moneyInputToCents(rateText), rateCents > 0 else {
            logMessage = "Enter a valid rate."
            return
        }
        if logBasis == .hourly {
            guard let hours = Double(hoursText), hours > 0 else {
                logMessage = "Enter the hours worked per day."
                return
            }
            for day in selectedDays {
                let entry = WorkEntry(date: day, hours: hours, days: 0,
                                      payBasis: .hourly, rateCents: rateCents, driver: driver)
                modelContext.insert(entry)
            }
            logMessage = "Logged \(selectedDays.count) day(s) at \(hours) hours each."
        } else {
            guard let days = Double(daysText), days > 0 else {
                logMessage = "Enter the number of days."
                return
            }
            for day in selectedDays {
                let entry = WorkEntry(date: day, hours: 0, days: days,
                                      payBasis: .daily, rateCents: rateCents, driver: driver)
                modelContext.insert(entry)
            }
            logMessage = "Logged \(selectedDays.count) date(s) at \(days) day(s) each."
        }
        do {
            try modelContext.save()
        } catch {
            logMessage = "Could not save. Try again."
            return
        }
        selectedDays = []
    }

    private func addExpense() {
        guard let amountCents = moneyInputToCents(expenseAmountText), amountCents > 0 else {
            expenseMessage = "Enter a valid amount."
            return
        }
        let expense = Expense(date: expenseDate, category: expenseCategory,
                              details: expenseDetails.trimmingCharacters(in: .whitespaces),
                              amountCents: amountCents, driver: driver)
        modelContext.insert(expense)
        do {
            try modelContext.save()
        } catch {
            expenseMessage = "Could not save. Try again."
            return
        }
        expenseDetails = ""
        expenseAmountText = ""
        expenseMessage = "Expense added."
    }

    private func deleteExpenses(at indexSet: IndexSet) {
        let periodExpenses = driver.expenses.filter { selectedPeriod.contains($0.date) }
            .sorted(by: { $0.date > $1.date })
        for index in indexSet {
            modelContext.delete(periodExpenses[index])
        }
        try? modelContext.save()
    }

    private func sendTotalByTextMessage() {
        let t = periodTotals
        let lines = [
            "Pay request — \(driver.name) (Route \(driver.routeNumber), Truck \(driver.truckNumber))",
            "Period: \(selectedPeriod.label)",
            "Hours: \(hoursString(t.hours))",
            "Days: \(daysString(t.days))",
            "Earned: \(money(t.earnedCents))",
            "Expenses: \(money(t.expensesCents))",
            "Paid: \(money(t.paidCents))",
            "Total owed: \(money(t.owedCents))",
        ]
        let body = lines.joined(separator: "\n")
        guard let encoded = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "sms:&body=\(encoded)") else {
            showingSMSError = true
            return
        }
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            showingSMSError = true
        }
    }

    // MARK: - Formatting helpers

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
