import Foundation
import CryptoKit

/// Patrones (expresiones regulares) de un banco. Cada patrón usa el primer grupo de captura `( … )`.
struct SMSPattern: Equatable {
    /// Palabras que deben aparecer todas en el SMS, separadas por coma. Ej.: "AVVillas, COMPRA".
    var requiredKeywords: String
    var amountPattern: String
    var merchantPattern: String
    var datePattern: String
    var dateFormat: String
    var lastFourPattern: String

    var keywords: [String] {
        requiredKeywords
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

struct ParsedSMS: Equatable {
    var amount: Int?
    var merchant: String?
    var date: Date?
    var lastFour: String?
}

struct BankPreset {
    let key: String
    let name: String
    let pattern: SMSPattern
}

enum BankPresets {
    /// Formato: "AVVillas. 06/12/26 14:56 COMPRA CON TU TARJETA CREDITO 9062 POR $ 419,700 EN BOLD SA EL SECRE"
    static let avVillas = BankPreset(
        key: "avvillas",
        name: "AV Villas",
        pattern: SMSPattern(
            requiredKeywords: "AVVillas, COMPRA",
            amountPattern: #"POR\s*\$\s*([\d.,]+)"#,
            merchantPattern: #"POR\s*\$\s*[\d.,]+\s+EN\s+(.+)$"#,
            datePattern: #"(\d{1,2}/\d{1,2}/\d{2,4}\s+\d{1,2}:\d{2})"#,
            dateFormat: "d/M/yy H:mm",
            lastFourPattern: #"TARJETA\D{0,20}(\d{4})"#
        )
    )

    /// Plantilla genérica para agregar otro banco.
    static let generic = SMSPattern(
        requiredKeywords: "COMPRA",
        amountPattern: #"\$\s*([\d.,]+)"#,
        merchantPattern: #"\sEN\s+(.+?)\.?$"#,
        datePattern: #"(\d{1,2}/\d{1,2}/\d{2,4})"#,
        dateFormat: "d/M/yy",
        lastFourPattern: #"(\d{4})"#
    )

    static let all = [avVillas]
}

enum SMSParser {
    /// Texto normalizado para comparar duplicados: espacios colapsados y en mayúsculas.
    static func normalized(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .uppercased()
    }

    static func fingerprint(_ text: String) -> String {
        SHA256.hash(data: Data(normalized(text).utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    private static func foldKey(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .uppercased()
            .filter { !$0.isWhitespace }
    }

    static func matchesKeywords(_ text: String, pattern: SMSPattern) -> Bool {
        let haystack = foldKey(text)
        return pattern.keywords.allSatisfy { haystack.contains(foldKey($0)) }
    }

    static func parse(_ text: String, pattern: SMSPattern) -> ParsedSMS {
        let clean = text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        var result = ParsedSMS()
        if let raw = firstCapture(pattern.amountPattern, in: clean) {
            result.amount = parseAmount(raw)
        }
        if let raw = firstCapture(pattern.merchantPattern, in: clean) {
            result.merchant = cleanMerchant(raw)
        }
        if let raw = firstCapture(pattern.datePattern, in: clean) {
            result.date = parseDate(raw, format: pattern.dateFormat)
        }
        if let raw = firstCapture(pattern.lastFourPattern, in: clean) {
            let digits = raw.filter(\.isNumber)
            if digits.count >= 4 { result.lastFour = String(digits.suffix(4)) }
        }
        return result
    }

    static func isValidRegex(_ pattern: String) -> Bool {
        pattern.isEmpty || (try? NSRegularExpression(pattern: pattern)) != nil
    }

    static func firstCapture(_ pattern: String, in text: String) -> String? {
        guard !pattern.isEmpty,
              let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        let captured = match.numberOfRanges > 1 ? match.range(at: 1) : match.range
        guard captured.location != NSNotFound, let swiftRange = Range(captured, in: text) else { return nil }
        let value = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// Entiende "$ 419,700", "1.250.000", "1,250,000.00", "125.000,50". Devuelve pesos enteros (redondeados).
    static func parseAmount(_ raw: String) -> Int? {
        let chars = String(raw.filter { $0.isNumber || $0 == "." || $0 == "," })
        guard chars.contains(where: \.isNumber) else { return nil }

        var integerPart = Substring(chars)
        var fraction: Substring = ""
        if let lastSeparator = chars.lastIndex(where: { $0 == "." || $0 == "," }) {
            let after = chars[chars.index(after: lastSeparator)...]
            if (1...2).contains(after.count) {
                integerPart = chars[..<lastSeparator]
                fraction = after
            }
        }
        let digits = integerPart.filter(\.isNumber)
        guard !digits.isEmpty, var value = Int(digits) else { return fraction.isEmpty ? nil : 0 }
        if let cents = Int(fraction.count == 1 ? fraction + "0" : fraction), cents >= 50 {
            value += 1
        }
        return value
    }

    static func cleanMerchant(_ raw: String) -> String? {
        var value = raw.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        while let last = value.last, ".,;:".contains(last) {
            value.removeLast()
        }
        value = value.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return nil }
        return value.capitalized(with: Locale(identifier: "es_CO"))
    }

    static func parseDate(_ raw: String, format: String) -> Date? {
        guard !format.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = format
        formatter.isLenient = true
        var components = DateComponents()
        components.year = 2000
        components.month = 1
        components.day = 1
        formatter.twoDigitStartDate = Calendar(identifier: .gregorian).date(from: components)
        return formatter.date(from: raw)
    }
}
