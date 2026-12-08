// Shared Switch-style launcher UI components (card layout, Equatable setting rows, symbols, sliding choice,
// Advanced navigation list, LAN peers, Prewarm rows, Env file section, and NACP publisher reader).
// Used by both the Mac settings window (dm/mac/Launcher.swift) and the iOS launcher (dm/ios/Sources/Launcher.swift).
import Compression
import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

extension LauncherModel {
    func binding(_ s: Setting) -> Binding<String> { Binding(get: { self.values[s.env] ?? s.def }, set: { self.values[s.env] = $0 }) }
}

/// Raw deflate (RFC 1951) to exactly `size` bytes, or nil: a newer SDK's compressed title area in control.nacp (LauncherPublisher)
private func inflateRawDeflate(_ data: Data, to size: Int) -> Data? {
    var out = [UInt8](repeating: 0, count: size + 1)
    let n = data.withUnsafeBytes { src -> Int in
        guard let base = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
        return compression_decode_buffer(&out, out.count, base, data.count, nil, COMPRESSION_ZLIB)
    }
    return n == size ? Data(out.prefix(size)) : nil
}

/// Reads the game's publisher from control.nacp (as dm/tools/nacp.py reads its name): the publisher beside the first language's name.
/// Checks $DM_APP_DM/control.nacp (iOS multi-program), Resources/dm/control.nacp (iOS), and Resources/control.nacp (Mac).
enum LauncherPublisher {
    static func read() -> String? {
        var candidates: [URL] = []
        if let dm = getenv("DM_APP_DM") {
            candidates.append(URL(fileURLWithPath: String(cString: dm)).appendingPathComponent("control.nacp"))
        }
        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("dm/control.nacp"))
            candidates.append(res.appendingPathComponent("control.nacp"))
        }
        for url in candidates {
            if let s = read(from: url) { return s }
        }
        return nil
    }

    static func read(from url: URL) -> String? {
        guard let whole = try? Data(contentsOf: url), !whole.isEmpty else { return nil }
        var area = whole.prefix(0x3000)
        if area.count >= 2 {   // newer SDKs deflate the title area: a u16 size, then raw deflate to 32 languages of 0x300 bytes
            let size = Int(area[area.startIndex]) | Int(area[area.startIndex + 1]) << 8
            if size > 0, size <= whole.count - 2, let z = inflateRawDeflate(whole.subdata(in: 2..<2 + size), to: 0x6000) { area = z }
        }
        let t = [UInt8](area)
        for i in 0..<(t.count / 0x300) where t[i * 0x300] != 0 {
            let p = t[(i * 0x300 + 0x200)..<(i * 0x300 + 0x300)].prefix { $0 != 0 }
            guard let s = String(bytes: p, encoding: .utf8), !s.isEmpty,
                  !s.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else { return nil }
            return s
        }
        return nil
    }
}

/// What a settings page says, in the phone's language. One copy for the three front ends that draw rows: the library's
/// game page (Library.swift), the one-game launcher (Launcher.swift) and the Mac window (dm/mac/Launcher.swift) -- the
/// last one does not compile Library.swift, so the helper cannot live there.
enum RowText {
    static var chinese: Bool { (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("zh") }
    static func t(_ zh: String, _ en: String) -> String { chinese ? zh : en }

    /// A section's name as a page shows it. The names come from dm/games/settings.tsv in English; a page in Chinese says
    /// them in Chinese rather than leaving four English words on an otherwise Chinese screen (坤哥 2026-12-08).
    static func section(_ name: String) -> String {
        guard chinese else { return name }
        switch name {
        case "Game": return "游戏"
        case "Controls": return "操作"
        case "Performance": return "性能"
        case "Shaders": return "着色器"
        case "Network": return "网络"
        case "Env file", "Env files": return "环境变量文件"
        default: return name
        }
    }
}

/// The window/screen surfaces, as the Switch's home menu has them: boxes raised in white on a light grey ground,
/// or dark grey cards on near-black in dark mode.
///
/// The pair follows **SwiftUI's** colour scheme, not UIKit's `userInterfaceStyle`. A page that decides its own scheme
/// (the library's game page reads the backdrop and picks black or white text for it) hands it down with
/// `.environment(\.colorScheme, ...)`; a `UIColor { $0.userInterfaceStyle }` closure never sees that, so on a phone set
/// to Light it kept painting a white box under white text -- the unreadable settings page of 2026-12-06.
enum Surface {
    #if os(macOS)
    static let groundColor = NSColor(name: "launcher.ground") { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.155, alpha: 1) : NSColor(white: 0.93, alpha: 1) }
    static let ground = Color(nsColor: groundColor)
    static let box = Color(nsColor: NSColor(name: "launcher.box") { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.215, alpha: 1) : .white })
    static func groundS(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(nsColor: NSColor(white: 0.155, alpha: 1)) : Color(nsColor: NSColor(white: 0.93, alpha: 1)) }
    static func boxS(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(nsColor: NSColor(white: 0.215, alpha: 1)) : .white }
    #elseif canImport(UIKit)
    static let ground = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.11, alpha: 1) : UIColor(white: 0.93, alpha: 1) })
    static let box = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.18, alpha: 1) : .white })
    static func groundS(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(white: 0.11) : Color(white: 0.93) }
    static func boxS(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(white: 0.18) : .white }
    #endif
}

/// Rows in a rounded box with hairlines between them, on the launcher's ground (Surface), the rows and hairlines inset 10 pt.
/// `inset: false` for a row that fills the box itself (a single navigation button).
struct Box<Rows: View>: View {
    var inset = true
    @ViewBuilder let rows: Rows
    /// The scheme the page hands down (the library's game page picks one for its backdrop), so a card is dark exactly
    /// when the text drawn on it is light.
    @Environment(\.colorScheme) private var scheme

