import WidgetKit
import SwiftUI
import AppIntents
import AppKit

// MARK: Интенты (выполняются в процессе виджета)

struct ConvPressKeyIntent: AppIntent {
    static var title: LocalizedStringResource = "Нажать клавишу конвертера"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Клавиша") var key: String

    init() {}
    init(_ key: CalcKey) { self.key = key.rawValue }

    func perform() async throws -> some IntentResult {
        guard let k = CalcKey(rawValue: key) else { return .result() }
        var c = ConverterStore.load()
        c.press(k)
        ConverterStore.save(c)
        return .result()
    }
}

struct ConvCopyIntent: AppIntent {
    static var title: LocalizedStringResource = "Скопировать сумму после конвертации"
    static var isDiscoverable: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        let c = ConverterStore.load()
        guard let v = c.converted(with: RatesService.cached()) else { return .result() }
        let text = Converter.formatMoney(v)
            .replacingOccurrences(of: "\u{2009}", with: "")
            .replacingOccurrences(of: "−", with: "-")
        await MainActor.run {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        return .result()
    }
}

// MARK: Выбор валюты прямо в виджете (меню виджеты не умеют: нажатие на код показывает сетку валют)

/// Состояние выбора: какая сторона выбирается и какая страница сетки открыта.
enum PickerStore {
    private static let sideKey = "converter.picker.side.v1"   // "from" / "to" / нет
    private static let pageKey = "converter.picker.page.v1"

    static var side: Bool? {
        get { UserDefaults.standard.string(forKey: sideKey).map { $0 == "from" } }
        set {
            if let v = newValue { UserDefaults.standard.set(v ? "from" : "to", forKey: sideKey) }
            else { UserDefaults.standard.removeObject(forKey: sideKey) }
        }
    }
    static var page: Int {
        get { UserDefaults.standard.integer(forKey: pageKey) }
        set { UserDefaults.standard.set(newValue, forKey: pageKey) }
    }
}

struct ConvOpenPickerIntent: AppIntent {
    static var title: LocalizedStringResource = "Выбрать валюту"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Сторона «из»") var from: Bool

    init() {}
    init(from: Bool) { self.from = from }

    func perform() async throws -> some IntentResult {
        PickerStore.side = from
        PickerStore.page = 0
        return .result()
    }
}

struct ConvChooseIntent: AppIntent {
    static var title: LocalizedStringResource = "Выбрать эту валюту"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Код") var code: String

    init() {}
    init(_ code: String) { self.code = code }

    func perform() async throws -> some IntentResult {
        if let side = PickerStore.side {
            var c = ConverterStore.load()
            c.set(code, from: side)
            ConverterStore.save(c)
        }
        PickerStore.side = nil
        return .result()
    }
}

struct ConvClosePickerIntent: AppIntent {
    static var title: LocalizedStringResource = "Закрыть выбор валюты"
    static var isDiscoverable: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        PickerStore.side = nil
        return .result()
    }
}

struct ConvPickerPageIntent: AppIntent {
    static var title: LocalizedStringResource = "Другая страница валют"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Страница") var page: Int

    init() {}
    init(_ page: Int) { self.page = page }

    func perform() async throws -> some IntentResult {
        PickerStore.page = page
        return .result()
    }
}

struct ConvRefreshIntent: AppIntent {
    static var title: LocalizedStringResource = "Обновить курсы"
    static var isDiscoverable: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        _ = await RatesService.current(force: true)
        return .result()
    }
}

// MARK: Настройка виджета (правый клик → «Изменить …»)

