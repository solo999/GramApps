import SwiftUI
import AppKit
import WidgetKit

@MainActor
final class ConverterModel: ObservableObject {
    static let shared = ConverterModel()

    @Published var conv = ConverterStore.load() { didSet { ConverterStore.save(conv) } }
    @Published var rates = RatesService.cached()
    @Published var loading = false
    @Published var copiedFlash = false
    @Published var pinned = UserDefaults.standard.bool(forKey: "pinned") {
        didSet { UserDefaults.standard.set(pinned, forKey: "pinned"); applyPin() }
    }

    func refresh(force: Bool = false) {
        guard !loading else { return }
        loading = true
        Task {
            let r = await RatesService.current(force: force)
            self.rates = r
            self.loading = false
        }
    }

    func press(_ k: CalcKey) { conv.press(k) }

    func copy() {
        guard let v = conv.converted(with: rates) else { return }
        let text = Converter.formatMoney(v)
            .replacingOccurrences(of: "\u{2009}", with: "")
            .replacingOccurrences(of: "−", with: "-")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { self.copiedFlash = false }
    }

    func paste() {
        guard var s = NSPasteboard.general.string(forType: .string) else { return }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{2009}", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: ",", with: ".")
        if s.allSatisfy({ "0123456789.-".contains($0) }),
           Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) != nil {
            conv.amount.insertNumber(s)
        }
    }

    func applyPin() {
        for w in NSApp.windows where w.isVisible && w.styleMask.contains(.titled) {
            w.level = pinned ? .floating : .normal
            w.collectionBehavior = pinned ? [.canJoinAllSpaces, .fullScreenAuxiliary] : []
        }
    }
}

@main
struct CurrencyApp: App {
    @StateObject private var model = ConverterModel.shared

    var body: some Scene {
        Window("GramCurrency", id: "main") {
            ConverterView()
                .environmentObject(model)
                .onAppear {
                    model.refresh()
                    DispatchQueue.main.async { model.applyPin() }
                }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .pasteboard) {
                Button("Скопировать результат") { model.copy() }.keyboardShortcut("c")
                Button("Вставить сумму") { model.paste() }.keyboardShortcut("v")
            }
            CommandGroup(after: .windowArrangement) {
                Toggle("Поверх всех окон", isOn: $model.pinned).keyboardShortcut("p")
                Button("Обновить курсы") { model.refresh(force: true) }.keyboardShortcut("r")
            }
        }
    }
}

struct CurrencyPicker: View {
    let code: String
    /// Валюта на другой стороне: в меню у каждой валюты — её курс к этой.
    let other: String
    let rates: RatesSnapshot?
    var isFrom: Bool
    let pick: (String) -> Void

    var body: some View {
        Menu {
            ForEach(Currencies.all) { c in
                // Как строка курса под окном: «1 из = N в».
                let price = (isFrom ? rates?.price(of: c.code, in: other).map { "   1 \(c.code) = \($0) \(other)" }
                                    : rates?.price(of: other, in: c.code).map { "   1 \(other) = \($0) \(c.code)" }) ?? ""
                Button("\(c.flag)  \(c.code) — \(c.name)\(price)") { pick(c.code) }
            }
        } label: {
            let c = Currencies.find(code)
            Text("\(c.flag) \(c.code)")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .help(Currencies.find(code).name)
    }
}

struct ConverterView: View {
    @EnvironmentObject var model: ConverterModel
    @State private var showHelp = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                BrandMark(size: 15, symbol: BrandSymbol.currency)
                Spacer()
                Button { showHelp.toggle() } label: { Image(systemName: "square.grid.2x2") }
                    .help("Как добавить виджет")
                    .popover(isPresented: $showHelp) { ConverterWidgetHelp() }
                Button { model.refresh(force: true) } label: {
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(model.loading ? 360 : 0))
                        .animation(model.loading ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default,
                                   value: model.loading)
                }
                .help("Обновить курсы (⌘R)")
                Button { model.pinned.toggle() } label: {
                    Image(systemName: model.pinned ? "pin.fill" : "pin")
                }
                .help("Поверх всех окон (⌘P)")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .padding(.top, 4)

            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    CurrencyPicker(code: model.conv.from, other: model.conv.to, rates: model.rates, isFrom: true) { model.conv.set($0, from: true) }
                    Spacer(minLength: 6)
                    Text(model.conv.amountText)
                        .font(.system(size: 34, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.3)
                        .foregroundStyle(model.conv.amount.error ? .red : .primary)
                }
                HStack {
                    Rectangle().fill(.quaternary).frame(height: 1)
                    Button { model.conv.swap() } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Brand.lime.opacity(0.28)))
                    }
                    .buttonStyle(.plain)
                    .help("Поменять местами (Tab)")
                    Rectangle().fill(.quaternary).frame(height: 1)
                }
                HStack(alignment: .firstTextBaseline) {
                    CurrencyPicker(code: model.conv.to, other: model.conv.from, rates: model.rates, isFrom: false) { model.conv.set($0, from: false) }
                    Spacer(minLength: 6)
                    Button { model.copy() } label: {
                        Text(model.copiedFlash ? "Скопировано" : model.conv.resultText(with: model.rates))
                            .font(.system(size: 34, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.3)
                            .foregroundStyle(Brand.coral)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Нажмите или ⌘C — скопировать")
                }
            }

            VStack(spacing: 2) {
                HStack {
                    Text(model.conv.rateText(with: model.rates))
                    Spacer()
                    Text(Converter.updatedText(model.rates))
                }
                HStack {
                    Spacer()
                    // Условие бесплатного API курсов — ссылка на источник.
                    Link("Rates By Exchange Rate API", destination: URL(string: "https://www.exchangerate-api.com")!)
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(KeypadLayout.converterTall.indices, id: \.self) { r in
                    GridRow {
                        ForEach(KeypadLayout.converterTall[r], id: \.self) { key in
                            Button { model.press(key) } label: {
                                KeyFace(key: key, fontSize: 22, cornerRadius: 12)
                                    .frame(width: 58, height: 50)
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
            }
        }
        .padding(16)
        .padding(.top, -8)
        .frame(width: 290)
        .background(.regularMaterial)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down) { press in
            guard let k = CalcKey.from(press), k != .sign else { return .ignored }
            model.press(k)
            return .handled
        }
        .onAppear { focused = true }
    }
}

struct ConverterWidgetHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Виджет на рабочем столе").font(.headline)
            Text("1. Правый клик по рабочему столу → «Изменить виджеты…»")
            Text("2. Найдите «GramCurrency»")
            Text("3. Выберите средний или большой размер и перетащите на стол")
            Text("Валюты виджета: правый клик по нему → «Изменить…». Кнопка ⇅ меняет направление.")
                .foregroundStyle(.secondary)
            Button("Обновить виджеты") { WidgetCenter.shared.reloadAllTimelines() }
                .padding(.top, 4)
        }
        .font(.callout)
        .padding(16)
        .frame(width: 300, alignment: .leading)
    }
}
