import Foundation

enum Installments {
    /// Cuota fija redondeada a pesos. La última cuota absorbe la diferencia del redondeo.
    static func amount(total: Int, count: Int) -> Int {
        guard count > 1 else { return total }
        return Int((Double(total) / Double(count)).rounded())
    }

    static func lastAmount(total: Int, count: Int) -> Int {
        guard count > 1 else { return total }
        return total - amount(total: total, count: count) * (count - 1)
    }
}

extension CreditCard {
    var displayName: String {
        lastFour.isEmpty ? name : "\(name) ••\(lastFour)"
    }

    var maskedNumber: String {
        lastFour.isEmpty ? "" : "•••• \(lastFour)"
    }

    func nextPaymentDate(from date: Date = .now) -> Date {
        DateHelpers.nextOccurrences(ofDay: paymentDay, from: date, count: 1).first ?? date
    }

    func nextCutoffDate(from date: Date = .now) -> Date {
        DateHelpers.nextOccurrences(ofDay: cutoffDay, from: date, count: 1).first ?? date
    }

    /// Suma aproximada de las cuotas que siguen corriendo este mes.
    func activeMonthlyInstallments(at date: Date = .now) -> Int {
        purchases
            .filter { $0.installments > 1 && $0.isInstallmentPlanActive(at: date) }
            .reduce(0) { $0 + $1.installmentAmount }
    }
}

extension Purchase {
    var source: PurchaseSource { PurchaseSource(rawValue: sourceRaw) ?? .manual }
    var othersAmount: Int { shares.reduce(0) { $0 + $1.amount } }
    var myAmount: Int { max(0, totalAmount - othersAmount) }
    var isShared: Bool { !shares.isEmpty }
    var installmentAmount: Int { Installments.amount(total: totalAmount, count: installments) }

    func isInstallmentPlanActive(at date: Date = .now) -> Bool {
        let elapsed = DateHelpers.monthsBetween(self.date, date)
        return elapsed >= 0 && elapsed < max(installments, 1)
    }

    var sharedNames: String {
        shares.compactMap { $0.person?.name }.sorted().joined(separator: ", ")
    }
}

extension PurchaseShare {
    var installmentAmount: Int {
        Installments.amount(total: amount, count: purchase?.installments ?? 1)
    }

    func setPaid(_ paid: Bool) {
        isPaid = paid
        paidAt = paid ? .now : nil
    }
}

extension Person {
    var pendingShares: [PurchaseShare] { shares.filter { !$0.isPaid } }
    var pendingBalance: Int { pendingShares.reduce(0) { $0 + $1.amount } }
    var paidTotal: Int { shares.filter(\.isPaid).reduce(0) { $0 + $1.amount } }

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first }.map { String($0) }.joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }
}

enum MerchantKey {
    static func make(_ merchant: String) -> String {
        merchant
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .uppercased()
            .filter { $0.isLetter || $0.isNumber }
    }
}