enum CurrencyOption: String, AppEnum {
    case USD, EUR, RUB, GBP, CNY, JPY, CHF, TRY, AED, KZT, UAH, BYN, GEL, AMD, AZN, UZS, KGS, RSD
    case THB, VND, IDR, INR, KRW, HKD, SGD, CAD, AUD, ILS, PLN, CZK, SEK, NOK, BRL, MXN, EGP

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Валюта"
    static var caseDisplayRepresentations: [CurrencyOption: DisplayRepresentation] = [
        .USD: "🇺🇸 USD — Доллар США",
        .EUR: "🇪🇺 EUR — Евро",
        .RUB: "🇷🇺 RUB — Российский рубль",
        .GBP: "🇬🇧 GBP — Фунт стерлингов",
        .CNY: "🇨🇳 CNY — Китайский юань",
        .JPY: "🇯🇵 JPY — Японская иена",
        .CHF: "🇨🇭 CHF — Швейцарский франк",
        .TRY: "🇹🇷 TRY — Турецкая лира",
        .AED: "🇦🇪 AED — Дирхам ОАЭ",
        .KZT: "🇰🇿 KZT — Казахстанский тенге",
        .UAH: "🇺🇦 UAH — Украинская гривна",
        .BYN: "🇧🇾 BYN — Белорусский рубль",
        .GEL: "🇬🇪 GEL — Грузинский лари",
        .AMD: "🇦🇲 AMD — Армянский драм",
        .AZN: "🇦🇿 AZN — Азербайджанский манат",
        .UZS: "🇺🇿 UZS — Узбекский сум",
        .KGS: "🇰🇬 KGS — Киргизский сом",
        .RSD: "🇷🇸 RSD — Сербский динар",
        .THB: "🇹🇭 THB — Тайский бат",
        .VND: "🇻🇳 VND — Вьетнамский донг",
        .IDR: "🇮🇩 IDR — Индонезийская рупия",
        .INR: "🇮🇳 INR — Индийская рупия",
        .KRW: "🇰🇷 KRW — Южнокорейская вона",
        .HKD: "🇭🇰 HKD — Гонконгский доллар",
        .SGD: "🇸🇬 SGD — Сингапурский доллар",
        .CAD: "🇨🇦 CAD — Канадский доллар",
        .AUD: "🇦🇺 AUD — Австралийский доллар",
        .ILS: "🇮🇱 ILS — Израильский шекель",
        .PLN: "🇵🇱 PLN — Польский злотый",
        .CZK: "🇨🇿 CZK — Чешская крона",
        .SEK: "🇸🇪 SEK — Шведская крона",
        .NOK: "🇳🇴 NOK — Норвежская крона",
        .BRL: "🇧🇷 BRL — Бразильский реал",
        .MXN: "🇲🇽 MXN — Мексиканское песо",
        .EGP: "🇪🇬 EGP — Египетский фунт",
    ]
}

struct ConverterConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Валюты"
    static var description = IntentDescription("Выберите пару валют. Кнопка ⇅ меняет направление.")

    @Parameter(title: "Из", default: .USD) var from: CurrencyOption
    @Parameter(title: "В", default: .RUB) var to: CurrencyOption
}

// MARK: Таймлайн

struct ConvEntry: TimelineEntry {
    let date: Date
    let conv: Converter
    let rates: RatesSnapshot?
    /// Открыт выбор валюты: true — «из», false — «в», nil — обычный вид.
    var picking: Bool? = nil
    var page = 0
}

struct ConvProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ConvEntry {
        var c = Converter()
        for k in [CalcKey.d1, .d0, .d0] { c.press(k) }
        return ConvEntry(date: .now, conv: c,
                         rates: RatesSnapshot(rates: ["USD": 1, "RUB": 80], published: .now, fetched: .now))
    }

    func snapshot(for configuration: ConverterConfigIntent, in context: Context) async -> ConvEntry {
        if context.isPreview { return placeholder(in: context) }
        return await entry(for: configuration)
    }

    func timeline(for configuration: ConverterConfigIntent, in context: Context) async -> Timeline<ConvEntry> {
        let e = await entry(for: configuration)
        return Timeline(entries: [e], policy: .after(Date().addingTimeInterval(3600)))
    }

    private func entry(for config: ConverterConfigIntent) async -> ConvEntry {
        var c = ConverterStore.load()
        // Пару из настроек применяем, только когда её поменяли в «Изменить виджет»:
        // иначе ⇅ и листание валют нажатием на код откатывались бы при каждом обновлении.
        let pair = "\(config.from.rawValue)-\(config.to.rawValue)"
        let defaults = UserDefaults.standard
        if defaults.string(forKey: Self.appliedKey) != pair {
            c.from = config.from.rawValue; c.to = config.to.rawValue
            ConverterStore.save(c)
            defaults.set(pair, forKey: Self.appliedKey)
        }
        return ConvEntry(date: .now, conv: c, rates: await RatesService.current(),
                         picking: PickerStore.side, page: PickerStore.page)
    }

    private static let appliedKey = "converter.config.applied.v1"
}

