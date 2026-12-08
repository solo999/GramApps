import WidgetKit
import SwiftUI
import AppIntents
import AppKit

// MARK: Интенты (выполняются в процессе виджета)

struct PressKeyIntent: AppIntent {
    static var title: LocalizedStringResource = "Нажать клавишу калькулятора"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Клавиша") var key: String

    init() {}
    init(_ key: CalcKey) { self.key = key.rawValue }

    func perform() async throws -> some IntentResult {
        guard let k = CalcKey(rawValue: key) else { return .result() }
        var calc = CalcStore.load()
        calc.press(k)
        CalcStore.save(calc)
        return .result()
    }
}

struct CopyResultIntent: AppIntent {
    static var title: LocalizedStringResource = "Скопировать результат"
    static var isDiscoverable: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        let value = CalcStore.load().currentValueText
        await MainActor.run {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
        }
        return .result()
    }
}

// MARK: Таймлайн

struct CalcEntry: TimelineEntry {
    let date: Date
    let calc: Calculator
}

struct CalcProvider: TimelineProvider {
    func placeholder(in context: Context) -> CalcEntry {
        var c = Calculator()
        for k in [CalcKey.d1, .d2, .add, .d3, .mul, .d4] { c.press(k) }
        return CalcEntry(date: .now, calc: c)
    }

    func getSnapshot(in context: Context, completion: @escaping (CalcEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : CalcEntry(date: .now, calc: CalcStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CalcEntry>) -> Void) {
        completion(Timeline(entries: [CalcEntry(date: .now, calc: CalcStore.load())], policy: .never))
    }
}

// MARK: Вид

struct CalcDisplay: View {
    let calc: Calculator
    var mainSize: CGFloat
    var alignment: HorizontalAlignment = .trailing

    var body: some View {
        Button(intent: CopyResultIntent()) {
            VStack(alignment: alignment, spacing: 2) {
                Text(calc.secondaryText.isEmpty ? " " : calc.secondaryText)
                    .font(.system(size: mainSize * 0.42, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(calc.mainText)
                    .font(.system(size: mainSize, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.3)
                    .foregroundStyle(calc.error ? .red : .primary)
            }
            .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Нажмите, чтобы скопировать результат")
    }
}

struct Keypad: View {
    let rows: [[CalcKey]]
    var spacing: CGFloat
    var fontSize: CGFloat

    var body: some View {
        Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
            ForEach(rows.indices, id: \.self) { r in
                GridRow {
                    ForEach(rows[r], id: \.self) { key in
                        Button(intent: PressKeyIntent(key)) {
                            KeyFace(key: key, fontSize: fontSize, cornerRadius: 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct CalcWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CalcEntry

    var body: some View {
        switch family {
        case .systemMedium:
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Spacer(minLength: 0)
                    CalcDisplay(calc: entry.calc, mainSize: 30)
                    if let last = entry.calc.history.first, !entry.calc.justEvaluated {
                        Text("\(last.expression) = \(last.result)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .frame(width: 110)
                Keypad(rows: KeypadLayout.wide, spacing: 4, fontSize: 15)
            }
        default: // .systemLarge
            VStack(spacing: 10) {
                CalcDisplay(calc: entry.calc, mainSize: 40)
                    .padding(.horizontal, 4)
                    .frame(height: 70, alignment: .bottom)
                Keypad(rows: KeypadLayout.tall, spacing: 6, fontSize: 20)
            }
        }
    }
}

struct CalcWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CalcWidget", provider: CalcProvider()) { entry in
            CalcWidgetView(entry: entry)
                // Без плавной смены текста: цифры меняются сразу, как на клавиатуре.
                .contentTransition(.identity)
                .transaction { $0.animation = nil }
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("GramCalc")
        .description("Считайте прямо на рабочем столе. Нажмите на число, чтобы скопировать.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct CalcWidgetBundle: WidgetBundle {
    var body: some Widget { CalcWidget() }
}
