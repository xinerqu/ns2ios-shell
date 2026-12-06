// GameData.swift — the game-data page of the library (a shell app that holds several games).
//
// What this manages, and what it does not: a game's data is the folder Documents/ns2ios/games/<title ID>/ the player copies
// in with the Files app (romfs.img, msl/, aoc/, temp/, pso/). It is NOT in the IPA, so it survives everything the package
// does: pack a game out of the app on the PC and the folder stays on the phone, unreadable by anything, because the library
// lists Frameworks/DmGame<tid>.framework and nothing lists Documents. Those are the orphans this page exists for: N games in
// the app, N + X data folders on the device.
//
// Saves (ns2ios/saves/<tid>), cheats (ns2ios/cheats/<tid>), pictures (ns2ios/art, ns2ios/fetched) and the last-played file
// (ns2ios/state.json) are the player's, not the package's: deleting data leaves all of them alone, and the confirmation says so.
//
// Deleting a folder whose game IS in the app is allowed too: the game then shows "Game data missing" and Play is greyed until
// the folder comes back. The checks that keep this file from ever touching anything else are in `folder(for:)`: the name must
// be 16 hex digits, the result must be exactly ns2ios/games/<that name>, a real directory, not a link.
import SwiftUI
import UIKit
import Foundation   // FileManager, JSONDecoder, ByteCountFormatter, fputs/stderr (CheatsView.swift has the same three)

// MARK: - Strings

private enum DataText {
    static var chinese: Bool {
        (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("zh")
    }
    static func t(_ zh: String, _ en: String) -> String { chinese ? zh : en }
}

private func bytesText(_ n: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    f.allowedUnits = [.useMB, .useGB]
    return f.string(fromByteCount: n)
}

// MARK: - One data folder

struct GameDataItem: Identifiable, Equatable {
    let tid: String
    let name: String?        // the framework's name, when the game is still in the app
    let installed: Bool      // Frameworks/DmGame<tid>.framework is in this app
    let romfsOK: Bool        // romfs.img exists and is not empty: what "playable" means to the library page
    var bytes: Int64         // everything under ns2ios/games/<tid>
    let lastPlayed: Double?  // from ns2ios/state.json, so an orphan can still say when it was played
    var id: String { tid }

    /// 不是 16 位十六进制、或者不是目录：列出来（总得让人看见），但不给删除按钮。
    var recognizable: Bool { GameDataStore.isTID(tid) }
}

// MARK: - Store

final class GameDataStore: ObservableObject {
    @Published private(set) var items: [GameDataItem] = []
    @Published private(set) var scanning = false
    @Published private(set) var scanned = false       // 扫完过一次：没有这一位，打开页面会先闪一下「还没有数据」
    @Published private(set) var free: Int64?          // what the device says is left, or nil when it says nothing
    @Published private(set) var busy = false          // a delete is running
    @Published private(set) var current: String?      // the folder being deleted now
    @Published private(set) var done = 0
    @Published private(set) var total = 0
    @Published private(set) var freed: Int64 = 0      // the last run
    @Published private(set) var failures: [String] = []
    /// 库页用：框架几个、数据几份、其中几份没有对应的游戏（只数目录，不算大小，库页每次出现都能跑）。
    @Published private(set) var counts: (installed: Int, data: Int, orphan: Int) = (0, 0, 0)

    /// 数据变了（删完）：库页重扫一遍，被删掉数据的游戏立刻变成「缺少游戏数据」。
    var onChanged: (() -> Void)?

    var orphans: [GameDataItem] { items.filter { !$0.installed } }

    // MARK: roots

    private static var documents: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    }
    /// Documents/ns2ios/games — created when missing, since main.m makes it before a game starts anyway.
    static func gamesRoot() -> URL? {
        guard let docs = documents else { return nil }
        let root = docs.appendingPathComponent("ns2ios/games", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    static func isTID(_ tid: String) -> Bool {
        guard tid.count == 16 else { return false }
        return tid.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) || ("A"..."F").contains($0) }
    }

