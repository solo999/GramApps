// Рисует иконку приложения из логотипа GramSense: буква G, а на месте точки — значок приложения.
// Запуск: swift Tools/make-icons.swift <sf-symbol-значка> <out.png> <light|dark>
// Цвета взяты из g-logo-white-square-icon-l.svg (light) и g-logo-black-square-icon-d.svg (dark).
import AppKit

let gPath = "m -2976.9394,-3986.982 c -5.2431,0 -9.7547,-1.1988 -13.5345,-3.5965 -3.719,-2.3977 -6.5844,-5.7154 -8.5963,-9.9532 -1.9509,-4.2935 -2.9264,-9.2282 -2.9264,-14.8042 0,-4.1263 0.5487,-7.9458 1.6461,-11.4587 1.1584,-3.5686 2.9264,-6.6633 5.3041,-9.284 2.3777,-2.6765 5.3955,-4.7396 9.0535,-6.1894 3.6579,-1.5055 8.017,-2.2583 13.0772,-2.2583 4.2676,0 7.9256,0.5297 10.9739,1.5892 3.1093,1.0594 5.6394,2.5371 7.5903,4.4329 1.9509,1.8958 3.3227,4.0984 4.1152,6.6076 0.4441,1.5247 0.4557,1.9033 0.8478,4.2311 l -13.925,5.2202 c 0.1219,-2.5092 -0.2134,-4.5445 -1.006,-6.1057 -0.7925,-1.6171 -1.9813,-2.8159 -3.5665,-3.5966 -1.5241,-0.7806 -3.3836,-1.1709 -5.5784,-1.1709 -2.6215,0 -4.9078,0.6412 -6.8587,1.9237 -1.9509,1.2825 -3.475,3.2062 -4.5724,5.7712 -1.0365,2.5649 -1.5547,5.7711 -1.5547,9.6185 0,2.8438 0.3048,5.4088 0.9145,7.6949 0.6097,2.2304 1.5242,4.1263 2.7435,5.6875 1.2193,1.5055 2.713,2.6765 4.481,3.5129 1.829,0.7806 3.9018,1.171 6.2186,1.171 2.3167,0 4.2981,-0.3625 5.9442,-1.0874 1.646,-0.7806 2.8958,-1.8122 3.7494,-3.0946 0.9145,-1.3383 1.3717,-2.8717 1.3717,-4.6002 h -9.5107 v -9.535 h 22.6794 v 10.3714 17.7316 h -10.1509 v -14.8879 h -0.823 c -0.3048,3.4571 -1.2193,6.3845 -2.7435,8.7822 -1.4632,2.3977 -3.5055,4.2099 -6.1271,5.4366 -2.5606,1.2267 -5.6394,1.8401 -9.2363,1.8401 z"

struct Theme { let background: String; let letter: String; let accent: NSColor }
let themes: [String: Theme] = [
    "light": Theme(background: "#ffffff", letter: "#738637",
                   accent: NSColor(srgbRed: 0xCB / 255, green: 0x6D / 255, blue: 0x49 / 255, alpha: 1)),
    "dark": Theme(background: "#000000", letter: "#b6d24e",
                  accent: NSColor(srgbRed: 1, green: 0x82 / 255, blue: 0x64 / 255, alpha: 1)),
]

func render(badge: String, to path: String, theme t: Theme, layer: Bool) {
    // Фон на весь квадрат: маску скруглённого квадрата macOS накладывает сама.
    // layer — без фона: слой для .icon, фон там задаётся отдельно.
    let bg = layer ? "" : "<rect width=\"100\" height=\"100\" fill=\"\(t.background)\"/>"
    let svg = """
    <svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
    \(bg)
    <g transform="translate(3015.71,4065.2295)"><path d="\(gPath)" fill="\(t.letter)"/></g>
    </svg>
    """
    let size = 1024
    guard let logo = NSImage(data: Data(svg.utf8)) else { fatalError("SVG не прочитан") }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    logo.draw(in: NSRect(x: 0, y: 0, width: size, height: size))

    // Значок приложения на месте точки логотипа (центр 80.6; 26.6 из 100).
    let cfg = NSImage.SymbolConfiguration(pointSize: 150, weight: .heavy)
    if let sym = NSImage(systemSymbolName: badge, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        let tinted = NSImage(size: sym.size, flipped: false) { r in
            sym.draw(in: r)
            t.accent.set()
            r.fill(using: .sourceAtop)
            return true
        }
        let w = sym.size.width, h = sym.size.height
        let cx = 0.806 * Double(size), cy = (1 - 0.266) * Double(size)
        tinted.draw(in: NSRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h))
    }
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 3, let theme = themes[args[2]] else {
    print("usage: make-icons.swift <sf-symbol> <out.png> <light|dark> [layer]"); exit(1)
}
render(badge: args[0], to: args[1], theme: theme, layer: args.count > 3 && args[3] == "layer")