    /// White on a phone, whatever the page's scheme: 坤哥 2026-12-08 -- the settings rows came out as white cards on one
    /// page, dark cards on another and bare text on a third, and "black on white" was the one that read best. A card is
    /// therefore white and its text dark everywhere (the `.environment(\.colorScheme, .light)` below), including on the
    /// library's game page, whose backdrop may be dark: dark page, white cards, black text -- one style, no transparency.
    /// macOS keeps the system's own light/dark cards, which is what its settings window has always looked like.
    private var card: Color {
        #if os(macOS)
        Surface.boxS(scheme)
        #else
        .white
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: rows) { subviews in
                ForEach(Array(subviews.enumerated()), id: \.element.id) { i, row in
                    if i > 0 { Divider().padding(.horizontal, 10) }
                    row.padding(.horizontal, inset ? 10 : 0).padding(.vertical, inset ? 8 : 0).frame(minHeight: inset ? 40 : 0)
                }
            }
        }
        #if !os(macOS)
        .environment(\.colorScheme, .light)
        #endif
        .background(card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A row's label: its symbol in the first line, the lines beside it. The symbol takes the accent colour while the row's setting differs from its tested default.
struct RowLabel<Lines: View>: View {
    let icon: String
    var changed = false
    var changedHelp = ""
    @ViewBuilder let lines: Lines

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            RowSymbol(name: icon).foregroundStyle(changed ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).frame(width: 20)
                #if os(macOS)
                .help(changed ? changedHelp : "")
                #endif
                .accessibilityLabel(changed ? changedHelp : "").accessibilityHidden(!changed)
            VStack(alignment: .leading, spacing: 4) { lines }
        }
    }
}

/// The game's icon as a Switch home-menu tile: a square with subtle corner rounding and shadow, or a controller glyph when the app has no icon.
struct GameIcon: View {
    let art: Image?
    let side: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.075, style: .continuous)
        Group {
            if let art {
                art.resizable().interpolation(.high).scaledToFill()
            } else {
                ZStack {
                    Rectangle().fill(.quaternary)
                    Image(systemName: "gamecontroller.fill").font(.system(size: side * 0.42)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.13), radius: side / 26, y: side / 70)
        .accessibilityHidden(true)
    }
}

/// The symbol before each setting's row (an SF Symbol's name, or one of `drawn`), by the variable the row sets.
/// Every row of dm/games/settings.tsv (Mac and iOS) has its symbol here, verified by test_launcher_storage.py.
enum Symbols {
    static let rows: [String: String] = [
        "DM_FPS_TARGET": "fps.bitmap",
        "DM_VARIABLE_STEP": "speedometer",
        "DM_FRAMEGEN": "film.stack",
        "DM_DYNAMIC_RESOLUTION": "square.resize",
        "DM_RENDER_SCALE": "arrow.up.left.and.arrow.down.right",
        "DM_OPMODE": "console.handheld",
        "DM_DISPLAY_RES": "tv",
        "DM_PRESENT_UPSCALE": "square.arrowtriangle.4.outward",
        "DM_UPSCALER": "sparkles",
        "DM_HDR": "sun.max",
        "DM_NVN_ANISO": "square.grid.3x3",
        "DM_LANG": "globe",
        "DM_FULLSCREEN": "macwindow",
        "DM_PAUSE_ON_FOCUS_LOSS": "pause.circle",
        "DM_VIEWPORT_CUSTOM": "rectangle.inset.filled",
        "DM_VIEWPORT_SCALE": "arrow.down.right.and.arrow.up.left",
        "DM_VIEWPORT_X": "arrow.left.and.right",
        "DM_VIEWPORT_Y": "arrow.up.and.down",
        "DM_ROTATION": "rotate.right",
        "DM_SHOW_FPS": "gauge.with.dots.needle.67percent",
        "DM_TOUCH_HAPTICS": "hand.tap",
        "DM_MENU_BUTTON": "gearshape",
        "DM_SCREEN_ASPECT": "aspectratio",
        "DM_RUMBLE": "water.waves",
        "DM_RUMBLE_GAIN": "dial.medium",
        "DM_RUMBLE_MIN": "line.3.horizontal.decrease",
        "DM_PAD_PRESS_TO_JOIN": "person.badge.plus",
        "DM_PAD_LETTERS": "a.circle",
        "DM_KBD_PLAYER": "keyboard",
        "DM_PAD_BACKGROUND": "macwindow.on.rectangle",
        "DM_STICK_DEADZONE_L": "l.joystick",
        "DM_STICK_DEADZONE_R": "r.joystick",
        "DM_SW2": "gamecontroller",
        "DM_NETWORK": "wifi",
        "DM_MIC": "mic",
        "DM_MIC_GAIN": "mic.and.signal.meter",
        "DM_PRESENT_SNAP": "square.3.layers.3d",
        "DM_PSO_MTL4": "bolt",
        "DM_PSO_PREBUILD": "hammer",
        "DM_PSO_WARM_MAX": "flame",
        "DM_NVN_ENC_THREAD": "cpu",
        "DM_FPS_HOLD": "timer",
        "DM_METAL_HUD": "chart.xyaxis.line",
    ]
    /// Symbols drawn here: the system has none for a frame rate, and its console symbols are a TV or a controller, not the console
    enum Drawn {
        case squares([String])   // rows of squares ("#")
        case console             // a handheld console: its body, its screen, a stick and a button
    }
    static let drawn: [String: Drawn] = [
        "fps.bitmap": .squares(["###.###.###",
                                "#...#.#.#..",
                                "##..###.###",
                                "#...#.....#",
                                "#...#...###"]),
        "console.handheld": .console,
    ]
}

/// A row's symbol: an SF Symbol, or one drawn here (Symbols.drawn), in the colour the row gives its symbol
struct RowSymbol: View {
    let name: String

