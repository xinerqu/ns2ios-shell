// Shared local account picker and model for both Mac (dm/mac/Launcher.swift) and iOS (dm/ios/Sources/Launcher.swift).
// Backed directly by the host's durable registry (<DM_SAVE>.users via dm/host/hle_account_users.c):
// users added or renamed here are the same Horizon local users seen by ShowUserSelector / ListAllUsers in-game,
// and the chosen slot is stored in UserDefaults ("account.user", "1".."8", removed for User 1) and passed as DM_USER.
import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

@_silgen_name("dm_account_users_reload")
private func dm_account_users_reload() -> UInt32
@_silgen_name("dm_account_add_user")
private func dm_account_add_user(_ nick: UnsafePointer<CChar>?) -> Int32
@_silgen_name("dm_account_set_nickname")
private func dm_account_set_nickname(_ user: Int32, _ nick: UnsafePointer<CChar>?) -> Int32
@_silgen_name("dm_account_nick_valid")
private func dm_account_nick_valid(_ nick: UnsafePointer<CChar>?) -> Int32
@_silgen_name("dm_account_nickname")
private func dm_account_nickname(_ user: Int32, _ out: UnsafeMutablePointer<CChar>?, _ cap: Int)
@_silgen_name("dm_account_custom_nickname")
private func dm_account_custom_nickname(_ user: Int32, _ out: UnsafeMutablePointer<CChar>?, _ cap: Int) -> Int32
@_silgen_name("dm_account_parse_user_env")
private func dm_account_parse_user_env(_ value: UnsafePointer<CChar>?) -> Int32
@_silgen_name("dm_account_save_dir")
private func dm_account_save_dir(_ out: UnsafeMutablePointer<CChar>?, _ cap: Int, _ save: UnsafePointer<CChar>?, _ user: Int32) -> Int32
#if !os(macOS)
// front_ios.m: 1 when the front end itself wrote DM_USER for the last Play, and a way to take it back. The Mac window has
// no front end (it starts a game through a command line), so there it is always "not ours".
@_silgen_name("dm_user_written_here")
private func dm_user_written_here() -> Int32
@_silgen_name("dm_forget_user_env")
private func dm_forget_user_env()
#endif

enum AccountUsers {
    static let prefKey = "account.user"
    static let maxUsers = 8

    struct Entry: Identifiable, Hashable {
        let slot: Int          // 0..7
        let name: String       // effective nickname (DM_NICK on slot 0, else custom, else Player / Player N)
        let customName: String // stored custom nickname, or "" when using default
        var number: Int { slot + 1 }
        var id: Int { slot }
    }

    /// Non-nil when DM_USER is fixed (non-empty) by the launch environment or an env.txt file (takes precedence over account.user).
    static func fixedEnvValue() -> String? {
        guard let raw = getenv("DM_USER"), raw[0] != 0 else { return nil }
        return String(cString: raw)
    }

    static func list() -> (users: [Entry], corrupt: Bool) {
        let mask = dm_account_users_reload()
        if mask == 0 { return ([Entry(slot: 0, name: nickname(slot: 0), customName: "")], true) }
        var out: [Entry] = []
        for slot in 0..<maxUsers where (mask & (1 << slot)) != 0 {
            out.append(Entry(slot: slot, name: nickname(slot: slot), customName: customNickname(slot: slot)))
        }
        return (out, false)
    }

    static func nickname(slot: Int) -> String {
        var buf = [CChar](repeating: 0, count: 64)
        dm_account_nickname(Int32(slot), &buf, buf.count)
        return String(cString: buf)
    }

    static func customNickname(slot: Int) -> String {
        var buf = [CChar](repeating: 0, count: 64)
        _ = dm_account_custom_nickname(Int32(slot), &buf, buf.count)
        return String(cString: buf)
    }

    static func isValidNickname(_ name: String) -> Bool {
        name.withCString { dm_account_nick_valid($0) != 0 }
    }

    /// Effective 0-based preselected user slot (0..7): DM_USER from env/env.txt wins, else account.user preference;
    /// invalid or unregistered slots fall back to User 1 (0).
    static func effectiveSlot(defaults: UserDefaults = .standard) -> Int {
        let mask = dm_account_users_reload()
        guard mask != 0 else { return 0 }
        if let env = getenv("DM_USER") {
            let slot = Int(dm_account_parse_user_env(env))
            return (slot >= 0 && (mask & (1 << slot)) != 0) ? slot : 0
        }
        if let saved = defaults.string(forKey: prefKey) {
            let slot = Int(saved.withCString { dm_account_parse_user_env($0) })
            return (slot >= 0 && (mask & (1 << slot)) != 0) ? slot : 0
        }
        return 0
    }

