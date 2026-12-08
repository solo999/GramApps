import Foundation

enum CalcKey: String, CaseIterable, Codable {
    case d0 = "0", d1 = "1", d2 = "2", d3 = "3", d4 = "4"
    case d5 = "5", d6 = "6", d7 = "7", d8 = "8", d9 = "9"
    case dot = "."
    case add = "+", sub = "−", mul = "×", div = "÷"
    case equals = "="
    case clear = "C"
    case back = "⌫"
    case sign = "±"
    case percent = "%"
    case swap = "⇅"      // только для конвертера, калькулятор его игнорирует

    var isDigit: Bool { Int(rawValue) != nil }
    var isOperator: Bool { [.add, .sub, .mul, .div].contains(self) }

    /// Подпись на кнопке.
    var label: String {
        switch self {
        case .dot: return Calculator.decimalSeparator
        case .clear: return "C"
        default: return rawValue
        }
    }
}

struct HistoryItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var expression: String
    var result: String
}

/// Калькулятор с приоритетом операций: 2 + 3 × 4 = 14.
struct Calculator: Codable, Equatable {
    enum Token: Codable, Equatable {
        case num(String)   // сырое число, точка как разделитель, может начинаться с «-»
        case op(String)    // + − × ÷
    }

    var tokens: [Token] = []
    var justEvaluated = false
    var previousExpression = ""
    var error = false
    var history: [HistoryItem] = []

    static let maxDigits = 15
    static let maxHistory = 30

    // MARK: Ввод

    mutating func press(_ key: CalcKey) {
        if error, key != .clear, key != .swap { reset() }
        switch key {
        case .swap:
            return
        case .clear:
            reset()
        case .back:
            backspace()
        case .equals:
            evaluateAndCommit()
        case .sign:
            toggleSign()
        case .percent:
            percent()
        case .dot:
            startFreshIfNeeded()
            if case .num(let s)? = tokens.last {
                if !s.contains(".") { tokens[tokens.count - 1] = .num(s + ".") }
            } else {
                tokens.append(.num("0."))
            }
        case _ where key.isOperator:
            if justEvaluated { justEvaluated = false; previousExpression = "" }
            switch tokens.last {
            case nil:
                tokens = [.num("0"), .op(key.rawValue)]
            case .op?:
                tokens[tokens.count - 1] = .op(key.rawValue)
            case .num(let s)?:
                if s.hasSuffix(".") { tokens[tokens.count - 1] = .num(String(s.dropLast())) }
                tokens.append(.op(key.rawValue))
            }
        default: // цифра
            startFreshIfNeeded()
            let d = key.rawValue
            if case .num(let s)? = tokens.last {
                let digitCount = s.filter(\.isNumber).count
                guard digitCount < Self.maxDigits else { return }
                switch s {
                case "0": tokens[tokens.count - 1] = .num(d)
                case "-0": tokens[tokens.count - 1] = .num("-" + d)
                default: tokens[tokens.count - 1] = .num(s + d)
                }
            } else {
                tokens.append(.num(d))
            }
        }
    }

    /// Вставка числа (например из буфера обмена).
    mutating func insertNumber(_ raw: String) {
        startFreshIfNeeded()
        if case .num? = tokens.last { tokens.removeLast() }
        tokens.append(.num(raw))
    }

    mutating func clearHistory() { history.removeAll() }

    private mutating func reset() {
        tokens = []
        justEvaluated = false
        previousExpression = ""
        error = false
    }

    private mutating func startFreshIfNeeded() {
        if justEvaluated {
            tokens = []
            justEvaluated = false
            previousExpression = ""
        }
    }

    private mutating func backspace() {
        if justEvaluated {
            justEvaluated = false
            previousExpression = ""
            return
        }
        guard let last = tokens.last else { return }
        switch last {
        case .op:
            tokens.removeLast()
        case .num(let s):
            var t = String(s.dropLast())
            if t == "-" { t = "" }
            if t.isEmpty { tokens.removeLast() } else { tokens[tokens.count - 1] = .num(t) }
        }
    }

    private mutating func toggleSign() {
        guard case .num(let s)? = tokens.last else { return }
        tokens[tokens.count - 1] = .num(s.hasPrefix("-") ? String(s.dropFirst()) : "-" + s)
    }

    private mutating func percent() {
        guard case .num(let s)? = tokens.last, let v = Self.decimal(s) else { return }
        var value = v / 100
        // Как в обычных калькуляторах: 200 + 10% = 200 + 20
        let n = tokens.count
        if n >= 3, case .op(let op) = tokens[n - 2], op == "+" || op == "−" {
            if let base = Self.evaluate(Array(tokens[0..<(n - 2)])) {
                value = base * v / 100
            }
        }
        tokens[n - 1] = .num(Self.raw(value))
        justEvaluated = false
    }

