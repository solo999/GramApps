import SwiftUI

/// Фирменный стиль GramSense.
enum Brand {
    static let lime = Color(red: 0xB6 / 255, green: 0xD2 / 255, blue: 0x4E / 255)
    static let coral = Color(red: 0xFF / 255, green: 0x82 / 255, blue: 0x64 / 255)
}

/// Логотип: G, а на месте точки — значок приложения (± у GramCalc, ⇆ у GramCurrency).
struct BrandMark: View {
    var size: CGFloat = 16
    var symbol: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: size * 0.05) {
            Text("G")
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .foregroundStyle(Brand.lime)
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .heavy))
                    .foregroundStyle(Brand.coral)
            } else {
                Circle().fill(Brand.coral).frame(width: size * 0.26, height: size * 0.26)
            }
        }
        .accessibilityLabel("GramSense")
    }
}

enum BrandSymbol {
    static let calc = "plus.forwardslash.minus"
    static let currency = "arrow.left.arrow.right"
}

/// Внешний вид клавиши — общий для калькулятора, конвертера и виджетов.
struct KeyFace: View {
    let key: CalcKey
    var fontSize: CGFloat = 18
    var cornerRadius: CGFloat = 10

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(background)
            Group {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: fontSize * 0.85, weight: .medium))
                } else {
                    Text(key.label).font(.system(size: fontSize, weight: key.isDigit || key == .dot ? .regular : .medium, design: .rounded))
                }
            }
            .foregroundStyle(foreground)
        }
        .contentShape(Rectangle())
    }

    private var symbol: String? {
        switch key {
        case .back: return "delete.left"
        case .sign: return "plus.forwardslash.minus"
        case .swap: return "arrow.up.arrow.down"
        default: return nil
        }
    }

    private var background: Color {
        switch key {
        case .equals: return Brand.coral
        case .add, .sub, .mul, .div: return Brand.coral.opacity(0.2)
        case .swap: return Brand.lime.opacity(0.28)
        case .clear, .back, .sign, .percent: return .primary.opacity(0.14)
        default: return .primary.opacity(0.07)
        }
    }

    private var foreground: Color {
        switch key {
        case .equals: return .white
        case .add, .sub, .mul, .div: return Brand.coral
        case .clear: return .red
        default: return .primary
        }
    }
}

enum KeypadLayout {
    /// 4 × 5 — классическая раскладка (большой виджет и приложение).
    static let tall: [[CalcKey]] = [
        [.clear, .back, .percent, .div],
        [.d7, .d8, .d9, .mul],
        [.d4, .d5, .d6, .sub],
        [.d1, .d2, .d3, .add],
        [.sign, .d0, .dot, .equals],
    ]

    /// 5 × 4 — для среднего виджета.
    static let wide: [[CalcKey]] = [
        [.d7, .d8, .d9, .div, .clear],
        [.d4, .d5, .d6, .mul, .back],
        [.d1, .d2, .d3, .sub, .percent],
        [.d0, .dot, .sign, .add, .equals],
    ]

    /// Конвертер: то же самое, только вместо «±» — «поменять валюты».
    static let converterTall = tall.map { $0.map { $0 == .sign ? .swap : $0 } }
    static let converterWide = wide.map { $0.map { $0 == .sign ? .swap : $0 } }
}

/// Нажатие с лёгкой анимацией — для окон приложений.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

extension CalcKey {
    /// Клавиша клавиатуры Mac → клавиша калькулятора.
    static func from(_ press: KeyPress) -> CalcKey? {
        if press.modifiers.contains(.command) { return nil }
        switch press.key {
        case .return: return .equals
        case .delete, .deleteForward: return .back
        case .escape: return .clear
        case .tab: return .swap
        default: break
        }
        let map: [Character: CalcKey] = [
            "0": .d0, "1": .d1, "2": .d2, "3": .d3, "4": .d4, "5": .d5, "6": .d6, "7": .d7, "8": .d8, "9": .d9,
            ".": .dot, ",": .dot, "б": .dot, "ю": .dot, "+": .add, "-": .sub, "*": .mul, "x": .mul, "х": .mul,
            "/": .div, ":": .div, "=": .equals, "%": .percent, "c": .clear, "с": .clear, "n": .sign,
        ]
        guard let ch = press.characters.lowercased().first else { return nil }
        return map[ch]
    }
}
