import SwiftUI

enum Money {
    static let locale = Locale(identifier: "es_CO")
    static let hidden = "$ •••••"

    private static let currencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = locale
        f.currencyCode = "COP"
        f.currencySymbol = "$"
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        return f
    }()

    private static let groupedFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = locale
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        return f
    }()

    /// "$ 1.250.000"
    static func format(_ value: Int) -> String {
        currencyFormatter.string(from: NSNumber(value: value)) ?? "$ \(value)"
    }

    /// "1.250.000"
    static func grouped(_ value: Int) -> String {
        groupedFormatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// "$ 1,2 M" para ejes de gráficas.
    static func compact(_ value: Int) -> String {
        "$ " + value.formatted(.number.notation(.compactName).locale(locale))
    }
}

enum DateHelpers {
    static var calendar: Calendar { Calendar.current }

    static func startOfMonth(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    /// Fecha con el día indicado dentro del mes de `date`; si el mes es más corto, usa el último día.
    static func date(day: Int, inMonthOf date: Date) -> Date {
        let start = startOfMonth(date)
        let days = calendar.range(of: .day, in: .month, for: start)?.count ?? 28
        let clamped = min(max(day, 1), days)
        return calendar.date(byAdding: .day, value: clamped - 1, to: start) ?? start
    }

    /// Próximas `count` fechas (desde hoy inclusive) que caen en el día del mes indicado.
    static func nextOccurrences(ofDay day: Int, from date: Date, count: Int) -> [Date] {
        var result: [Date] = []
        let today = calendar.startOfDay(for: date)
        var month = startOfMonth(date)
        var guardCounter = 0
        while result.count < count && guardCounter < count + 24 {
            let candidate = self.date(day: day, inMonthOf: month)
            if candidate >= today { result.append(candidate) }
            month = calendar.date(byAdding: .month, value: 1, to: month) ?? month
            guardCounter += 1
        }
        return result
    }

    static func monthsBetween(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.month], from: startOfMonth(from), to: startOfMonth(to)).month ?? 0
    }

    /// Los últimos `count` inicios de mes, del más antiguo al actual.
    static func lastMonths(_ count: Int, from date: Date = .now) -> [Date] {
        let current = startOfMonth(date)
        return (0..<count).reversed().compactMap { calendar.date(byAdding: .month, value: -$0, to: current) }
    }

    static func daysUntil(_ date: Date, from now: Date = .now) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    static func at(_ date: Date, minutes: Int) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .minute, value: minutes, to: start) ?? start
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        if cleaned.count == 6 {
            self.init(
                red: Double((value >> 16) & 0xFF) / 255,
                green: Double((value >> 8) & 0xFF) / 255,
                blue: Double(value & 0xFF) / 255
            )
        } else {
            self.init(.systemGray)
        }
    }
}

enum Palette {
    static let colors = [
        "#0A84FF", "#34C759", "#FF9F0A", "#FF375F", "#BF5AF2", "#5E5CE6",
        "#64D2FF", "#FFD60A", "#AC8E68", "#30B0C7", "#FF453A", "#8E8E93",
    ]

    static let symbols = [
        "cart.fill", "fork.knife", "car.fill", "fuelpump.fill", "cross.case.fill", "house.fill",
        "tv.fill", "gamecontroller.fill", "airplane", "bag.fill", "tshirt.fill", "gift.fill",
        "book.fill", "graduationcap.fill", "pawprint.fill", "dumbbell.fill", "wifi", "bolt.fill",
        "phone.fill", "creditcard.fill", "wrench.and.screwdriver.fill", "heart.fill", "leaf.fill", "tag.fill",
    ]
}

/// Convierte texto con interpolación y marcas `^[...](inflect: true)` a String con concordancia gramatical.
func inflected(_ value: String.LocalizationValue) -> String {
    String(AttributedString(localized: value).characters)
}