// MARK: Вид

struct CurrencyLine: View {
    let code: String
    let value: String
    var size: CGFloat
    var isFrom: Bool
    var highlight = false

    var body: some View {
        let cur = Currencies.find(code)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            // Нажатие открывает в виджете сетку валют.
            Button(intent: ConvOpenPickerIntent(from: isFrom)) {
                HStack(spacing: 3) {
                    Text("\(cur.flag) \(cur.code)")
                        .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
                    Image(systemName: "chevron.down")
                        .font(.system(size: size * 0.28, weight: .semibold))
                }
                .foregroundStyle(.secondary)
                .fixedSize()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Выбрать валюту")
            Spacer(minLength: 4)
            if highlight {
                Button(intent: ConvCopyIntent()) { valueText.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .help("Нажмите, чтобы скопировать")
            } else {
                valueText
            }
        }
    }

    private var valueText: some View {
        Text(value)
            .font(.system(size: size, weight: highlight ? .regular : .light, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .foregroundStyle(highlight ? Brand.coral : .primary)
    }
}

struct ConvDisplay: View {
    let entry: ConvEntry
    var size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.12) {
            CurrencyLine(code: entry.conv.from, value: entry.conv.amountText, size: size, isFrom: true)
            HStack(spacing: 6) {
                Rectangle().fill(.quaternary).frame(height: 1)
                Button(intent: ConvPressKeyIntent(.swap)) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: size * 0.42, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: size * 1.05, height: size * 1.05)
                        .background(Circle().fill(Brand.lime.opacity(0.35)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Поменять валюты местами")
                Rectangle().fill(.quaternary).frame(height: 1)
            }
            CurrencyLine(code: entry.conv.to, value: entry.conv.resultText(with: entry.rates), size: size, isFrom: false, highlight: true)
        }
    }
}

struct RateFooter: View {
    let entry: ConvEntry

    var body: some View {
        HStack(spacing: 6) {
            BrandMark(size: 11, symbol: BrandSymbol.currency)
            Text(entry.conv.rateText(with: entry.rates))
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Button(intent: ConvRefreshIntent()) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .help(Converter.updatedText(entry.rates))
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
    }
}

struct ConvKeypad: View {
    let rows: [[CalcKey]]
    var spacing: CGFloat
    var fontSize: CGFloat

    var body: some View {
        Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
            ForEach(rows.indices, id: \.self) { r in
                GridRow {
                    ForEach(rows[r], id: \.self) { key in
                        Button(intent: ConvPressKeyIntent(key)) {
                            KeyFace(key: key, fontSize: fontSize, cornerRadius: 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct CurrencyPickerGrid: View {
    let entry: ConvEntry
    let columns: Int
    let perPage: Int
    /// Средний виджет: флаг и код в одну строку.
    let compact: Bool

    var body: some View {
        let all = Currencies.all
        let pages = max(1, (all.count + perPage - 1) / perPage)
        let page = min(max(entry.page, 0), pages - 1)
        let items = Array(all.dropFirst(page * perPage).prefix(perPage))
        let current = entry.picking == true ? entry.conv.from : entry.conv.to
        // Курс в каждой клетке — как строка курса под виджетом, «1 из = N в»:
        // выбираем «из» — цена 1 этой валюты в валюте «в»; выбираем «в» — сколько её за 1 валюту «из».
        let isFrom = entry.picking == true
        let other = isFrom ? entry.conv.to : entry.conv.from

        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(entry.picking == true ? "Из какой валюты" : "В какую валюту")
                    .font(.system(size: 12, weight: .semibold))
                Text(isFrom ? "курс к \(other)" : "за 1 \(other)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 4)
                if pages > 1 {
                    Button(intent: ConvPickerPageIntent((page + pages - 1) % pages)) {
                        Image(systemName: "chevron.left").frame(width: 20, height: 20).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Text("\(page + 1)/\(pages)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
                    Button(intent: ConvPickerPageIntent((page + 1) % pages)) {
                        Image(systemName: "chevron.right").frame(width: 20, height: 20).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Button(intent: ConvClosePickerIntent()) {
                    Image(systemName: "xmark").frame(width: 20, height: 20).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Закрыть")
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)

            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(0..<((items.count + columns - 1) / columns), id: \.self) { r in
                    GridRow {
                        ForEach(0..<columns, id: \.self) { c in
                            let i = r * columns + c
                            if i < items.count {
                                let cur = items[i]
                                Button(intent: ConvChooseIntent(cur.code)) {
                                    let price = (isFrom ? entry.rates?.price(of: cur.code, in: other) : entry.rates?.price(of: other, in: cur.code))
                                        ?? (cur.code == other ? "⇅" : "—")
                                    VStack(spacing: compact ? 0 : 1) {
                                        if compact {
                                            Text("\(cur.flag) \(cur.code)")
                                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.7)
                                        } else {
                                            Text(cur.flag).font(.system(size: 20))
                                            Text(cur.code).font(.system(size: 14, weight: .semibold, design: .rounded))
                                        }
                                        Text(price)
                                            .font(.system(size: compact ? 11 : 12, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.6)
                                    }
                                    .padding(.horizontal, 2)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(RoundedRectangle(cornerRadius: 7)
                                        .fill(cur.code == current ? Brand.lime.opacity(0.45) : Color.primary.opacity(0.07)))
                                    .contentShape(RoundedRectangle(cornerRadius: 7))
                                }
                                .buttonStyle(.plain)
                                .help(cur.name)
                            } else {
                                Color.clear
                            }
                        }
                    }
                }
            }
        }
    }
}

struct CurrencyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ConvEntry

    var body: some View {
        if entry.picking != nil {
            // По 4 в ряд; виджеты не прокручиваются, поэтому остальное — на страницах (‹ ›).
            // Средний: 4×3 = 12 на странице; большой: 4×5 = 20.
            if family == .systemMedium {
                CurrencyPickerGrid(entry: entry, columns: 4, perPage: 12, compact: true)
            } else {
                CurrencyPickerGrid(entry: entry, columns: 4, perPage: 20, compact: false)
            }
        } else {
            mainView
        }
    }

    @ViewBuilder private var mainView: some View {
        switch family {
        case .systemMedium:
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Spacer(minLength: 0)
                    ConvDisplay(entry: entry, size: 22)
                    Spacer(minLength: 0)
                    RateFooter(entry: entry)
                }
                .frame(width: 128)
                ConvKeypad(rows: KeypadLayout.converterWide, spacing: 4, fontSize: 15)
            }
        default:
            VStack(spacing: 8) {
                ConvDisplay(entry: entry, size: 30)
                    .padding(.horizontal, 4)
                RateFooter(entry: entry)
                    .padding(.horizontal, 4)
                ConvKeypad(rows: KeypadLayout.converterTall, spacing: 6, fontSize: 20)
            }
        }
    }
}

struct CurrencyWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "CurrencyWidget", intent: ConverterConfigIntent.self, provider: ConvProvider()) { entry in
            CurrencyWidgetView(entry: entry)
                // Без плавной смены текста: цифры меняются сразу, как на клавиатуре.
                .contentTransition(.identity)
                .transaction { $0.animation = nil }
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("GramCurrency")
        .description("Курсы обновляются автоматически. Нажмите на код валюты, чтобы выбрать другую.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct CurrencyWidgetBundle: WidgetBundle {
    var body: some Widget { CurrencyWidget() }
}
