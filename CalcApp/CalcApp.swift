import SwiftUI
import AppKit
import WidgetKit

final class CalcModel: ObservableObject {
    static let shared = CalcModel()
    @Published var calc = CalcStore.load() { didSet { CalcStore.save(calc) } }
    @Published var pinned = UserDefaults.standard.bool(forKey: "pinned") {
        didSet { UserDefaults.standard.set(pinned, forKey: "pinned"); applyPin() }
    }
    @Published var copiedFlash = false

    func press(_ k: CalcKey) { calc.press(k) }

    func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(calc.currentValueText, forType: .string)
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
        if Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) != nil,
           s.allSatisfy({ "0123456789.-".contains($0) }) {
            calc.insertNumber(s)
        }
    }

    func applyPin() {
        for w in NSApp.windows where w.isVisible && w.styleMask.contains(.titled) {
            w.level = pinned ? .floating : .normal
            w.collectionBehavior = pinned ? [.canJoinAllSpaces, .fullScreenAuxiliary] : []
        }
    }

    func handle(_ press: KeyPress) -> KeyPress.Result {
        guard let k = CalcKey.from(press), k != .swap else { return .ignored }
        calc.press(k)
        return .handled
    }
}

@main
struct CalcApp: App {
    @StateObject private var model = CalcModel.shared

    var body: some Scene {
        Window("GramCalc", id: "main") {
            ContentView()
                .environmentObject(model)
                .onAppear { DispatchQueue.main.async { model.applyPin() } }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .pasteboard) {
                Button("Скопировать результат") { model.copy() }.keyboardShortcut("c")
                Button("Вставить число") { model.paste() }.keyboardShortcut("v")
            }
            CommandGroup(after: .windowArrangement) {
                Toggle("Поверх всех окон", isOn: $model.pinned).keyboardShortcut("p")
            }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var model: CalcModel
    @State private var showHistory = false
    @State private var showHelp = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                BrandMark(size: 15, symbol: BrandSymbol.calc)
                Spacer()
                Button { showHelp.toggle() } label: { Image(systemName: "square.grid.2x2") }
                    .help("Как добавить виджет")
                    .popover(isPresented: $showHelp) { WidgetHelp() }
                Button { showHistory.toggle() } label: { Image(systemName: "clock.arrow.circlepath") }
                    .help("История")
                    .popover(isPresented: $showHistory) { HistoryView().environmentObject(model) }
                Button { model.pinned.toggle() } label: {
                    Image(systemName: model.pinned ? "pin.fill" : "pin")
                }
                .help("Поверх всех окон (⌘P)")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .padding(.top, 4)

            Button { model.copy() } label: {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(model.copiedFlash ? "Скопировано" : (model.calc.secondaryText.isEmpty ? " " : model.calc.secondaryText))
                        .font(.system(size: 17, design: .rounded))
                        .foregroundStyle(model.copiedFlash ? .orange : .secondary)
                        .lineLimit(1)
                    Text(model.calc.mainText)
                        .font(.system(size: 44, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.3)
                        .foregroundStyle(model.calc.error ? .red : .primary)
                        .textSelection(.disabled)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Нажмите или ⌘C — скопировать")
            .frame(height: 80, alignment: .bottom)

            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(KeypadLayout.tall.indices, id: \.self) { r in
                    GridRow {
                        ForEach(KeypadLayout.tall[r], id: \.self) { key in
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
        .onKeyPress(phases: .down) { model.handle($0) }
        .onAppear { focused = true }
    }
}

struct HistoryView: View {
    @EnvironmentObject var model: CalcModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.calc.history.isEmpty {
                Text("История пуста").foregroundStyle(.secondary).padding(20)
            } else {
                ScrollView {
                    VStack(alignment: .trailing, spacing: 10) {
                        ForEach(model.calc.history) { item in
                            Button {
                                model.calc.insertNumber(item.result
                                    .replacingOccurrences(of: "\u{2009}", with: "")
                                    .replacingOccurrences(of: "−", with: "-")
                                    .replacingOccurrences(of: Calculator.decimalSeparator, with: "."))
                            } label: {
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(item.expression).font(.caption).foregroundStyle(.secondary)
                                    Text(item.result).font(.system(.title3, design: .rounded)).monospacedDigit()
                                }
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Подставить в вычисление")
                        }
                    }
                    .padding(14)
                }
                .frame(maxHeight: 320)
                Divider()
                Button("Очистить историю", role: .destructive) { model.calc.clearHistory() }
                    .buttonStyle(.borderless)
                    .padding(10)
            }
        }
        .frame(width: 240)
    }
}

struct WidgetHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Виджет на рабочем столе").font(.headline)
            Text("1. Правый клик по рабочему столу → «Изменить виджеты…»")
            Text("2. Найдите «GramCalc»")
            Text("3. Выберите средний или большой размер и перетащите на стол")
            Text("Нажатие на число в виджете копирует его.").foregroundStyle(.secondary)
            Button("Обновить виджеты") { WidgetCenter.shared.reloadAllTimelines() }
                .padding(.top, 4)
        }
        .font(.callout)
        .padding(16)
        .frame(width: 300, alignment: .leading)
    }
}
