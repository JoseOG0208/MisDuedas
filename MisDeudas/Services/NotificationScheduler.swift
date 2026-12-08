import Foundation
import SwiftData
import UserNotifications

/// Notificaciones locales. Se programan fechas concretas (próximos meses) en vez de
/// disparadores mensuales repetitivos, para manejar bien meses cortos (día 31 → último día).
@MainActor
final class NotificationScheduler {
    static let shared = NotificationScheduler()

    private let center = UNUserNotificationCenter.current()
    /// iOS permite 64 notificaciones pendientes; dejamos margen.
    private let maxPending = 60
    private let managedPrefixes = ["card-", "collect-"]

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    private func isAuthorized() async -> Bool {
        let status = await authorizationStatus()
        return status == .authorized || status == .provisional
    }

    func reschedule(context: ModelContext) async {
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { id in managedPrefixes.contains { id.hasPrefix($0) } }
        center.removePendingNotificationRequests(withIdentifiers: old)

        guard await isAuthorized() else { return }

        let defaults = UserDefaults.standard
        let minutes = defaults.integer(forKey: SettingsKeys.reminderMinutes)
        let hideAmounts = defaults.bool(forKey: SettingsKeys.hideAmounts)
        let now = Date()
        var scheduled: [(Date, UNNotificationRequest)] = []

        if defaults.bool(forKey: SettingsKeys.cardRemindersEnabled) {
            let cards = (try? context.fetch(FetchDescriptor<CreditCard>())) ?? []
            for card in cards where card.notifyPayment {
                for due in DateHelpers.nextOccurrences(ofDay: card.paymentDay, from: now, count: 3) {
                    let dayKey = Self.dayKey(due)
                    if card.notifyDaysBefore > 0,
                       let before = DateHelpers.calendar.date(byAdding: .day, value: -card.notifyDaysBefore, to: due) {
                        let body = inflected("El pago de \(card.name) vence en ^[\(card.notifyDaysBefore) día](inflect: true).")
                        if let item = makeRequest(
                            id: "card-\(card.id.uuidString)-\(dayKey)-before",
                            title: String(localized: "Pago de tarjeta"),
                            body: body,
                            fireDate: DateHelpers.at(before, minutes: minutes),
                            route: "cards",
                            now: now
                        ) { scheduled.append(item) }
                    }
                    if let item = makeRequest(
                        id: "card-\(card.id.uuidString)-\(dayKey)-due",
                        title: String(localized: "Pago de tarjeta"),
                        body: String(localized: "Hoy vence el pago de \(card.name)."),
                        fireDate: DateHelpers.at(due, minutes: minutes),
                        route: "cards",
                        now: now
                    ) { scheduled.append(item) }
                }
            }
        }

        if defaults.bool(forKey: SettingsKeys.collectRemindersEnabled) {
            let collectDay = max(1, min(31, defaults.integer(forKey: SettingsKeys.collectDay)))
            let people = ((try? context.fetch(FetchDescriptor<Person>())) ?? [])
                .filter { $0.remindersEnabled && $0.pendingBalance > 0 }
                .sorted { $0.pendingBalance > $1.pendingBalance }
            for person in people {
                let body = hideAmounts
                    ? String(localized: "\(person.name) tiene un saldo pendiente contigo.")
                    : String(localized: "\(person.name) te debe \(Money.format(person.pendingBalance)).")
                for date in DateHelpers.nextOccurrences(ofDay: collectDay, from: now, count: 2) {
                    if let item = makeRequest(
                        id: "collect-\(person.id.uuidString)-\(Self.dayKey(date))",
                        title: String(localized: "Recordatorio de cobro"),
                        body: body,
                        fireDate: DateHelpers.at(date, minutes: minutes),
                        route: "people",
                        now: now
                    ) { scheduled.append(item) }
                }
            }
        }

        let budget = maxPending - pending.filter { id in !managedPrefixes.contains { id.identifier.hasPrefix($0) } }.count
        for (_, request) in scheduled.sorted(by: { $0.0 < $1.0 }).prefix(max(0, budget)) {
            try? await center.add(request)
        }
    }

    func notifyImported(_ item: SMSImport) async {
        guard UserDefaults.standard.bool(forKey: SettingsKeys.notifyImports), await isAuthorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Nueva compra por clasificar")
        let merchant = item.parsedMerchant ?? String(localized: "Comercio desconocido")
        if UserDefaults.standard.bool(forKey: SettingsKeys.hideAmounts) || item.parsedAmount == nil {
            content.body = merchant
        } else {
            content.body = String(localized: "\(Money.format(item.parsedAmount ?? 0)) en \(merchant)")
        }
        content.sound = .default
        content.userInfo = ["route": "inbox"]
        let request = UNNotificationRequest(identifier: "sms-\(item.id.uuidString)", content: content, trigger: nil)
        try? await center.add(request)
    }

    private func makeRequest(id: String, title: String, body: String, fireDate: Date, route: String, now: Date) -> (Date, UNNotificationRequest)? {
        guard fireDate > now else { return nil }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["route": route]
        let components = DateHelpers.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return (fireDate, UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    private static func dayKey(_ date: Date) -> String {
        let c = DateHelpers.calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
