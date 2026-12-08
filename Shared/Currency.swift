import Foundation

struct Currency: Identifiable, Hashable {
    let code: String
    let name: String
    let flag: String
    var id: String { code }
}

enum Currencies {
    static let all: [Currency] = [
        .init(code: "USD", name: "Доллар США", flag: "🇺🇸"),
        .init(code: "EUR", name: "Евро", flag: "🇪🇺"),
        .init(code: "RUB", name: "Российский рубль", flag: "🇷🇺"),
        .init(code: "GBP", name: "Фунт стерлингов", flag: "🇬🇧"),
        .init(code: "CNY", name: "Китайский юань", flag: "🇨🇳"),
        .init(code: "JPY", name: "Японская иена", flag: "🇯🇵"),
        .init(code: "CHF", name: "Швейцарский франк", flag: "🇨🇭"),
        .init(code: "TRY", name: "Турецкая лира", flag: "🇹🇷"),
        .init(code: "AED", name: "Дирхам ОАЭ", flag: "🇦🇪"),
        .init(code: "KZT", name: "Казахстанский тенге", flag: "🇰🇿"),
        .init(code: "UAH", name: "Украинская гривна", flag: "🇺🇦"),
        .init(code: "BYN", name: "Белорусский рубль", flag: "🇧🇾"),
        .init(code: "GEL", name: "Грузинский лари", flag: "🇬🇪"),
        .init(code: "AMD", name: "Армянский драм", flag: "🇦🇲"),
        .init(code: "AZN", name: "Азербайджанский манат", flag: "🇦🇿"),
        .init(code: "UZS", name: "Узбекский сум", flag: "🇺🇿"),
        .init(code: "KGS", name: "Киргизский сом", flag: "🇰🇬"),
        .init(code: "RSD", name: "Сербский динар", flag: "🇷🇸"),
        .init(code: "THB", name: "Тайский бат", flag: "🇹🇭"),
        .init(code: "VND", name: "Вьетнамский донг", flag: "🇻🇳"),
        .init(code: "IDR", name: "Индонезийская рупия", flag: "🇮🇩"),
        .init(code: "INR", name: "Индийская рупия", flag: "🇮🇳"),
        .init(code: "KRW", name: "Южнокорейская вона", flag: "🇰🇷"),
        .init(code: "HKD", name: "Гонконгский доллар", flag: "🇭🇰"),
        .init(code: "SGD", name: "Сингапурский доллар", flag: "🇸🇬"),
        .init(code: "CAD", name: "Канадский доллар", flag: "🇨🇦"),
        .init(code: "AUD", name: "Австралийский доллар", flag: "🇦🇺"),
        .init(code: "ILS", name: "Израильский шекель", flag: "🇮🇱"),
        .init(code: "PLN", name: "Польский злотый", flag: "🇵🇱"),
        .init(code: "CZK", name: "Чешская крона", flag: "🇨🇿"),
        .init(code: "SEK", name: "Шведская крона", flag: "🇸🇪"),
        .init(code: "NOK", name: "Норвежская крона", flag: "🇳🇴"),
        .init(code: "BRL", name: "Бразильский реал", flag: "🇧🇷"),
        .init(code: "MXN", name: "Мексиканское песо", flag: "🇲🇽"),
        .init(code: "EGP", name: "Египетский фунт", flag: "🇪🇬"),
    ]

    static func find(_ code: String) -> Currency {
        all.first { $0.code == code } ?? Currency(code: code, name: code, flag: "🏳️")
    }
}

// MARK: Курсы

struct RatesSnapshot: Codable, Equatable {
    /// Сколько единиц валюты за 1 USD.
    var rates: [String: Double]
    /// Когда курс опубликован источником.
    var published: Date
    /// Когда мы его скачали.
    var fetched: Date

    func rate(from: String, to: String) -> Decimal? {
        guard let f = rates[from], let t = rates[to], f > 0 else { return nil }
        return Decimal(t) / Decimal(f)
    }

    /// Курс `code` к `other` — сколько стоит 1 `code` в `other`, коротко (для выбора валюты).
    func price(of code: String, in other: String) -> String? {
        guard code != other, let r = rate(from: code, to: other) else { return nil }
        return Converter.shortMoney(r)
    }
}

enum RatesService {
    private static let key = "rates.snapshot.v1"
    static let maxAge: TimeInterval = 3 * 3600