    /// The one place that decides which folder may be deleted. Everything else goes through it.
    /// Refuses: a name that is not 16 hex digits, a path that is not exactly <root>/<tid>, a link, a file.
    static func folder(root: URL, tid: String) -> URL? {
        guard isTID(tid) else { return nil }
        let url = root.appendingPathComponent(tid, isDirectory: true)
        let normalizedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        let parent = url.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
        guard parent.path == normalizedRoot.path else { return nil }
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values?.isDirectory == true, values?.isSymbolicLink != true else { return nil }
        return url
    }

    // MARK: scan

    /// 库页要的那两个数：几份数据、其中几份没有对应的游戏（不算大小）。
    /// 只比目录名与 framework 的名字：不读 game.json，库页每次出现都能立刻跑完。
    func countQuickly() {
        let fm = FileManager.default
        guard let root = Self.gamesRoot(),
              let names = try? fm.contentsOfDirectory(atPath: root.path) else { return }
        var installed: Set<String> = []
        if let dir = Bundle.main.privateFrameworksURL,
           let items = try? fm.contentsOfDirectory(atPath: dir.path) {
            for f in items where f.hasPrefix("DmGame") && f.hasSuffix(".framework") {
                installed.insert(String(f.dropFirst(6).dropLast(10)).uppercased())   // DmGame<16 hex>.framework
            }
        }
        var data = 0, orphan = 0
        for n in names where Self.isTID(n) {
            guard (try? root.appendingPathComponent(n).resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
            data += 1
            if !installed.contains(n.uppercased()) { orphan += 1 }
        }
        counts = (installed.count, data, orphan)
    }

    func scan() {
        guard !scanning else { return }
        scanning = true
        fputs("data: scanning Documents/ns2ios/games\n", stderr)
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            var out: [GameDataItem] = []
            let played = Self.lastPlayed()
            let root = Self.gamesRoot()

            // the names the app knows, and their names as the library shows them
            var known: [String: (name: String, romfs: Bool)] = [:]
            if let dir = Bundle.main.privateFrameworksURL,
               let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil,
                                                       options: [.skipsHiddenFiles]) {
                for item in items {
                    let file = item.lastPathComponent
                    guard file.hasPrefix("DmGame"), file.hasSuffix(".framework") else { continue }
                    guard let data = try? Data(contentsOf: item.appendingPathComponent("game.json")),
                          let m = try? JSONDecoder().decode(GameManifest.self, from: data) else { continue }
                    let romfs = root.map { Self.hasImage($0.appendingPathComponent(m.title_id).appendingPathComponent("romfs.img")) } ?? false
                    known[m.title_id.uppercased()] = (localizedName(m.names ?? [:], fallback: m.name), romfs)
                }
            }

            if let root, let names = try? fm.contentsOfDirectory(atPath: root.path) {
                for n in names.sorted() {
                    let url = root.appendingPathComponent(n, isDirectory: true)
                    guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
                    let tid = n.uppercased()
                    if let hit = known[tid] {
                        out.append(GameDataItem(tid: n, name: hit.name, installed: true, romfsOK: hit.romfs,
                                                bytes: 0, lastPlayed: played[tid] ?? played[n]))
                    } else {
                        out.append(GameDataItem(tid: n, name: nil, installed: false, romfsOK: Self.hasImage(url.appendingPathComponent("romfs.img")),
                                                bytes: 0, lastPlayed: played[tid] ?? played[n]))
                    }
                }
                // sizes last, one folder at a time: the walk is metadata only, but a 14 GB image still costs a stat each time
                for i in out.indices { out[i].bytes = Self.size(of: root.appendingPathComponent(out[i].tid)) }
            }

            // 孤立项排前面（这份页面的理由），然后是有数据的，再按大小
            out.sort { a, b in
                if a.installed != b.installed { return !a.installed }
                if a.bytes != b.bytes { return a.bytes > b.bytes }
                return a.tid < b.tid
            }
            var freeSpace: Int64?
            if let root,
               let v = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]) {
                freeSpace = v.volumeAvailableCapacityForImportantUsage
            }
            DispatchQueue.main.async {
                self.items = out
                self.free = freeSpace
                self.scanning = false
                self.scanned = true
                self.countQuickly()
                fputs("data: scan \(out.count) folder(s), \(out.filter { !$0.installed }.count) orphan(s), free \(bytesText(self.free ?? 0))\n", stderr)
            }
        }
    }

    static func hasImage(_ url: URL) -> Bool {
        guard let a = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = a[.size] as? NSNumber else { return false }
        return size.int64Value > 0
    }

    /// Metadata only: the walk reads directory entries and file sizes, never the game files themselves.
    static func size(of dir: URL) -> Int64 {
        var total: Int64 = 0
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey]
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: keys,
                                                     options: [], errorHandler: { _, _ in true }) else { return 0 }
        for case let url as URL in e {
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return total
    }

    static func lastPlayed() -> [String: Double] {
        guard let docs = documents,
              let data = try? Data(contentsOf: docs.appendingPathComponent("ns2ios/state.json")),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let games = root["games"] as? [String: Any] else { return [:] }
        var out: [String: Double] = [:]
        for (tid, v) in games { if let n = v as? NSNumber { out[tid] = n.doubleValue } }
        return out
    }

    // MARK: delete

    func delete(_ targets: [GameDataItem]) {
        guard !busy, !targets.isEmpty, let root = Self.gamesRoot() else { return }
        busy = true
        total = targets.count
        done = 0
        current = nil
        freed = 0
        failures = []
        fputs("data: delete \(targets.count) folder(s), \(bytesText(targets.reduce(0) { $0 + $1.bytes }))\n", stderr)
        DispatchQueue.global(qos: .userInitiated).async {
            var freed: Int64 = 0
            var failures: [String] = []
            for (n, item) in targets.enumerated() {
                DispatchQueue.main.async { self.current = item.tid; self.done = n }
                guard let url = Self.folder(root: root, tid: item.tid) else {
                    fputs("data: delete \(item.tid) refused (not a 16-hex folder directly under ns2ios/games)\n", stderr)
                    failures.append(item.tid)
                    continue
                }
                do {
                    try FileManager.default.removeItem(at: url)
                    freed += item.bytes
                    fputs("data: delete \(item.tid) ok (\(bytesText(item.bytes)))\n", stderr)
                } catch {
                    fputs("data: delete \(item.tid) failed (\(error))\n", stderr)
                    failures.append(item.tid)
                }
            }
            DispatchQueue.main.async {
                self.busy = false
                self.current = nil
                self.done = self.total
                self.freed = freed
                self.failures = failures
                self.scan()
                self.onChanged?()
            }
        }
    }
}