    var body: some View {
        switch Symbols.drawn[name] {
        case .squares(let rows):
            let unit: CGFloat = 1.5
            Canvas { canvas, _ in
                for (y, row) in rows.enumerated() {
                    for (x, square) in row.enumerated() where square == "#" {
                        canvas.fill(Path(CGRect(x: CGFloat(x) * unit, y: CGFloat(y) * unit, width: unit, height: unit)), with: .foreground)
                    }
                }
            }
            .frame(width: CGFloat(rows.first?.count ?? 0) * unit, height: CGFloat(rows.count) * unit)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 0.75 }
        case .console:
            Canvas { canvas, _ in
                canvas.stroke(Path(roundedRect: CGRect(x: 0.7, y: 0.7, width: 18.6, height: 11.1), cornerRadius: 3.4), with: .foreground, style: StrokeStyle(lineWidth: 1.3))
                canvas.fill(Path(roundedRect: CGRect(x: 5.6, y: 3.2, width: 8.8, height: 6.1), cornerRadius: 1), with: .foreground)
                canvas.fill(Path(ellipseIn: CGRect(x: 2.3, y: 3.3, width: 2.2, height: 2.2)), with: .foreground)
                canvas.fill(Path(ellipseIn: CGRect(x: 15.5, y: 7, width: 2.2, height: 2.2)), with: .foreground)
            }
            .frame(width: 20, height: 12.5)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1.6 }
        case nil:
            Image(systemName: name)
        }
    }
}

/// One setting as a row: its symbol and name left, its control right (a switch; two or three short options side by side, a longer choice as a menu; a slider with its
/// value). What the setting does is behind an info button, not under every name. A setting that differs from its tested default is marked without moving anything: its
/// symbol takes the accent colour, and where the default is not plainly the other value (a slider, a choice of more than two) a Reset link stands after its name.
/// A row fixed by an env file or by the launch environment says so, and its control is disabled; out-of-range or nonfinite locked overrides render verbatim safely.
/// The row is drawn from its own value, not from the model: it is Equatable, so a change of one setting redraws only that row.
struct SettingLine: View, Equatable {
    let s: Setting
    let value: String
    let options: [[String]]   // filtered through offeredOptions (iOS 60 Hz / Low Power Mode)
    let fixedBy: String?      // "Set at launch", "Set by an env file", or nil
    let handheld: Bool        // the chosen console mode, for the render scale's size in pixels
    let set: (String) -> Void
    @State private var held: Bool?   // kept from slider drag start until end so dragging across the default does not flash Reset

    init(_ s: Setting, _ m: LauncherModel) {
        self.s = s
        let v = m.values[s.env] ?? s.def
        value = v
        options = offeredOptions(s, current: v)
        fixedBy = m.fixed.contains(s.env) ? (m.fromLaunch.contains(s.env) ? "Set at launch" : "Set by an env file") : nil
        handheld = s.base != nil && m.handheld
        set = { [weak m] in m?.values[s.env] = $0 }
    }
    static func == (a: SettingLine, b: SettingLine) -> Bool {
        a.s.env == b.s.env && a.value == b.value && a.options == b.options && a.fixedBy == b.fixedBy && a.handheld == b.handheld
    }

