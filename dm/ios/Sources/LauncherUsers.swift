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
@_silgen_name("dm_remember_user_env")
private func dm_remember_user_env()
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

    /// The user row edits a registry file, and main.m's library branch sets DM_SAVE only when a game starts -- before
    /// that the row read the default single user and "Add User…" had nowhere to write. The page knows the folder the
    /// game will use (Documents/ns2ios/saves/<tid>), so it points DM_SAVE there first.
    /// Overwrite, not "only if unset": the page is per game, so opening B's page after A's must move the registry to
    /// B (with overwrite=0 the second page silently edited the first game's users). Only the library page calls this,
    /// and it is never drawn once a game has started, so it cannot undo what shell_game_dm_for set for a running game.
    static func prepare(saveDir: URL) {
        try? FileManager.default.createDirectory(at: saveDir, withIntermediateDirectories: true)
        setenv("DM_SAVE", saveDir.path, 1)
        _ = dm_account_users_reload()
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
    #if !os(macOS)
    @State private var showingPicker = false   // the phone's user dialog (no Menu: a Menu cannot say why it is dead)
    @State private var pendingPanel = 0        // 1 = Add User, 2 = Rename, to open once the dialog has gone
    #endif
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
                if corrupt {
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
            // No `.disabled` here, deliberately. 坤哥 2026-12-08, twice: the row's control was disabled whenever
            // DM_USER looked fixed -- an env.txt line, or the number the last Play wrote -- and a Menu that is disabled
            // does not even dim its label, so the capsule simply did not answer. `fixedEnv` now only decides the note:
            // a pick overrides the env line for this run (see `pick`), and the list is read with `checking`.
            picker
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

    /// The label both the Mac menu and the phone's button wear: the name, a chevron, and a capsule a thumb can hit.
    private var pickerLabel: some View {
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

    /// iOS: a plain button and a confirmation dialog instead of a Menu. 坤哥 2026-12-08 tapped the Menu's capsule and
    /// nothing happened: the row was `.disabled` whenever DM_USER looked fixed -- an env.txt line, or the value the last
    /// Play wrote -- and a Menu cannot say why. A button is never dead (only while the list is loading), and a pick now
    /// overrides an env.txt line for this run instead of being refused, which is what "点它可以更改" asks for.
    private var picker: some View {
        #if os(macOS)
        Menu { menuItems } label: { pickerLabel }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(checking)
        #else
        Button { showingPicker = true } label: { pickerLabel }
            .buttonStyle(.plain)
            .disabled(checking)
            .confirmationDialog(RowText.t("由谁玩", "Play as"), isPresented: $showingPicker, titleVisibility: .visible) {
                ForEach(users) { u in
                    Button {
                        pick(u.slot)
                    } label: {
                        if u.slot == selectedSlot {
                            Label(AccountUsers.displayLabel(u, among: users), systemImage: "checkmark")
                        } else {
                            Text(AccountUsers.displayLabel(u, among: users))
                        }
                    }
                }
                if !corrupt {
                    Button(RowText.t("新增玩家…", "Add User…")) { pendingPanel = 1 }
                    Button(RowText.t("改名…", "Rename…")) { pendingPanel = 2 }
                }
            } message: {
                Text(pickerNote)
            }
            .onChange(of: showingPicker) { _, open in
                // A sheet asked for while the dialog is still going away is dropped, so ask after it has gone.
                guard !open, pendingPanel != 0 else { return }
                let panel = pendingPanel
                pendingPanel = 0
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    if panel == 1 { beginAdd() } else { beginRename() }
                }
            }
        #endif
    }

    #if os(macOS)
    @ViewBuilder private var menuItems: some View {
        ForEach(users) { u in
            Button {
                pick(u.slot)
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
        if let dir = AccountUsers.saveDir(slot: selectedSlot) {
            Divider()
            Button(RowText.t("在访达里显示存档", "Show Save in Finder")) { showSaveInFinder(dir) }
        }
    }
    #endif

    /// The note under the picker, which is now shown for a fixed DM_USER too: it says a pick still works.
    private var pickerNote: String {
        if checking { return RowText.t("正在读取玩家列表…", "Reading the user list…") }
        if corrupt {
            return RowText.t("玩家列表读不出来，先用第 1 号玩家。", "The user list could not be read; using User 1.")
        }
        if fixedEnv != nil {
            return RowText.t("env.txt 指定了第 \(selectedSlot + 1) 号玩家；在这里选会覆盖它，直到这个 App 重新启动。",
                             "An env.txt line names User \(selectedSlot + 1); a pick here overrides it until the app restarts.")
        }
        return RowText.t("选这一局由谁玩；每个玩家有自己的账号存档和云同步。",
                         "Choose who plays; each user keeps separate account data and cloud sync.")
    }

    private func pick(_ slot: Int) {
        AccountUsers.select(slot)
        selectedSlot = slot
        #if !os(macOS)
        // Overwrite, an env.txt line included: the pick is what the next Play reads, and the row must say so (without
        // this the row kept showing "set in env.txt" and looked dead -- 坤哥 2026-12-08, the second round).
        setenv("DM_USER", "\(slot + 1)", 1)
        dm_remember_user_env()
        #endif
        reload()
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