    static func cached() -> RatesSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(RatesSnapshot.self, from: data)
    }

    private static func store(_ s: RatesSnapshot) {
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: key) }
    }

    /// Свежий кэш или новая загрузка; при ошибке сети — старый кэш.
    static func current(force: Bool = false) async -> RatesSnapshot? {
        let cache = cached()
        if !force, let cache, Date().timeIntervalSince(cache.fetched) < maxAge { return cache }
        if let fresh = try? await fetch() {
            store(fresh)
            return fresh
        }
        return cache
    }

    static func fetch() async throws -> RatesSnapshot {
        do { return try await fetchOpenER() } catch { return try await fetchJsDelivr() }
    }

    /// exchangerate-api.com, бесплатный эндпоинт без ключа (обновление раз в сутки).
    private static func fetchOpenER() async throws -> RatesSnapshot {
        struct R: Decodable { let result: String; let time_last_update_unix: TimeInterval; let rates: [String: Double] }
        let r: R = try await get("https://open.er-api.com/v6/latest/USD")
        guard r.result == "success", !r.rates.isEmpty else { throw URLError(.badServerResponse) }
        return RatesSnapshot(rates: r.rates, published: Date(timeIntervalSince1970: r.time_last_update_unix), fetched: Date())
    }

    /// Запасной источник: fawazahmed0/currency-api через jsDelivr.
    private static func fetchJsDelivr() async throws -> RatesSnapshot {
        struct R: Decodable { let date: String; let usd: [String: Double] }
        let r: R = try await get("https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json")
        var rates: [String: Double] = [:]
        for (k, v) in r.usd where k.count == 3 { rates[k.uppercased()] = v }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return RatesSnapshot(rates: rates, published: df.date(from: r.date) ?? Date(), fetched: Date())
    }

    private static func get<T: Decodable>(_ url: String) async throws -> T {
        var req = URLRequest(url: URL(string: url)!)
        req.timeoutInterval = 10
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: Состояние конвертера

struct Converter: Codable, Equatable {
    /// Сумма вводится тем же калькулятором — можно писать «120 + 35».
    var amount = Calculator()
    var from = "USD"
    var to = "RUB"

    mutating func press(_ key: CalcKey) {
        if key == .swap { swap() } else { amount.press(key) }
    }

    /// Ставит валюту на сторону «из» (`from == true`) или «в»; если она уже на другой стороне — меняет их местами.
    mutating func set(_ code: String, from isFrom: Bool) {
        if isFrom {
            if code == to { to = from }
            from = code
        } else {
            if code == from { from = to }
            to = code
        }
    }

    mutating func swap() {
        (from, to) = (to, from)   // сумма остаётся, меняется направление
    }

    var amountValue: Decimal {
        var t = amount.tokens
        if case .op? = t.last { t.removeLast() }
        if t.isEmpty { return 0 }
        return Calculator.evaluate(t) ?? 0
    }

    func converted(with rates: RatesSnapshot?) -> Decimal? {
        guard let r = rates?.rate(from: from, to: to) else { return nil }
        return amountValue * r
    }

    /// Строка суммы (то, что набрано).
    var amountText: String { amount.error ? "Ошибка" : amount.mainText }

    func resultText(with rates: RatesSnapshot?) -> String {
        guard let v = converted(with: rates) else { return "—" }
        return Converter.formatMoney(v)
    }

    func rateText(with rates: RatesSnapshot?) -> String {
        guard let r = rates?.rate(from: from, to: to) else { return "Нет курса — проверьте интернет" }
        return "1 \(from) = \(Converter.formatMoney(r, minFraction: 2)) \(to)"
    }

    /// Деньги: 2 знака, для маленьких сумм — больше, чтобы не получить 0.
    static func formatMoney(_ value: Decimal, minFraction: Int = 0) -> String {
        let a = abs(NSDecimalNumber(decimal: value).doubleValue)
        let scale: Int
        if a == 0 { scale = 0 }
        else if a >= 1 { scale = 2 }
        else { scale = min(8, max(2, Int(-log10(a).rounded(.down)) + 3)) }
        var v = value, r = Decimal()
        NSDecimalRound(&r, &v, scale, .plain)
        var raw = Calculator.raw(r)
        if minFraction > 0 {
            let frac = raw.split(separator: ".").dropFirst().first?.count ?? 0
            if frac < minFraction { raw += (frac == 0 ? "." : "") + String(repeating: "0", count: minFraction - frac) }
        }
        return Calculator.formatNumber(raw)
    }

    /// Коротко для сетки и меню выбора: до 1000 — как деньги, больше — без копеек.
    static func shortMoney(_ value: Decimal) -> String {
        guard abs(NSDecimalNumber(decimal: value).doubleValue) >= 1000 else { return formatMoney(value) }
        var v = value, r = Decimal()
        NSDecimalRound(&r, &v, 0, .plain)
        return Calculator.formatNumber(Calculator.raw(r))
    }

    static func updatedText(_ s: RatesSnapshot?) -> String {
        guard let s else { return "Курсы ещё не загружены" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = Calendar.current.isDateInToday(s.published) ? "'сегодня' HH:mm" : "d MMM HH:mm"
        return "Курс на \(f.string(from: s.published))"
    }
}

enum ConverterStore {
    private static let key = "converter.state.v1"

    static func load() -> Converter {
        guard let data = UserDefaults.standard.data(forKey: key),
              let c = try? JSONDecoder().decode(Converter.self, from: data) else { return Converter() }
        return c
    }

    static func save(_ c: Converter) {
        if let data = try? JSONEncoder().encode(c) { UserDefaults.standard.set(data, forKey: key) }
    }
}