// game.json is read through Library.swift's GameManifest and its localizedName(), so a name shows the same way on both pages.

// MARK: - The page

struct GameDataPage: View {
    @ObservedObject var store: GameDataStore
    @Environment(\.dismiss) private var dismiss

    @State private var pending: [GameDataItem] = []   // 等确认的那一批（一份或多份）

    private var freeAfter: Int64 { (store.free ?? 0) + pending.reduce(0) { $0 + $1.bytes } }
    private var ink: Color { .white }
    private var inkWeak: Color { Color(white: 0.72) }
    private var card: Color { Color(white: 0.11) }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(white: 0.06).ignoresSafeArea()
                if store.scanned && store.items.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "externaldrive").font(.system(size: 34)).foregroundStyle(ink.opacity(0.3))
                        Text(DataText.t("设备上还没有游戏数据", "No game data on this device"))
                            .font(.headline).foregroundStyle(ink.opacity(0.85))
                        Text(DataText.t("游戏数据是「文件」App 里这个 App 的 ns2ios/games/<TID>/ 文件夹，拷进去之后这里会列出来。",
                                        "Game data is the ns2ios/games/<TID>/ folder in this app's Files folder; copy one in and it is listed here."))
                            .font(.footnote).foregroundStyle(inkWeak).multilineTextAlignment(.center).padding(.horizontal, 28)
                    }
                } else {
                    VStack(spacing: 0) {
                        summary
                        ScrollView {
                            LazyVStack(spacing: 10) { rows }
                                .padding(.horizontal, 18)
                                .padding(.top, 8)
                                .padding(.bottom, 28)
                        }
                        .refreshable { store.scan() }
                    }
                }
                if store.busy { deletingOverlay }
            }
            .navigationTitle(DataText.t("游戏数据", "GAME DATA"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { deleteOrphansBar }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Text(DataText.t("完成", "Done")) }
                        .disabled(store.busy)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { store.scan() } label: {
                        if store.scanning { ProgressView().controlSize(.small) }
                        else { Image(systemName: "arrow.clockwise") }
                    }
                    .disabled(store.busy)
                }
            }
            .task { if store.items.isEmpty { store.scan() } else { store.countQuickly() } }
            // 一个 alert，两步走：多份（「删除全部孤立数据」）先问一遍，按「继续」再问最后一遍 —— 删的是几十 GB，
            // 值得问两次。同一层挂两个 .alert 在 SwiftUI 里只有一个会弹，所以这里靠 stage 而不是两个修饰器。
            .alert(alertTitle, isPresented: Binding(get: { !pending.isEmpty }, set: { if !$0 { clear() } })) {
                if stage == 0 && pending.count > 1 {
                    Button(DataText.t("继续", "Continue")) { stage = 1 }
                } else {
                    Button(DataText.t("删除", "Delete"), role: .destructive) { run() }
                }
                Button(DataText.t("取消", "Cancel"), role: .cancel) { clear() }
            } message: { Text(stage == 0 ? confirmBody : lastCall) }
        }
        .preferredColorScheme(.dark)
    }

    @State private var stage = 0     // 0 = 第一次问，1 = 最后一次问（只有多份时才出现）

    private func clear() { pending = []; stage = 0 }

    private func run() {
        let batch = pending
        clear()
        store.delete(batch)
    }

    private var alertTitle: String {
        if stage == 1 { return DataText.t("最后确认一次", "One last time") }
        return pending.count > 1 ? DataText.t("删除 \(pending.count) 份游戏数据？", "Delete \(pending.count) game data folders?")
                                 : DataText.t("删除这份游戏数据？", "Delete this game data?")
    }

    private var lastCall: String {
        DataText.t("这会删掉 \(pending.count) 份游戏数据（\(bytesText(pending.reduce(0) { $0 + $1.bytes }))），删了就没了。",
                   "This deletes \(pending.count) game data folders (\(bytesText(pending.reduce(0) { $0 + $1.bytes }))); there is no undo.")
    }

    private var confirmBody: String {
        let size = bytesText(pending.reduce(0) { $0 + $1.bytes })
        let freePart = store.free != nil ? DataText.t("删除后设备可用空间约 \(bytesText(freeAfter))。",
                                                      "The device would then have about \(bytesText(freeAfter)) free.")
                                         : ""
        let saves = DataText.t("存档、金手指和背景图都保留，想回来玩的时候把 romfs.img 拷回 ns2ios/games/ 里就行。",
                               "Saves, cheats and pictures stay; to play again, copy romfs.img back into ns2ios/games/.")
        let names = pending.prefix(6).map { $0.name ?? $0.tid }.joined(separator: "、")
        let more = pending.count > 6 ? DataText.t(" 等 \(pending.count) 份", " and \(pending.count - 6) more") : ""
        return DataText.t("\(names)\(more)：\(size)。\(freePart)\(saves)",
                          "\(names)\(more): \(size). \(freePart)\(saves)")
    }

    /// 顶部一行：几份数据、占多少、设备还剩多少。孤立数据在的时候再补一行橙字。
    private var summary: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Text(DataText.t("\(store.items.count) 份数据 · \(bytesText(store.items.reduce(0) { $0 + $1.bytes }))",
                                "\(store.items.count) folders · \(bytesText(store.items.reduce(0) { $0 + $1.bytes }))"))
                    .font(.footnote.weight(.semibold)).foregroundStyle(ink)
                Spacer(minLength: 0)
                if let f = store.free {
                    Text(DataText.t("设备剩余 \(bytesText(f))", "\(bytesText(f)) free"))
                        .font(.footnote).foregroundStyle(inkWeak).monospacedDigit()
                }
            }
            if !store.orphans.isEmpty {
                Text(DataText.t("\(store.orphans.count) 份没有对应的游戏：这个 App 里已经没有它了，谁也读不到。",
                                "\(store.orphans.count) of them belong to no game in this app, so nothing can read them."))
                    .font(.caption).foregroundStyle(Color.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !store.failures.isEmpty {
                Text(DataText.t("上次有 \(store.failures.count) 份删不掉，log.txt 里有原因。",
                                "\(store.failures.count) could not be deleted last time; log.txt says why."))
                    .font(.caption).foregroundStyle(Color.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if store.freed > 0 {
                Text(DataText.t("已删除，释放 \(bytesText(store.freed))。", "Deleted; \(bytesText(store.freed)) freed."))
                    .font(.caption).foregroundStyle(Color.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 18).padding(.top, 8)
    }

    /// 底部：孤立数据在的时候才有「删除全部孤立数据」，走和单份删除同一个两步确认。
    @ViewBuilder private var deleteOrphansBar: some View {
        if !store.orphans.isEmpty && !store.busy {
            let n = store.orphans.count
            let size = store.orphans.reduce(0) { $0 + $1.bytes }
            Button(role: .destructive) {
                pending = store.orphans
            } label: {
                Text(DataText.t("删除全部孤立数据（\(n) 份 · \(bytesText(size))）",
                                "Delete all orphan data (\(n) · \(bytesText(size)))"))
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.red.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(Color.red)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
    }

    private var rows: some View {
        ForEach(store.items) { item in
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: item.installed ? (item.romfsOK ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                                                 : "questionmark.folder.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(item.installed ? (item.romfsOK ? Color.green : Color.yellow) : Color.orange)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name ?? DataText.t("不属于任何游戏的数据", "Data of no game in this app"))
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    HStack(spacing: 8) {
                        Text(item.tid).font(.system(size: 11, design: .monospaced)).foregroundStyle(inkWeak)
                        Text(bytesText(item.bytes)).font(.system(size: 11)).foregroundStyle(inkWeak).monospacedDigit()
                        Text(stateText(item)).font(.system(size: 11, weight: .medium))
                            .foregroundStyle(item.installed ? (item.romfsOK ? Color.green : Color.yellow) : Color.orange)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Button(role: .destructive) {
                    pending = [item]
                } label: {
                    Text(DataText.t("删除", "Delete")).font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 12).frame(height: 32)
                        .background(Color.red.opacity(0.16), in: Capsule())
                        .foregroundStyle(Color.red)
                }
                .buttonStyle(.plain)
                .disabled(store.busy || !item.recognizable)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func stateText(_ item: GameDataItem) -> String {
        if !item.installed { return DataText.t("孤立数据", "Orphan") }
        return item.romfsOK ? DataText.t("可以玩", "Ready") : DataText.t("数据不完整", "Incomplete")
    }

    private var deletingOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: Double(store.done), total: Double(max(1, store.total)))
                    .frame(width: 220)
                Text(DataText.t("正在删除 \(store.done)/\(store.total)", "Deleting \(store.done)/\(store.total)"))
                    .font(.headline).foregroundStyle(ink)
                if let tid = store.current {
                    Text(tid).font(.system(size: 11, design: .monospaced)).foregroundStyle(inkWeak)
                }
                Text(DataText.t("正在删的这一份会删完；想停只能在两份之间停。", "The folder in progress finishes; there is no stopping inside one."))
                    .font(.footnote).foregroundStyle(inkWeak).multilineTextAlignment(.center).padding(.horizontal, 30)
            }
            .padding(22)
            .background(card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}