    static func select(_ slot: Int, defaults: UserDefaults = .standard) {
        if slot <= 0 { defaults.removeObject(forKey: prefKey) }
        else { defaults.set("\(slot + 1)", forKey: prefKey) }
    }

    /// Applies the resolved user slot to DM_USER in the current process if not already set in the environment.
    @discardableResult
    static func applyToEnv(defaults: UserDefaults = .standard) -> Int {
        let slot = effectiveSlot(defaults: defaults)
        if getenv("DM_USER") == nil {
            if slot > 0 {
                setenv("DM_USER", "\(slot + 1)", 0)
                fputs("launcher: user \(slot + 1) (\(nickname(slot: slot)))\n", stderr)
            }
        }
        return slot
    }

    /// Committed save directory for `slot` derived from DM_SAVE (<DM_SAVE> for slot 0, <DM_SAVE>_userN for slots 1..7).
    static func saveDir(slot: Int) -> String? {
        guard let save = getenv("DM_SAVE") else { return nil }
        var buf = [CChar](repeating: 0, count: 1024)
        guard dm_account_save_dir(&buf, buf.count, save, Int32(slot)) == 0 else { return nil }
        return String(cString: buf)
    }

    static func addUser(name: String?) -> Int? {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let slot: Int32 = trimmed.isEmpty
            ? dm_account_add_user(nil)
            : trimmed.withCString { dm_account_add_user($0) }
        return slot >= 0 ? Int(slot) : nil
    }

    static func rename(slot: Int, name: String?) -> Bool {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rc: Int32 = trimmed.isEmpty
            ? dm_account_set_nickname(Int32(slot), nil)
            : trimmed.withCString { dm_account_set_nickname(Int32(slot), $0) }
        return rc == 0
    }

    static func displayLabel(_ entry: Entry, among all: [Entry]) -> String {
        let duplicate = all.contains { $0.slot != entry.slot && $0.name == entry.name }
        return duplicate ? "\(entry.name) (User \(entry.number))" : entry.name
    }
}

/// Switch-style User row shared by the Mac settings window and the iOS launcher.
struct AccountUserRow: View {
    var checking = false
    @State private var users: [AccountUsers.Entry] = []
    @State private var corrupt = false
    @State private var selectedSlot = 0
    /// Read when the body is drawn, not once when the view is made: DM_USER is set by the game's start, so a value
    /// captured at init made the row stay "set in env.txt" — and its menu disabled — after one play.
    /// The value the front end wrote for the last Play does not count, only one an env file or the launch set:
    /// `dm_user_written_here()` is 1 for the former, and picking another user clears it (`dm_forget_user_env`).
    /// Without that split the row disabled itself for the rest of the run (坤哥 2026-12-08: the name could not be changed).
    private var fixedEnv: String? {
        #if os(macOS)
        return AccountUsers.fixedEnvValue()
        #else
        guard dm_user_written_here() == 0 else { return nil }
        return AccountUsers.fixedEnvValue()
        #endif
    }

    #if !os(macOS)
    @State private var showingAdd = false
    @State private var showingRename = false
    @State private var nameInput = ""
    @State private var errorNote = ""
    #endif

    private var activeEntry: AccountUsers.Entry {
        users.first { $0.slot == selectedSlot } ?? AccountUsers.Entry(slot: 0, name: AccountUsers.nickname(slot: 0), customName: "")
    }

    private var activeLabel: String {
        AccountUsers.displayLabel(activeEntry, among: users)
    }