    private var differs: Bool { fixedBy == nil && !s.isDefault(value) }
    private var changed: Bool { held ?? differs }
    private var resets: Bool { s.kind == "range" || (s.kind == "choice" && options.count > 2) }
    private var segmented: Bool {
        guard (2...3).contains(options.count) else { return false }
        let room = SlidingChoice.width / CGFloat(options.count) - 16
        #if os(macOS)
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        return options.allSatisfy { ($0[1] as NSString).size(withAttributes: [.font: font]).width <= room }
        #elseif canImport(UIKit)
        let font = UIFont.preferredFont(forTextStyle: .callout)
        return options.allSatisfy { ($0[1] as NSString).size(withAttributes: [.font: font]).width <= room }
        #else
        return false
        #endif
    }
    private var defaultLabel: String {
        switch s.kind {
        case "choice": return options.first { $0[0] == s.def }?[1] ?? s.options?.first { $0[0] == s.def }?[1] ?? s.def
        case "range": return LauncherModel.rangeLabel(s, Double(s.def) ?? 0, handheld: handheld)
        default: return s.def == s.onValue ? "On" : "Off"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            RowLabel(icon: Symbols.rows[s.env] ?? "gearshape", changed: changed, changedHelp: "Changed. Tested default: \(defaultLabel)") {
                HStack(spacing: 6) {
                    // `layoutPriority(1)`: without it the control on the right takes its full width first and the
                    // label is squeezed to the point where SwiftUI breaks inside a word -- "Console mode" came out as
                    // "Consol / e / mode" on a 390 pt iPhone (reported 2026-12-06). The label now gets the space it asks
                    // for, one line, and a too-long name shrinks slightly instead of breaking.
                    Text(s.label).opacity(fixedBy == nil ? 1 : 0.5)
                        .lineLimit(1).minimumScaleFactor(0.85).layoutPriority(1)
                    if !s.note.isEmpty { InfoButton(title: s.label, text: s.note) }
                    if changed, resets {
                        // A glyph, not the word "Reset": in a settings column the word was given 40 pt and broke into one
                        // letter per line ("R / e / s / e / t", 坤哥 2026-12-08). A symbol cannot wrap, and the label it
                        // needs is in the accessibility text.
                        Button { set(s.def) } label: {
                            Image(systemName: "arrow.counterclockwise").font(.caption.weight(.semibold))
                                .frame(width: 22, height: 22)
                                .contentShape(.rect)
                        }
                            #if os(macOS)
                            .buttonStyle(.link)
                            .help(RowText.t("恢复测试默认值：\(defaultLabel)", "Tested default: \(defaultLabel)"))
                            #else
                            .buttonStyle(.plain).foregroundStyle(.tint)
                            .padding(-4)
                            #endif
                            .accessibilityLabel(RowText.t("把\(s.label)恢复成测试默认值 \(defaultLabel)",
                                                          "Reset \(s.label) to its tested default, \(defaultLabel)"))
                            .transition(.opacity)
                    }
                }
                if let fixedBy { Text(fixedBy).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            control.disabled(fixedBy != nil)
        }
        .animation(.easeOut(duration: 0.15), value: changed)
    }

    @ViewBuilder private var control: some View {
        switch s.kind {
        case "choice":
            if fixedBy != nil, !options.contains(where: { $0[0] == value }) {
                Text(value).foregroundStyle(.secondary).lineLimit(1)
            } else if segmented {
                SlidingChoice(title: s.label, options: options, value: value, set: set)
            } else {
                #if os(macOS)
                MenuChoice(title: s.label, options: options, value: value, set: set)
                #else
                Picker(s.label, selection: Binding(get: { value }, set: set)) {
                    ForEach(options, id: \.[0]) { Text($0[1]).tag($0[0]) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(.secondary)
                #endif
            }
        case "range":
            switch LauncherModel.rangeDisplay(s, raw: value, handheld: handheld) {
            case .slider(let current, let bounds, let step, let label):
                let binding = Binding<Double>(
                    get: { current },
                    set: { set(String(format: "%.2f", bounds.lowerBound + (($0 - bounds.lowerBound) / step).rounded() * step)) }
                )
                HStack(spacing: 10) {
                    Slider(value: binding, in: bounds) { held = $0 ? differs : nil }
                        .frame(width: s.base == nil ? 140 : 115)
                        .accessibilityLabel(s.label)
                        .accessibilityValue(label)
                    Text(label).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).frame(minWidth: 44, alignment: .trailing).fixedSize()
                }
            case .raw(let text):
                Text(text).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            }
        default:
            Toggle(s.label, isOn: Binding(get: { value == s.onValue }, set: { set($0 ? s.onValue : s.offValue) }))
                .labelsHidden().toggleStyle(.switch)
                #if os(macOS)
                .controlSize(.mini)
                #endif
        }
    }
}

/// What a setting does, on demand: a small info button after its name.
struct InfoButton: View {
    let title, text: String
    @State private var shown = false
    @State private var over = false

    /// The tap target, in points: the glyph is 14 pt, and a 26 pt square around it is what a thumb hits. The old shape
    /// was the glyph plus 4 pt of padding followed by `padding(-4)`, which shrank the button's own frame below the glyph:
    /// on the phone the button then answered only on its very centre, and the user row's "!" looked dead
    /// (坤哥 2026-12-08: "the exclamation mark after User does nothing either").
    static let side: CGFloat = 26

    var body: some View {
        Button { shown.toggle() } label: {
            Image(systemName: "info.circle").symbolVariant(shown ? .fill : .none)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(shown || over ? HierarchicalShapeStyle.primary : .secondary)
                .frame(width: Self.side, height: Self.side)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(text)
        #if os(macOS)
        .background(InfoPopover(text: text, shown: $shown))
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.1), value: over)
        .help(text)
        #else
        .popover(isPresented: $shown) {
            // The popover takes its content's ideal size, so the text must report its wrapped height; the scroll view keeps the largest text sizes readable.
            ScrollView {
                FittedWidth(cap: 260) { Text(text).font(.footnote) }
                    .padding(14)
            }
            .scrollBounceBehavior(.basedOnSize)
            // The popover has a minimum height; a one-line note is centred in it rather than pinned to the top.
            .defaultScrollAnchor(.center, for: .alignment)
            .presentationCompactAdaptation(.popover)
        }
        #endif
        .accessibilityLabel("About \(title)")
    }
}

#if !os(macOS)
/// Sizes its one subview to its single-line width up to `cap` (or a narrower proposed width), and to the height it takes when wrapped at that width:
/// a short note gets a small popover and a long one wraps at the cap instead of being clipped to one line's height.
private struct FittedWidth: Layout {
    let cap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let limit = proposal.width.flatMap { $0 > 0 ? min($0, cap) : nil } ?? cap
        let width = min(view.sizeThatFits(.unspecified).width, limit)
        return CGSize(width: width, height: view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}
#endif

#if os(macOS)
/// The Mac info button's popover: an NSPopover of a wrapping label, with a short fade in and out (honouring Reduce Motion).
/// A click on the info button is left to the button; every other click, Escape, a scroll or the app resigning active closes the popover.
private struct InfoPopover: NSViewRepresentable {
    let text: String
    @Binding var shown: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ anchor: NSView, context: Context) {
        context.coordinator.didClose = { shown = false }
        if shown { context.coordinator.open(text, at: anchor) } else { context.coordinator.close() }
    }
    static func dismantleNSView(_ anchor: NSView, coordinator: Coordinator) { coordinator.close(fade: false) }

    final class Coordinator: NSObject {
        var didClose: () -> Void = {}
        private var popover: NSPopover?
        private var monitor: Any?
        private var observer: NSObjectProtocol?

        func open(_ text: String, at anchor: NSView) {
            guard popover == nil, anchor.window != nil else { return }
            let label = NSTextField(wrappingLabelWithString: text)
            label.font = .preferredFont(forTextStyle: .callout)
            label.isSelectable = false
            label.translatesAutoresizingMaskIntoConstraints = false
            let box = NSView()
            box.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 14),
                label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -14),
                label.topAnchor.constraint(equalTo: box.topAnchor, constant: 12),
                label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -12),
                label.widthAnchor.constraint(equalToConstant: min(260, ceil(label.intrinsicContentSize.width))),
            ])
            let controller = NSViewController()
            controller.view = box
            let popover = NSPopover()
            popover.contentViewController = controller
            popover.behavior = .applicationDefined
            popover.animates = false
            self.popover = popover
            // The anchor is the whole 26 pt button (see InfoButton.side); 8 pt inside it keeps the popover's arrow
            // pointing at the glyph rather than at the button's edge.
            popover.show(relativeTo: anchor.bounds.insetBy(dx: 8, dy: 8), of: anchor, preferredEdge: anchor.isFlipped ? .maxY : .minY)
            if let bubble = box.window, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                bubble.alphaValue = 0
                NSAnimationContext.runAnimationGroup { $0.duration = 0.15; $0.timingFunction = CAMediaTimingFunction(name: .easeOut); bubble.animator().alphaValue = 1 }
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .scrollWheel]) { [weak self, weak anchor, weak box] event in
                guard let self, self.popover != nil else { return event }
                if event.type == .keyDown {
                    guard event.keyCode == 53 else { return event }   // Escape
                    self.close(); return nil
                }
                if let bubble = box?.window, event.window === bubble { return event }
                if event.type == .leftMouseDown, let anchor, event.window === anchor.window,
                   anchor.convert(anchor.bounds, to: nil).insetBy(dx: -3, dy: -3).contains(event.locationInWindow) { return event }
                self.close()
                return event
            }
            observer = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.close(fade: false) }
        }

        func close(fade: Bool = true) {
            guard let popover else { return }
            self.popover = nil
            if let monitor { NSEvent.removeMonitor(monitor) }
            if let observer { NotificationCenter.default.removeObserver(observer) }
            monitor = nil; observer = nil
            if fade, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let bubble = popover.contentViewController?.view.window {
                NSAnimationContext.runAnimationGroup({ $0.duration = 0.13; $0.timingFunction = CAMediaTimingFunction(name: .linear); bubble.animator().alphaValue = 0 }, completionHandler: { popover.close() })
            } else {
                popover.close()
            }
            didClose()
        }
    }
}

