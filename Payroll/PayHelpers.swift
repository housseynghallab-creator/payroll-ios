import Foundation
import CryptoKit

// MARK: - Pay periods
//
// Pay periods are 2 weeks long, anchored on Dec 5, 2026 (the last payment
// date). Period 0 is Dec 5-18, 2026; period 1 is Dec 19, 2026-Jan 1, 2027,
// and so on. Every date belongs to exactly one period.

let payAnchorDate: Date = {
    var components = DateComponents()
    components.year = 2026
    components.month = 12
    components.day = 5
    return Calendar.current.date(from: components) ?? Date()
}()

struct PayPeriod: Identifiable, Hashable {
    let index: Int

    var start: Date {
        Calendar.current.date(byAdding: .day, value: index * 14,
                              to: Calendar.current.startOfDay(for: payAnchorDate))!
    }

    var end: Date {
        Calendar.current.date(byAdding: .day, value: 13, to: start)!
    }

    var id: Int { index }

    var label: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return "\(formatter.string(from: start)) – \(formatter.string(from: end))"
    }

    var shortLabel: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return "\(formatter.string(from: start)) – \(formatter.string(from: end))"
    }

    static func index(for date: Date) -> Int {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day],
                                           from: calendar.startOfDay(for: payAnchorDate),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        if days >= 0 { return days / 14 }
        return -((-days + 13) / 14)
    }

    static func current() -> PayPeriod {
        PayPeriod(index: index(for: Date()))
    }

    /// The current period and the `count - 1` periods before it, newest first.
    static func recent(count: Int) -> [PayPeriod] {
        let currentIndex = current().index
        return (0..<count).map { PayPeriod(index: currentIndex - $0) }
    }

    func contains(_ date: Date) -> Bool {
        PayPeriod.index(for: date) == index
    }
}

struct PeriodTotals {
    var hours: Double = 0
    var days: Double = 0
    var earnedCents: Int = 0
    var expensesCents: Int = 0
    var paidCents: Int = 0

    /// What the driver is still owed for the period:
    /// work earned + expenses, minus payments already made.
    var owedCents: Int { earnedCents + expensesCents - paidCents }
}

func totals(for driver: Driver, period: PayPeriod) -> PeriodTotals {
    var result = PeriodTotals()
    for entry in driver.workEntries where period.contains(entry.date) {
        result.hours += entry.hours
        result.days += entry.days
        result.earnedCents += entry.amountCents
    }
    for expense in driver.expenses where period.contains(expense.date) {
        result.expensesCents += expense.amountCents
    }
    for payment in driver.payments where period.contains(payment.date) {
        result.paidCents += payment.amountCents
    }
    return result
}

func totalOwedAcrossPeriods(for driver: Driver) -> Int {
    let earned = driver.workEntries.reduce(0) { $0 + $1.amountCents }
    let expenses = driver.expenses.reduce(0) { $0 + $1.amountCents }
    let paid = driver.payments.reduce(0) { $0 + $1.amountCents }
    return earned + expenses - paid
}

// MARK: - Money

func money(_ cents: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .currency
    formatter.locale = Locale(identifier: "en_CA")
    formatter.currencyCode = "CAD"
    return formatter.string(from: NSNumber(value: Double(cents) / 100.0)) ?? "$\(Double(cents) / 100.0)"
}

/// Parses a dollars-and-cents text field ("25", "25.50", "$25.50") into cents.
func moneyInputToCents(_ text: String) -> Int? {
    let cleaned = text
        .replacingOccurrences(of: "$", with: "")
        .replacingOccurrences(of: ",", with: "")
        .trimmingCharacters(in: .whitespaces)
    guard let value = Double(cleaned), value >= 0 else { return nil }
    return Int((value * 100).rounded())
}

func centsToMoneyInput(_ cents: Int) -> String {
    let value = Double(cents) / 100.0
    if value.truncatingRemainder(dividingBy: 1) == 0 {
        return String(format: "%.0f", value)
    }
    return String(format: "%.2f", value)
}

// MARK: - Admin PIN
//
// The admin (person in charge of payment) sets a 4-6 digit PIN the first
// time the Admin tab is opened. Only the SHA-256 hash is stored, in
// UserDefaults. The Admin view must never be shown without a verified PIN.

enum AdminPIN {
    private static let storageKey = "payroll.adminPinHash"
    private static let salt = "payroll-admin-pin-v1"

    static var isSet: Bool {
        UserDefaults.standard.string(forKey: storageKey) != nil
    }

    static func hash(_ pin: String) -> String {
        let data = Data((salt + pin).utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func set(pin: String) {
        UserDefaults.standard.set(hash(pin), forKey: storageKey)
    }

    static func verify(_ pin: String) -> Bool {
        guard let stored = UserDefaults.standard.string(forKey: storageKey) else { return false }
        return stored == hash(pin)
    }

    static func isValidFormat(_ pin: String) -> Bool {
        pin.count >= 4 && pin.count <= 6 && pin.allSatisfy(\.isNumber)
    }
}