    var body: some View {
        HStack(spacing: 12) {
            RowLabel(icon: "person.crop.circle", changed: fixedEnv == nil && selectedSlot > 0,
                     changedHelp: RowText.t("选了非默认玩家", "Non-default user selected")) {
                HStack(spacing: 6) {
                    Text(RowText.t("玩家", "User")).opacity(fixedEnv == nil ? 1 : 0.5)
                    // The info button is not disabled with the menu: it explains the row, it does not change anything,
                    // and a locked row is exactly when a player wants to read why (坤哥 2026-12-08: the "!" did nothing).
                    InfoButton(
                        title: RowText.t("玩家", "User"),
                        text: RowText.t("选择这一局由谁玩。每个玩家有自己的账号存档和云同步；游戏里的用户选择界面会看到所有人。",
                                        "Chooses who plays when the game starts. Each user keeps separate account save data and cloud sync; games that show an in-game user picker see all users together.")
                    )
                }
                if fixedEnv != nil {
                    #if os(macOS)
                    Text(RowText.t("由启动参数或环境变量文件指定（第 \(selectedSlot + 1) 号玩家）",
                                   "Set at launch or by an env file (User \(selectedSlot + 1))")).font(.footnote).foregroundStyle(.secondary)
                    #else
                    Text(RowText.t("由 env.txt 指定（第 \(selectedSlot + 1) 号玩家）",
                                   "Set in env.txt (User \(selectedSlot + 1))")).font(.footnote).foregroundStyle(.secondary)
                    #endif
                } else if corrupt {
                    Text(RowText.t("玩家列表读不出来；先用第 1 号玩家。",
                                   "User list could not be read; using User 1.")).font(.footnote).foregroundStyle(.secondary)
                } else if selectedSlot > 0 || users.count > 1 {
                    Text(RowText.t("第 \(selectedSlot + 1) 号玩家，共 \(users.count) 个",
                                   "User \(selectedSlot + 1) of \(users.count)")).font(.footnote).foregroundStyle(.secondary)
                }
                #if !os(macOS)
                if !errorNote.isEmpty {
                    Text(errorNote).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                #endif
            }
            Spacer(minLength: 8)
            Menu {
                ForEach(users) { u in
                    Button {
                        AccountUsers.select(u.slot)
                        selectedSlot = u.slot
                        #if !os(macOS)
                        // The last Play wrote that user's number into DM_USER; drop it so the next Play applies this one
                        // (front_ios.m, dm_forget_user_env). Without it the choice was stored but never used.
                        dm_forget_user_env()
                        #endif
                        reload()
                    } label: {
                        if u.slot == selectedSlot {
                            Label(AccountUsers.displayLabel(u, among: users), systemImage: "checkmark")
                        } else {
                            Text(AccountUsers.displayLabel(u, among: users))
                        }
                    }
                }
                if !corrupt {
                    Divider()
                    if users.count < AccountUsers.maxUsers {
                        Button(RowText.t("新增玩家…", "Add User…"), action: beginAdd)
                    }
                    Button(RowText.t("改名…", "Rename…"), action: beginRename)
                }
                #if os(macOS)
                if let dir = AccountUsers.saveDir(slot: selectedSlot) {
                    Divider()
                    Button(RowText.t("在访达里显示存档", "Show Save in Finder")) { showSaveInFinder(dir) }
                }
                #endif
            } label: {
                // A menu that reads as one: the name, a chevron, and enough padding to hit with a thumb. Before, the label
                // was the bare name in `.fixedSize()`, and a tap between the glyph and the text did nothing
                // (坤哥 2026-12-08: "User … how you click it and nothing happens").
                HStack(spacing: 4) {
                    Text(activeLabel).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.quaternary.opacity(0.55), in: Capsule())
                .contentShape(.rect)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(fixedEnv != nil || checking || corrupt)
        }
        .onAppear(perform: reload)
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in reload() }
        #else
        .alert(RowText.t("新增玩家", "Add User"), isPresented: $showingAdd) {
            TextField(RowText.t("名字（可留空）", "Name (optional)"), text: $nameInput)
            Button(RowText.t("新增", "Add"), action: commitAddIOS)
            Button(RowText.t("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(RowText.t("最多 32 个 UTF-8 字节。留空就是「第 \(nextFreeNumber()) 号玩家」。",
                           "Up to 32 UTF-8 bytes. Leave blank for Player \(nextFreeNumber())."))
        }
        .alert(RowText.t("给第 \(selectedSlot + 1) 号玩家改名", "Rename User \(selectedSlot + 1)"), isPresented: $showingRename) {
            TextField(RowText.t("名字（留空则用默认名）", "Name (blank for default)"), text: $nameInput)
            Button(RowText.t("保存", "Save"), action: commitRenameIOS)
            Button(RowText.t("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(renamePromptText())
        }
        #endif
    }

    private func reload() {
        let state = AccountUsers.list()
        users = state.users
        corrupt = state.corrupt
        selectedSlot = AccountUsers.effectiveSlot()
    }

    private func nextFreeNumber() -> Int {
        let taken = Set(users.map(\.slot))
        for i in 1..<AccountUsers.maxUsers where !taken.contains(i) { return i + 1 }
        return AccountUsers.maxUsers
    }

    private func renamePromptText() -> String {
        let who = selectedSlot == 0 ? RowText.t("第 1 号玩家", "Player") : RowText.t("第 \(selectedSlot + 1) 号玩家", "Player \(selectedSlot + 1)")
        var base = RowText.t("最多 32 个 UTF-8 字节。留空就用 \(who)。", "Up to 32 UTF-8 bytes. Leave blank for \(who).")
        if selectedSlot == 0, let nick = getenv("DM_NICK"), nick[0] != 0 {
            base += RowText.t("当前 DM_NICK 会覆盖第 1 号玩家的名字。", " DM_NICK in the environment currently overrides User 1.")
        }
        return base
    }

    // The Mac window's own dialogs stay English: they are AppKit alerts this row only shows on the desktop.
    #if os(macOS)
    private func beginAdd() {
        let alert = NSAlert()
        alert.messageText = "Add User"
        alert.informativeText = "Optional nickname (up to 32 UTF-8 bytes). Leave blank for Player \(nextFreeNumber())."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "Player \(nextFreeNumber())"
        alert.accessoryView = field
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let trimmed = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !AccountUsers.isValidNickname(trimmed) {
            showMacError(title: "Invalid name", text: "Names must be 1 to 32 UTF-8 bytes without control characters.")
            return
        }
        guard let slot = AccountUsers.addUser(name: trimmed.isEmpty ? nil : trimmed) else {
            showMacError(title: "Could not add user", text: "The user list could not be saved.")
            return
        }
        AccountUsers.select(slot)
        reload()
    }

    private func beginRename() {
        let entry = activeEntry
        let alert = NSAlert()
        alert.messageText = "Rename User \(entry.number)"
        alert.informativeText = renamePromptText()
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = entry.customName
        field.placeholderString = entry.slot == 0 ? "Player" : "Player \(entry.number)"
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let trimmed = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !AccountUsers.isValidNickname(trimmed) {
            showMacError(title: "Invalid name", text: "Names must be 1 to 32 UTF-8 bytes without control characters.")
            return
        }
        guard AccountUsers.rename(slot: entry.slot, name: trimmed.isEmpty ? nil : trimmed) else {
            showMacError(title: "Could not rename user", text: "The user list could not be saved.")
            return
        }
        reload()
    }

    private func showMacError(title: String, text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }

    private func showSaveInFinder(_ dir: String) {
        let url = URL(fileURLWithPath: dir)
        if FileManager.default.fileExists(atPath: dir) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
        }
    }
    #else
    private func beginAdd() {
        errorNote = ""
        nameInput = ""
        showingAdd = true
    }

    private func beginRename() {
        errorNote = ""
        nameInput = activeEntry.customName
        showingRename = true
    }

    private func commitAddIOS() {
        let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !AccountUsers.isValidNickname(trimmed) {
            errorNote = RowText.t("名字必须是 1 到 32 个 UTF-8 字节，且不含控制字符。",
                                  "Names must be 1 to 32 UTF-8 bytes without control characters.")
            return
        }
        guard let slot = AccountUsers.addUser(name: trimmed.isEmpty ? nil : trimmed) else {
            errorNote = RowText.t("这个玩家存不下来。", "The user could not be saved.")
            return
        }
        AccountUsers.select(slot)
        selectedSlot = slot
        dm_forget_user_env()
        reload()
    }

    private func commitRenameIOS() {
        let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !AccountUsers.isValidNickname(trimmed) {
            errorNote = RowText.t("名字必须是 1 到 32 个 UTF-8 字节，且不含控制字符。",
                                  "Names must be 1 to 32 UTF-8 bytes without control characters.")
            return
        }
        guard AccountUsers.rename(slot: selectedSlot, name: trimmed.isEmpty ? nil : trimmed) else {
            errorNote = RowText.t("这个名字存不下来。", "The name could not be saved.")
            return
        }
        reload()
    }
    #endif
}