/// A longer choice as a menu on macOS, drawn as System Settings draws one: the chosen option, then the menu's chevrons in a small circle.
/// Under the pointer the circle grows into a rounded box around the option and chevrons, and clicking anywhere on the option or chevrons opens the menu.
/// The NSPopUpButton keeps normal AppKit hit-testing, keyboard focus and VoiceOver support; clicking the trailing chevron area or hover box forwards to it.
struct MenuChoice: View {
    let title: String
    let options: [[String]]   // [value, label]
    let value: String
    let set: (String) -> Void
    @State private var button = Weak()
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let lit = over && enabled
        HStack(spacing: 6) {
            PopUp(title: title, options: options, value: value, set: set, button: button)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.primary.opacity(lit ? 0 : 0.07)))
                .opacity(enabled ? 1 : 0.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .padding(.leading, 10).padding([.trailing, .vertical], 2)
        .background {
            ZStack {
                PointerOver { over = $0 }
                Button { button.view?.performClick(nil) } label: {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(lit ? 0.07 : 0)).contentShape(.rect)
                }
                .buttonStyle(.plain).focusable(false).accessibilityHidden(true)
            }
        }
        .padding(.leading, -10).padding([.trailing, .vertical], -2)
    }

    final class Weak { weak var view: NSPopUpButton? }

    private struct PopUp: NSViewRepresentable {
        let title: String
        let options: [[String]]
        let value: String
        let set: (String) -> Void
        let button: Weak

        func makeCoordinator() -> Coordinator { Coordinator() }
        func makeNSView(context: Context) -> NSPopUpButton {
            let b = NSPopUpButton(frame: .zero, pullsDown: false)
            b.isBordered = false
            (b.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
            b.target = context.coordinator
            b.action = #selector(Coordinator.chose(_:))
            b.setAccessibilityLabel(title)
            return b
        }
        func updateNSView(_ b: NSPopUpButton, context: Context) {
            context.coordinator.set = set
            button.view = b
            if b.itemArray.map(\.title) != options.map({ $0[1] }) {
                b.removeAllItems()
                for o in options {
                    let item = NSMenuItem(title: o[1], action: nil, keyEquivalent: "")
                    item.representedObject = o[0]
                    b.menu?.addItem(item)
                }
            }
            if let i = options.firstIndex(where: { $0[0] == value }), b.indexOfSelectedItem != i { b.selectItem(at: i) }
            b.isEnabled = context.environment.isEnabled
        }
        func sizeThatFits(_ proposal: ProposedViewSize, nsView b: NSPopUpButton, context: Context) -> CGSize? { b.intrinsicContentSize }

        final class Coordinator: NSObject {
            var set: (String) -> Void = { _ in }
            @objc func chose(_ b: NSPopUpButton) { if let v = b.selectedItem?.representedObject as? String { set(v) } }
        }
    }
}

/// Whether the pointer is over a view's rectangle: an AppKit tracking area that lets clicks pass through to the controls above/below it.
private struct PointerOver: NSViewRepresentable {
    let changed: (Bool) -> Void
    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ area: Area, context: Context) { area.changed = changed }

    final class Area: NSView {
        var changed: (Bool) -> Void = { _ in }
        private var inside = false { didSet { if inside != oldValue { changed(inside) } } }
        override init(frame: NSRect) {
            super.init(frame: frame)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
            NotificationCenter.default.addObserver(self, selector: #selector(look), name: NSMenu.didEndTrackingNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(look), name: NSApplication.didResignActiveNotification, object: nil)
        }
        required init?(coder: NSCoder) { nil }
        deinit { NotificationCenter.default.removeObserver(self) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func mouseEntered(with event: NSEvent) { inside = true }
        override func mouseExited(with event: NSEvent) { inside = false }
        @objc private func look() {
            guard let w = window, NSApp.isActive else { inside = false; return }
            inside = visibleRect.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil))
        }
    }
}
#endif

