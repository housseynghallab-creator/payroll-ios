import Foundation
import SwiftData

/// How a driver is paid: a rate per hour worked, or a rate per day worked.
enum PayBasis: String, Codable, CaseIterable, Identifiable {
    case hourly
    case daily

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hourly: return "Per hour"
        case .daily: return "Per day"
        }
    }
}

/// Expense category chosen from the dropdown when a driver logs an expense.
enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case gas = "Gas"
    case other = "Other"

    var id: String { rawValue }
}

@Model
final class Driver {
    var name: String
    /// The driver's 3-digit route number. This is also the driver's PIN
    /// for signing in to the Driver view. Unique across drivers.
    var routeNumber: String
    var phone: String
    var email: String
    var truckNumber: String
    var payBasisRaw: String
    /// Rate in cents: per hour when payBasis is .hourly, per day when .daily.
    var rateCents: Int
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \WorkEntry.driver)
    var workEntries: [WorkEntry] = []
    @Relationship(deleteRule: .cascade, inverse: \Expense.driver)
    var expenses: [Expense] = []
    @Relationship(deleteRule: .cascade, inverse: \Payment.driver)
    var payments: [Payment] = []

    init(name: String, routeNumber: String, phone: String, email: String,
         truckNumber: String, payBasis: PayBasis, rateCents: Int) {
        self.name = name
        self.routeNumber = routeNumber
        self.phone = phone
        self.email = email
        self.truckNumber = truckNumber
        self.payBasisRaw = payBasis.rawValue
        self.rateCents = rateCents
        self.createdAt = Date()
    }

    var payBasis: PayBasis {
        get { PayBasis(rawValue: payBasisRaw) ?? .hourly }
        set { payBasisRaw = newValue.rawValue }
    }
}

@Model
final class WorkEntry {
    var date: Date
    /// Hours worked on this date. No upper limit.
    var hours: Double
    /// Days worked on this date (usually 1). Used when paid per day.
    var days: Double
    var payBasisRaw: String
    /// Rate in cents that applied to this entry (per hour or per day).
    var rateCents: Int
    var driver: Driver?

    init(date: Date, hours: Double, days: Double, payBasis: PayBasis, rateCents: Int, driver: Driver? = nil) {
        self.date = date
        self.hours = hours
        self.days = days
        self.payBasisRaw = payBasis.rawValue
        self.rateCents = rateCents
        self.driver = driver
    }

    var payBasis: PayBasis { PayBasis(rawValue: payBasisRaw) ?? .hourly }

    /// Amount earned for this entry, in cents.
    var amountCents: Int {
        switch payBasis {
        case .hourly: return Int((hours * Double(rateCents)).rounded())
        case .daily: return Int((days * Double(rateCents)).rounded())
        }
    }
}

@Model
final class Expense {
    var date: Date
    var categoryRaw: String
    /// Free text describing what the money was spent on.
    var details: String
    var amountCents: Int
    var driver: Driver?

    init(date: Date, category: ExpenseCategory, details: String, amountCents: Int, driver: Driver? = nil) {
        self.date = date
        self.categoryRaw = category.rawValue
        self.details = details
        self.amountCents = amountCents
        self.driver = driver
    }

    var category: ExpenseCategory { ExpenseCategory(rawValue: categoryRaw) ?? .other }
}

@Model
final class Payment {
    var date: Date
    var amountCents: Int
    var driver: Driver?

    init(date: Date, amountCents: Int, driver: Driver? = nil) {
        self.date = date
        self.amountCents = amountCents
        self.driver = driver
    }
}
