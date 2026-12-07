// GameSettings.swift — what a game's settings page needs in both front ends, so the library's page (Library.swift,
// GameDetail) and the one-game page (Launcher.swift, LauncherView) show the same rows, in the same order, doing the same
// thing. Written 2026-12-08 because they had drifted apart:
//
// * The shader preparation row. A shell package whose shaders are source (the packing computer had no Apple compiler,
//   nometal_run.py) compiles them once before the host starts (dm_shader_prep.m), and DM_SHADER_PREP turns that off.
//   dm_shader_prep.m reads the variable at boot, before any page exists — so the library page, which saved the choice and
//   never put it in the environment, had a switch that did nothing; the one-game page had no such row at all.
//   `ShaderPrepSetting.rows` builds the row once; `ShaderPrepSetting.applySaved` puts the saved choice where the host
//   reads it, for the page that has no LauncherModel.apply() under it.
// * Who plays, where the cloud save is and the memory line were one-game-only: their views lived in Launcher.swift as
//   file-private types. They live here now, and both pages show them.
//
// The prewarm rows' title ID problem is fixed in PrewarmUpload.swift (PageTitleID), because that file is compiled into
// the Mac app's settings window too and this one is not.
import SwiftUI
import Foundation
import os   // os_proc_available_memory, as Launcher.swift imports it

// MARK: - Text

/// The launcher's own rows are ours, so they are translated here; the game's rows come translated from
/// dm/games/settings.tsv. Same rule as LibText (Library.swift): the phone's first preferred language.
enum SettingsText {
    static var chinese: Bool { (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("zh") }
    static func t(_ zh: String, _ en: String) -> String { chinese ? zh : en }
}

// MARK: - Shader preparation

enum ShaderPrepSetting {
    static let env = "DM_SHADER_PREP"

    /// The row, first in the list, over the game's own `dm/launcher.json`. A page whose json cannot be read still gets
    /// the row alone rather than an empty page: it is the only row that can cost minutes, so it is the one to see first.
    static func rows(_ data: Data) -> [Setting] {
        let row: [String: Any] = [
            "env": env,
            "kind": "toggle",
            "label": SettingsText.t("首次启动编译全部着色器", "Compile all shaders on first launch"),
            "note": SettingsText.t("开：首启多花几分钟，之后游戏里不会因为着色器卡顿。关：直接进游戏，新场景顿一下（约 0.8 秒）。",
                                   "On: a few minutes on the first launch, then no shader stutter. Off: straight in, and a scene you have not seen stutters (~0.8 s)."),
            "default": "1",
            "on": "1",
            "off": "0",
            "section": SettingsText.t("着色器", "Shaders"),
            "level": "basic",
        ]
        var rows: [[String: Any]] = []
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let list = obj["settings"] as? [[String: Any]] { rows = list }
        if !rows.contains(where: { ($0["env"] as? String) == env }) { rows.insert(row, at: 0) }
        guard let merged = try? JSONSerialization.data(withJSONObject: ["settings": rows]),
              let file = try? JSONDecoder().decode(SettingsFile.self, from: merged) else { return [] }
        return file.settings
    }

    /// The choice the page saved, in the environment, before the host starts. A value an env file or the launch already
    /// set stays (setenv without overwrite is what LauncherModel.apply does for its rows, for the same reason).
    /// The one-game page gets this from LauncherModel.apply(); the library's page has no apply, so it calls this.
    static func applySaved(tid: String?) {
        let key = (tid.map { "game." + $0 + "." } ?? "") + "launcher." + env
        guard let v = UserDefaults.standard.object(forKey: key) as? String else { return }
        setenv(env, v, 0)
        fputs("settings: \(env)=\(v) (saved choice)\n", stderr)
    }
}

// MARK: - Rows

/// How much memory iOS will still let this process have, refreshed while the page is up. The number the boot line
/// explains (main.m "boot: memory limit …"): with the increased-memory-limit entitlement it is several GB, without it
/// about 3.3 GB, which the bigger games fill exactly and are then killed for.
struct MemoryAvailableRow: View {
    @State private var memory = os_proc_available_memory()