/// A choice of two or three short options as one control: equal-width segments in a track with an accent-coloured sliding thumb.
/// Dragging outside cancels before release; left/right arrows (macOS) and VoiceOver adjust it.
struct SlidingChoice: View {
    let title: String
    let options: [[String]]   // [value, label]
    let value: String
    let set: (String) -> Void
    @State private var held: Int?
    @Environment(\.isEnabled) private var enabled
    #if os(macOS)
    @Environment(\.controlActiveState) private var active
    #endif
    @Environment(\.accessibilityReduceMotion) private var still

    #if os(macOS)
    static let width: CGFloat = 200, height: CGFloat = 24
    #else
    static let width: CGFloat = 204, height: CGFloat = 30
    #endif

    private var isKey: Bool {
        #if os(macOS)
        return active != .inactive && enabled
        #else
        return enabled
        #endif
    }

    var body: some View {
        let count = max(options.count, 1), cell = Self.width / CGFloat(count)
        let chosen = options.firstIndex { $0[0] == value } ?? 0, at = held ?? chosen
        let key = isKey
        let thumb = RoundedRectangle(cornerRadius: 6)
            .frame(width: cell - 4, height: Self.height - 4)
            .scaleEffect(held == nil ? 1 : 0.96)
            .offset(x: (CGFloat(at) - CGFloat(count - 1) / 2) * cell)
        let hitBounds = CGRect(x: -16, y: -24, width: Self.width + 32, height: Self.height + 48)
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.08))
            if !options.isEmpty {
                thumb.foregroundStyle(key ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.18)))
                labels(cell).foregroundStyle(.primary)
                if key { labels(cell).foregroundStyle(.white).mask(thumb) }
            }
        }
        .frame(width: Self.width, height: Self.height)
        .animation(still ? nil : .spring(duration: 0.25, bounce: 0), value: at)
        .animation(.easeOut(duration: 0.1), value: held == nil)
        .opacity(enabled ? 1 : 0.5)
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag in
                guard !options.isEmpty, hitBounds.contains(drag.location) else { held = nil; return }
                held = min(max(Int(drag.location.x / cell), 0), count - 1)
            }
            .onEnded { _ in
                if let held, options.indices.contains(held), held != chosen { set(options[held][0]) }
                held = nil
            })
        #if os(macOS)
        .focusable(interactions: .activate)
        .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 8))
        .onMoveCommand { direction in
            let next = chosen + (direction == .right ? 1 : direction == .left ? -1 : 0)
            if next != chosen, options.indices.contains(next) { set(options[next][0]) }
        }
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(options.indices.contains(chosen) ? options[chosen][1] : "")
        .accessibilityAdjustableAction { direction in
            let next = chosen + (direction == .increment ? 1 : -1)
            if options.indices.contains(next) { set(options[next][0]) }
        }
    }

    private func labels(_ cell: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.[0]) { Text($0[1]).font(.callout).lineLimit(1).frame(width: cell) }
        }
    }
}

/// The navigation row on the main page that pushes into the secondary Advanced settings list — or, on a page that has no
/// second level (the library's game page), the row that opens and closes that list in place. `opened` flips the chevron and
/// is what says the same tap closes it again (坤哥 2026-12-08: a second "hide" button at the far bottom was hard to reach and
/// cut off, and one row that toggles needs no second control).
struct AdvancedNavRow: View {
    let changed: Int
    var opened = false
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                RowSymbol(name: "slider.horizontal.3").foregroundStyle(changed > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).frame(width: 20)
                Text(RowText.t("高级设置", "Advanced settings"))
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                if changed > 0 {
                    Text(RowText.t(changed == 1 ? "改了 1 项" : "改了 \(changed) 项",
                                   changed == 1 ? "1 changed" : "\(changed) changed"))
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(changed)))
                }
                Image(systemName: opened ? "chevron.down" : "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10).padding(.vertical, 8).frame(minHeight: 40)
            .contentShape(.rect)
        }
        .buttonStyle(PressRow())
        .animation(.snappy(duration: 0.2), value: changed)
        .accessibilityHint(RowText.t(opened ? "收起高级设置" : "展开高级设置",
                                     opened ? "Closes advanced settings" : "Opens advanced settings"))
    }
}

/// The line under a page's settings: back to the game's tested defaults, and where a changed choice is kept.
/// One line at the bottom of the main list, as it always was (坤哥 2026-12-08): the advanced list had its own copy of the
/// button, in English, under a page that was already in the phone's language.
struct ResetLine: View {
    @ObservedObject var m: LauncherModel

    var body: some View {
        HStack(spacing: 10) {
            Button(RowText.t("恢复测试默认值", "Reset to tested defaults")) { m.reset() }
                .font(.footnote.weight(.semibold))
                .disabled(!m.changed)
                .fixedSize()
            Spacer(minLength: 8)
            Text(RowText.t("改动在点 PLAY 时保存", "Saved when you press PLAY"))
                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

/// A plain row that dims while pressed: feedback on the press, not only on the release
struct PressRow: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
    }
}

@_silgen_name("dm_lan_discovery_start")
private func dm_lan_discovery_start()
@_silgen_name("dm_lan_request_access")
private func dm_lan_request_access()
@_silgen_name("dm_lan_discovery_stop")
private func dm_lan_discovery_stop()
@_silgen_name("dm_lan_apply_saved_peers")
private func dm_lan_apply_saved_peers()

// LAN play is off until DM_NETWORK=lan. Turning it on starts discovery, which is what asks for local network access.
// The system alert can reject that first attempt. Discovery keeps waiting, and the player's choice stays lan.
enum LanPlay {
    static func applySavedPeers() { dm_lan_apply_saved_peers() }

    /// Saved peers, then discovery. The Mac launcher only asks for permission. The game process is the one that advertises, so the two do not look like two consoles.
    static func enable() {
        dm_lan_apply_saved_peers()
        #if os(macOS)
        dm_lan_request_access()
        #else
        dm_lan_discovery_start()
        #endif
    }

