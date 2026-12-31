import Foundation

/// Arama çubuğuna yazılan işlemleri hesaplar: "12,5*4", "200+%18", "2(3+4)^2", "karekök 81".
public enum Calculator {
    /// Yazılan bir işlem değilse nil. Tek başına sayı ya da "2026" gibi aramalar işlem sayılmaz.
    /// - Parameter decimalComma: Bölge ayarı virgüllü mü; "1.500"ün bin beş yüz mü bir buçuk mu olduğunu belirler.
    public static func evaluate(_ text: String, decimalComma: Bool) -> Double? {
        var text = text.trimmingCharacters(in: .whitespaces)
        if text.hasSuffix("=") { text.removeLast() }
        guard let tokens = tokenize(text, decimalComma), tokens.contains(where: \.isWork) else { return nil }
        var parser = Parser(tokens: tokens)
        guard let result = parser.sum(), parser.isAtEnd, result.isFinite else { return nil }
        return result
    }

    /// 0,1 + 0,2 gibi işlemlerdeki kuyruk yuvarlanır.
    public static func format(_ value: Double, decimalComma: Bool, grouping: Bool) -> String {
        let rounded = Double(String(format: "%.12g", value)) ?? value
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = abs(rounded) >= 1e15 || (rounded != 0 && abs(rounded) < 1e-9) ? .scientific : .decimal
        formatter.maximumFractionDigits = 10
        formatter.usesGroupingSeparator = grouping
        formatter.groupingSize = 3
        formatter.decimalSeparator = decimalComma ? "," : "."
        formatter.groupingSeparator = decimalComma ? "." : ","
        return formatter.string(from: rounded == 0 ? 0 : rounded as NSNumber) ?? "\(rounded)"
    }

    // MARK: - Sayılar ve işaretler

    private enum Token: Equatable {
        case number(Double), plus, minus, times, divide, power, percent, open, close, root

        var isWork: Bool {
            switch self {
            case .plus, .minus, .times, .divide, .power, .percent, .root: true
            case .number, .open, .close: false
            }
        }
    }

    private static func tokenize(_ text: String, _ decimalComma: Bool) -> [Token]? {
        let characters = Array(text.lowercased())
        var tokens: [Token] = []
        var i = 0
        while i < characters.count {
            let c = characters[i]
            if c.isASCII, c.isNumber || ((c == "," || c == ".") && i + 1 < characters.count && characters[i + 1].isNumber) {
                var end = i
                while end < characters.count, characters[end].isASCII, characters[end].isNumber || characters[end] == "." || characters[end] == "," { end += 1 }
                guard let value = number(String(characters[i..<end]), decimalComma) else { return nil }
                tokens.append(.number(value))
                i = end
                continue
            }
            switch c {
            case " ", "\u{a0}": break
            case "+": tokens.append(.plus)
            case "-", "−", "–": tokens.append(.minus)
            case "*", "×", "·", "x": tokens.append(.times)
            case "/", "÷", ":": tokens.append(.divide)
            case "^": tokens.append(.power)
            case "%": tokens.append(.percent)
            case "(": tokens.append(.open)
            case ")": tokens.append(.close)
            case "√": tokens.append(.root)
            case "π": tokens.append(.number(.pi))
            default:
                var end = i
                while end < characters.count, characters[end].isLetter { end += 1 }
                switch String(characters[i..<end]) {
                case "karekök", "karekok", "kök", "kok", "sqrt": tokens.append(.root)
                case "pi": tokens.append(.number(.pi))
                default: return nil
                }
                i = end
                continue
            }
            i += 1
        }
        return tokens
    }

    static func number(_ text: String, _ decimalComma: Bool) -> Double? {
        // Telefon numarası ya da tarih parçası: 0532, 05
        if text.count > 1, text.first == "0", text.dropFirst().first?.isNumber == true { return nil }
        let separators = text.filter { !$0.isNumber }
        let decimal: Character?
        switch (separators.count, Set(separators).count) {
        case (0, _):
            return Double(text)
        case (1, _):
            let groupLike = text.range(of: #"^[1-9][0-9]{0,2}[.,][0-9]{3}$"#, options: .regularExpression) != nil
            let isGroup = groupLike && separators.first == (decimalComma ? "." : ",")
            decimal = isGroup ? nil : separators.first
        case (_, 1):
            decimal = nil // 1.000.000
        default:
            decimal = separators.last
            guard separators.filter({ $0 == decimal }).count == 1 else { return nil }
        }
        let parts = decimal.map { text.split(separator: $0, omittingEmptySubsequences: false) } ?? [Substring(text)]
        let groups = parts[0].split(omittingEmptySubsequences: false) { !$0.isNumber }
        if groups.count > 1, !(1...3).contains(groups[0].count) || !groups.dropFirst().allSatisfy({ $0.count == 3 }) { return nil }
        return Double(groups.joined() + (parts.count > 1 ? "." + parts[1] : ""))
    }

    // MARK: - İşlem önceliği

    private struct Parser {
        let tokens: [Token]
        var index = 0
        var isAtEnd: Bool { index == tokens.count }
        private var next: Token? { index < tokens.count ? tokens[index] : nil }

        init(tokens: [Token]) { self.tokens = tokens }

        private mutating func take(_ token: Token) -> Bool {
            guard next == token else { return false }
            index += 1
            return true
        }

        mutating func sum() -> Double? {
            guard var left = product()?.value else { return nil }
            while true {
                let sign: Double
                if take(.plus) { sign = 1 } else if take(.minus) { sign = -1 } else { return left }
                guard let right = product() else { return nil }
                // Hesap makinesindeki gibi: 200 + %18 = 236
                left += sign * (right.isPercent ? left * right.value : right.value)
            }
        }

        private mutating func product() -> (value: Double, isPercent: Bool)? {
            guard var left = signed() else { return nil }
            while true {
                if take(.times) {
                    guard let right = signed() else { return nil }
                    left = (left.value * right.value, false)
                } else if take(.divide) {
                    guard let right = signed() else { return nil }
                    left = (left.value / right.value, false)
                } else if next == .open || next == .root { // 2(3+4)
                    guard let right = signed() else { return nil }
                    left = (left.value * right.value, false)
                } else if case .number? = next, index > 0, tokens[index - 1] == .close || next == .number(.pi) {
                    guard let right = signed() else { return nil }
                    left = (left.value * right.value, false)
                } else {
                    return left
                }
            }
        }

        private mutating func signed() -> (value: Double, isPercent: Bool)? {
            if take(.minus) { return signed().map { (-$0.value, $0.isPercent) } }
            if take(.plus) { return signed() }
            if take(.percent) { return atom().map { ($0 / 100, true) } } // %18
            guard let base = atom() else { return nil }
            if take(.power) {
                guard let exponent = signed() else { return nil }
                return (pow(base, exponent.value), false)
            }
            return take(.percent) ? (base / 100, true) : (base, false)
        }

        private mutating func atom() -> Double? {
            if take(.root) { return atom().map { $0.squareRoot() } }
            if take(.open) {
                guard let value = sum(), take(.close) else { return nil }
                return value
            }
            guard case .number(let value)? = next else { return nil }
            index += 1
            return value
        }
    }
}