    var body: some View {
        HStack(spacing: 12) {
            RowLabel(icon: "memorychip") { Text(SettingsText.t("可用内存", "Memory available")) }
            Spacer(minLength: 8)
            Text(ByteCountFormatter.string(fromByteCount: Int64(memory), countStyle: .memory))
                .monospacedDigit().foregroundStyle(.secondary)
        }
        .task {
            while !Task.isCancelled {
                memory = os_proc_available_memory()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

/// Cloud saves: an iCloud Drive folder shared with the Mac app (chosen in its settings window's Cloud saves row too).
/// The host brings the save in from there when the game starts and sends it there after each save (dm/host/save_sync.h);
/// the folder is a bookmark (CloudSaves.m). Moved out of Launcher.swift so both pages can show it: the host reads
/// DM_SAVE_SYNC when the game starts on either path (front_ios.m startGame), only the row was missing on one page.
struct CloudSavesSettingRow: View {
    let checking: Bool
    let folder: String
    let note: String
    let choose: () -> Void
    let clear: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            RowLabel(icon: "icloud", changed: !folder.isEmpty, changedHelp: "Cloud saves enabled") {
                HStack(spacing: 6) {
                    Text(SettingsText.t("云存档", "Cloud saves"))
                    InfoButton(title: SettingsText.t("云存档", "Cloud saves"),
                               text: SettingsText.t("在 iCloud Drive 里选一个文件夹，Mac 端「云存档」选同一个。起游戏时把存档取进来，每次存档之后送出去；被替换掉的存档留在 save-backups 里。",
                                                    "Choose a folder in iCloud Drive, and the same one in the Mac app's Cloud saves. The save comes in when the game starts and goes out after each save; a save that is replaced is kept in save-backups."))
                }
                if !folder.isEmpty {
                    Text((folder as NSString).lastPathComponent)
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                if !note.isEmpty {
                    Text(note).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if folder.isEmpty {
                Button(SettingsText.t("选择文件夹…", "Choose Folder…"), action: choose).disabled(checking)
            } else {
                Menu(SettingsText.t("更改…", "Change…")) {
                    Button(SettingsText.t("换一个文件夹…", "Choose Another Folder…"), action: choose)
                    Button(SettingsText.t("关掉云存档", "Turn Off Cloud Saves"), role: .destructive, action: clear)
                }
                .disabled(checking)
                .fixedSize()
            }
        }
    }
}

/// The cloud folder a page shows and picks: the bookmark CloudSaves.m keeps, in one small model, so both pages hold the
/// same state and the same file importer instead of each having its own copy of the choice.
final class CloudSavesState: ObservableObject {
    @Published var folder = ""
    @Published var note = ""
    @Published var picking = false

    func refresh() {
        var stale: ObjCBool = false
        folder = dm_cloud_saves_path(&stale) ?? ""
        if stale.boolValue && folder.isEmpty {
            note = SettingsText.t("上次选的文件夹读不到了，请重新选一次。", "The folder you chose before is no longer readable. Please choose it again.")
        }
    }

    func chosen(_ url: URL) {
        if dm_store_cloud_saves(url) {
            note = SettingsText.t("已记下。按 PLAY 时游戏就用这个文件夹。", "Saved. The game uses this folder when you press Play.")
            refresh()
        } else {
            note = SettingsText.t("这个文件夹记不下来——换一个试试。", "That folder could not be remembered — try a different one.")
        }
    }

    func failed(_ error: Error) {
        let ns = error as NSError
        if error is CancellationError || (ns.domain == NSCocoaErrorDomain && ns.code == NSUserCancelledError) { return }
        fputs("settings: cloud-save folder picker failed: \(error.localizedDescription)\n", stderr)
        note = SettingsText.t("这个文件夹打不开——换一个试试。", "That folder could not be opened — try a different one.")
    }

    func clear() {
        dm_clear_cloud_saves()
        note = ""
        refresh()
    }
}

/// The rows both pages put above the game's own settings: who plays, where the cloud save is, and the two prewarm rows.
/// Everything here reads what the host reads at the start (front_ios.m startGame applies the user slot and the
/// cloud folder), so a choice made on either page is the choice the game gets.
///
/// It brings its own cards (Box, LauncherRow.swift) rather than sitting inside one: `Box` lays out the views a
/// ViewBuilder hands it as separate rows with hairlines, and a custom `View` is one view — three rows inside one card
/// would draw without the hairlines and without the insets the settings rows have.
struct GameExtras: View {
    @ObservedObject var cloud: CloudSavesState
    var checking = false

    var body: some View {
        // An explicit stack: a body of two views handed to a parent lays itself out on its own terms, and these two cards
        // must keep the page's 10 pt gap wherever they are shown (the one-game page puts them in a VStack of 12).
        VStack(alignment: .leading, spacing: 10) {
            Box {
                AccountUserRow(checking: checking)
                CloudSavesSettingRow(checking: checking, folder: cloud.folder, note: cloud.note,
                                     choose: { cloud.picking = true }, clear: { cloud.clear() })
            }
            if PrewarmManifestUpdate.available || PrewarmUpload.available {
                Box {
                    if PrewarmManifestUpdate.available { PrewarmManifestRow() }
                    if PrewarmUpload.available { PrewarmUploadRow() }
                }
            }
        }
    }
}