    static func follow(_ model: LauncherModel) {
        let on = model.values["DM_NETWORK"] == "lan"
        if on {
            if !model.fixed.contains("DM_NETWORK") { setenv("DM_NETWORK", "lan", 1) }
            enable()
        } else {
            if !model.fixed.contains("DM_NETWORK") { setenv("DM_NETWORK", "off", 1) }
            dm_lan_discovery_stop()
        }
    }

    /// Play does not wait on the system prompt. The player's choice stays lan while access is still unavailable.
    static func finish() {
        guard let v = getenv("DM_NETWORK"), String(cString: v) == "lan" else { return }
        enable()
    }
}

/// LAN peer addresses in the secondary Advanced list while LAN play is enabled.
struct LanPeersRow: View {
    @ObservedObject var m: LauncherModel
    @AppStorage("launcher.DM_LAN_PEERS") private var saved = ""
    @State private var text = ""

    private var locked: Bool { m.fixed.contains("DM_LAN_PEERS") }
    private var fixedBy: String? { locked ? (m.fromLaunch.contains("DM_LAN_PEERS") ? "Set at launch" : "Set by an env file") : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RowLabel(icon: "person.2", changed: !locked && !text.isEmpty, changedHelp: "Custom LAN peer addresses set") {
                HStack(spacing: 6) {
                    Text("Players on this network").opacity(locked ? 0.5 : 1)
                    InfoButton(title: "Players on this network",
                               text: "Addresses of the other players, separated by commas, when they do not appear on their own. Each must be on this Wi-Fi or Ethernet.")
                }
                if let fixedBy { Text(fixedBy).font(.footnote).foregroundStyle(.secondary) }
            }
            TextField("192.168.0.101, 192.168.0.102", text: $text)
                .textFieldStyle(.roundedBorder)
                .disabled(locked)
                .padding(.leading, 30)
                .onChange(of: text) { _, new in
                    guard !locked else { return }
                    if !m.ignoreSaved { saved = new }
                    if new.isEmpty { unsetenv("DM_LAN_PEERS") } else { setenv("DM_LAN_PEERS", new, 1) }
                    LanPlay.applySavedPeers()
                }
        }
        .onAppear {
            if locked, let v = getenv("DM_LAN_PEERS") { text = String(cString: v) }
            else if m.ignoreSaved { if let v = getenv("DM_LAN_PEERS") { text = String(cString: v) } }
            else { text = saved }
        }
    }
}

/// Prewarm manifest update row on the main page (PrewarmUpload.swift PrewarmManifestUpdate), styled to match the card layout.
struct PrewarmManifestRow: View {
    @State private var updating = false
    @State private var status = PrewarmManifestUpdate.installedSummary() ?? PrewarmManifestUpdate.defaultDetail

    var body: some View {
        HStack(spacing: 12) {
            RowLabel(icon: "arrow.down.circle") {
                Text(PrewarmManifestUpdate.label)
                Text(status).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if updating { ProgressView().controlSize(.small) }
            Button("Update") {
                updating = true
                status = "Checking GitHub…"
                PrewarmManifestUpdate.update { result in
                    updating = false
                    switch result {
                    case .updated(let n):
                        status = "Updated (\(n.formatted()) pipelines). New pipelines prepare on next launch."
                    case .upToDate(let n):
                        status = n > 0 ? "Already up to date (\(n.formatted()) pipelines)." : "Already up to date."
                    case .notFound:
                        status = "No online prewarm list for this game yet."
                    case .failed(let message):
                        status = "Update failed: \(message)"
                    }
                }
            }
            .disabled(updating)
        }
    }
}

/// Automatic prewarm list contribution row on the main page (PrewarmUpload.swift PrewarmUpload), styled to match the card layout.
struct PrewarmUploadRow: View {
    @AppStorage(PrewarmUpload.setting) private var enabled = true

    var body: some View {
        HStack(spacing: 12) {
            RowLabel(icon: "arrow.up.circle") {
                HStack(spacing: 6) {
                    Text(PrewarmUpload.label)
                    InfoButton(title: PrewarmUpload.label, text: PrewarmUpload.detail)
                }
            }
            Spacer(minLength: 8)
            Toggle(PrewarmUpload.label, isOn: Binding(get: { enabled }, set: { PrewarmUpload.setEnabled($0) }))
                .labelsHidden().toggleStyle(.switch)
                #if os(macOS)
                .controlSize(.mini)
                #endif
        }
    }
}

/// The env files read before the launcher (Mac: ~/Library/Application Support/nxnative/<title ID>/env.txt then Resources/dm/env.txt;
/// iOS: Documents/env.txt then Resources/dm/env.txt), each with the variables that took effect from it (DM_ENV_FILE_KEYS) and the value the game gets.
enum EnvFiles {
    struct File { let path: String; let lines: [(key: String, value: String)] }

    /// The name of every variable the env files in play set, whether or not it took effect (DM_ENV_FILE_KEYS and
    /// DM_ENV_LAUNCH_KEYS are what actually did).
    static var activeKeys: Set<String> {
        let file = getenv("DM_ENV_FILE_KEYS").map { String(cString: $0) } ?? ""
        let launch = getenv("DM_ENV_LAUNCH_KEYS").map { String(cString: $0) } ?? ""
        return Set((file + " " + launch).split(separator: " ").map(String.init))
    }