    private mutating func evaluateAndCommit() {
        var t = tokens
        if case .op? = t.last { t.removeLast() }
        guard t.count > 1 else { tokens = t; return }
        let expr = Self.format(tokens: t)
        guard let value = Self.evaluate(t) else {
            error = true
            previousExpression = expr + " ="
            tokens = []
            return
        }
        let raw = Self.raw(value)
        previousExpression = expr + " ="
        tokens = [.num(raw)]
        justEvaluated = true
        history.insert(HistoryItem(expression: expr, result: Self.formatNumber(raw)), at: 0)
        if history.count > Self.maxHistory { history.removeLast(history.count - Self.maxHistory) }
    }

    // MARK: Отображение

    /// Большая строка: всё выражение или результат.
    var mainText: String {
        if error { return "Ошибка" }
        if tokens.isEmpty { return "0" }
        return Self.format(tokens: tokens)
    }

    /// Маленькая строка: предыдущее выражение или живой результат.
    var secondaryText: String {
        if justEvaluated || error { return previousExpression }
        var t = tokens
        if case .op? = t.last { t.removeLast() }
        guard t.count > 1, let v = Self.evaluate(t) else { return "" }
        return "= " + Self.formatNumber(Self.raw(v))
    }

    /// Текущее значение для копирования.
    var currentValueText: String {
        var t = tokens
        if case .op? = t.last { t.removeLast() }
        if t.isEmpty { return "0" }
        if let v = Self.evaluate(t) { return Self.formatNumber(Self.raw(v), grouping: false) }
        return "0"
    }

    // MARK: Вычисление

    static func evaluate(_ tokens: [Token]) -> Decimal? {
        var nums: [Decimal] = []
        var ops: [String] = []
        for tok in tokens {
            switch tok {
            case .num(let s):
                guard let v = decimal(s) else { return nil }
                nums.append(v)
            case .op(let o):
                ops.append(o)
            }
        }
        guard !nums.isEmpty, nums.count == ops.count + 1 else { return nil }
        // Сначала × и ÷
        var n2: [Decimal] = [nums[0]]
        var o2: [String] = []
        for (i, op) in ops.enumerated() {
            let rhs = nums[i + 1]
            switch op {
            case "×": n2[n2.count - 1] *= rhs
            case "÷":
                if rhs == 0 { return nil }
                n2[n2.count - 1] /= rhs
            default:
                o2.append(op); n2.append(rhs)
            }
        }
        var result = n2[0]
        for (i, op) in o2.enumerated() {
            result = op == "+" ? result + n2[i + 1] : result - n2[i + 1]
        }
        if result.isNaN { return nil }
        return result
    }

    static func decimal(_ s: String) -> Decimal? {
        var t = s
        if t.hasSuffix(".") { t.removeLast() }
        if t.isEmpty || t == "-" { return 0 }
        return Decimal(string: t, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Decimal → сырая строка с точкой, округление до 10 знаков.
    static func raw(_ value: Decimal) -> String {
        var v = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &v, 10, .plain)
        if abs(rounded) >= Decimal(string: "1e18")! {
            return String(format: "%.10g", NSDecimalNumber(decimal: rounded).doubleValue)
        }
        var s = NSDecimalNumber(decimal: rounded).stringValue
        if s == "-0" { s = "0" }
        return s
    }

    static var decimalSeparator: String { Locale.current.decimalSeparator ?? "," }

    static func formatNumber(_ raw: String, grouping: Bool = true) -> String {
        if raw.contains("e") { return raw.replacingOccurrences(of: ".", with: decimalSeparator) }
        var s = raw
        var sign = ""
        if s.hasPrefix("-") { sign = "−"; s.removeFirst() }
        let parts = s.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        var intPart = String(parts.first ?? "0")
        if grouping, intPart.count > 3 {
            var out = ""
            for (i, ch) in intPart.reversed().enumerated() {
                if i > 0, i % 3 == 0 { out.append("\u{2009}") } // тонкий пробел
                out.append(ch)
            }
            intPart = String(out.reversed())
        }
        var result = sign + intPart
        if parts.count > 1 { result += decimalSeparator + parts[1] }
        return result
    }

    static func format(tokens: [Token]) -> String {
        tokens.map { tok in
            switch tok {
            case .num(let s): return formatNumber(s)
            case .op(let o): return " \(o) "
            }
        }.joined()
    }
}

/// Хранение состояния (у приложения и виджета — каждое в своём контейнере).
enum CalcStore {
    private static let key = "calculator.state.v1"

    static func load() -> Calculator {
        guard let data = UserDefaults.standard.data(forKey: key),
              let calc = try? JSONDecoder().decode(Calculator.self, from: data) else { return Calculator() }
        return calc
    }

    static func save(_ calc: Calculator) {
        if let data = try? JSONEncoder().encode(calc) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