    /// The env files this build reads, each with its variables. Until 2026-12-08 this returned nothing unless
    /// DM_ENV_FILE_KEYS was non-empty, and that variable only holds the names an env file *set* at boot: a player with
    /// no Documents/env.txt got no list at all, on every library game, although the game's own dm/env.txt was right
    /// there (坤哥 2026-12-08: "env 文件清单也还是没有显示"). The files are read now, and the row says which lines are
    /// in effect (activeKeys).
    static var read: [File] {
        var paths: [String] = []
        #if os(macOS)
        if let id = Bundle.main.object(forInfoDictionaryKey: "DMTitleID") as? String, !id.isEmpty {
            paths.append(NSHomeDirectory() + "/Library/Application Support/nxnative/\(id)/env.txt")
        }
        #else
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            paths.append(docs.appendingPathComponent("env.txt").path)
        }
        #endif
        if let res = Bundle.main.resourcePath { paths.append(res + "/dm/env.txt") }
        #if !os(macOS)
        // A library package keeps each game's env file inside its own framework, not in the app's Resources (the one-game
        // package does put it in Resources/dm/env.txt, which the line above reads). Only the game this page is about is
        // listed: twelve frameworks would otherwise print twelve files, eleven of them for games not on screen. The page
        // names its game through PageTitleID before this body is drawn (Library.swift GameDetail's .task).
        if let fws = Bundle.main.privateFrameworksURL {
            let found = (try? FileManager.default.contentsOfDirectory(atPath: fws.path)) ?? []
            let mine = PageTitleID.current.map { "DmGame\($0).framework" }
            for name in found.sorted() where name.hasPrefix("DmGame") && name.hasSuffix(".framework") {
                if let mine = mine, name != mine { continue }
                let p = fws.appendingPathComponent(name).appendingPathComponent("dm/env.txt").path
                if FileManager.default.fileExists(atPath: p) { paths.append(p) }
            }
        }
        #endif
        var taken = Set<String>()
        return paths.compactMap { path in
            guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
            let lines: [(key: String, value: String)] = text.split(whereSeparator: \.isNewline).compactMap { raw in
                let line = raw.trimmingCharacters(in: .whitespaces)
                guard !line.hasPrefix("#"), let eq = line.firstIndex(of: "="), eq != line.startIndex else { return nil }
                let key = line[..<eq].trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty, taken.insert(key).inserted else { return nil }
                let live = key.withCString { getenv($0).map { String(cString: $0) } }
                return (key, live ?? String(line[line.index(after: eq)...]))
            }
            return lines.isEmpty ? nil : File(path: path, lines: lines)
        }
    }

    static func shown(_ path: String) -> String {
        #if os(macOS)
        if let res = Bundle.main.resourcePath, path.hasPrefix(res + "/") { return "Packed into the app (Contents/Resources" + path.dropFirst(res.count) + ")" }
        return path.hasPrefix(NSHomeDirectory() + "/") ? "~" + path.dropFirst(NSHomeDirectory().count) : path
        #else
        if let res = Bundle.main.resourcePath, path.hasPrefix(res + "/") { return "Packed into the app (dm/env.txt)" }
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
           path.hasPrefix(docs.path + "/") { return String(path.dropFirst(docs.path.count + 1)) }
        return path
        #endif
    }
}

/// Shared secondary Advanced settings list body: non-basic settings grouped by section, LAN peers when LAN play is on,
/// active Env file overrides, and Reset to Tested Defaults.
struct AdvancedSettingsContent: View {
    @ObservedObject var m: LauncherModel

    var body: some View {
        let sections = m.sections(basic: false).filter { !m.rows(in: $0, basic: false).isEmpty }
        let showPeers = m.values["DM_NETWORK"] == "lan"
        let peersInControls = showPeers && sections.contains("Controls")
        let files = EnvFiles.read
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.element) { i, section in
                let rows = m.rows(in: section, basic: false)
                Text(RowText.section(section)).font(.headline).padding(.leading, 10).padding(.top, i == 0 ? 4 : 24).padding(.bottom, 8)
                Box {
                    ForEach(rows) { SettingLine($0, m).equatable() }
                    if peersInControls && section == "Controls" { LanPeersRow(m: m) }
                }
            }
            if showPeers && !peersInControls {
                Text(RowText.section("Network")).font(.headline).padding(.leading, 10).padding(.top, sections.isEmpty ? 4 : 24).padding(.bottom, 8)
                Box { LanPeersRow(m: m) }
            }
            if !files.isEmpty {
                Text(RowText.section(files.count == 1 ? "Env file" : "Env files")).font(.headline).padding(.leading, 10).padding(.top, 24).padding(.bottom, 8)
                ForEach(Array(files.enumerated()), id: \.offset) { i, file in
                    Box {
                        ForEach(file.lines, id: \.key) { line in
                            HStack(spacing: 8) {
                                Text(line.key).font(.system(.body, design: .monospaced)).lineLimit(1).layoutPriority(1)
                                if let name = m.settings.first(where: { $0.env == line.key })?.label { Text(name).foregroundStyle(.secondary).lineLimit(1) }
                                Spacer(minLength: 12)
                                if !EnvFiles.activeKeys.contains(line.key) {
                                    Text(RowText.t("未生效", "not in use")).font(.caption2).foregroundStyle(.secondary)
                                }
                                Text(line.value).font(.system(.body, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                    #if os(macOS)
                                    .help(line.value)
                                    #endif
                            }
                            .textSelection(.enabled)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(EnvFiles.shown(file.path)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            #if os(macOS)
                            .help(file.path)
                            #endif
                        #if os(macOS)
                        Spacer(minLength: 8)
                        Button("Show in Finder") { NSWorkspace.shared.selectFile(file.path, inFileViewerRootedAtPath: "") }.buttonStyle(.link)
                        #endif
                    }
                    .font(.footnote)
                    .padding(.horizontal, 10).padding(.top, 6).padding(.bottom, i == files.count - 1 ? 0 : 12)
                }
            }
            // No reset button here any more: the main list's last line has it, in the page's language, and a second copy at
            // the bottom of a long list was both redundant and hard to reach (坤哥 2026-12-08). The extra bottom padding
            // keeps the last row clear of the home indicator.
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 40)
    }
}
