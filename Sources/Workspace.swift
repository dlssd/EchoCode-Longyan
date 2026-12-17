import SwiftUI

@MainActor
final class Workspace: ObservableObject {
  let speaker = Speaker()
  @Published var entries = [Entry]()
  @Published var selected: Entry = .demo
  @Published var summary = Brief(Brief.sample)
  @Published var coordinator = true
  @Published var automatic = false { didSet { if !automatic { speaker.stop() } } }
  @Published var note = "正在读取 T3 Code"
  @Published var notice = ""
  @Published var raw = false
  private var synced = false
  private var refreshing = false
  private var watch = Watch()
  private var noticeTask: Task<Void, Never>?
  func start() async {
    while !Task.isCancelled {
      await refresh()
      do { try await Task.sleep(nanoseconds: 6_000_000_000) } catch { break }
    }
  }
  func filter() {
    watch = Watch()
    synced = false
    automatic = false
    speaker.stop()
    entries = []
    Task { await refresh() }
  }
  func select(_ entry: Entry, interrupt: Bool = true) {
    if interrupt { speaker.stop() }
    raw = false
    selected = entry
    summary = entry.brief
  }
  func refresh() async {
    guard !refreshing else { return }
    refreshing = true
    defer { refreshing = false }
    let filter = coordinator
    do {
      let fresh = try await Task.detached(priority: .utility) {
        try Inbox.load(coordinators: filter)
      }.value
      guard filter == coordinator else { return }
      let follow = selected.id == entries.first?.id && !raw && !speaker.playing
      if (!synced && selected.id != "paste") || follow {
        let top = fresh.first ?? .demo
        if selected != top { select(top, interrupt: false) }
      }
      synced = true
      let arrivals = watch.observe(fresh)
      if entries != fresh { entries = fresh }
      let message = fresh.isEmpty ? "没有匹配会话" : "T3 Code · 只读同步"
      if note != message { note = message }
      if automatic {
        for item in arrivals {
          let spoken = item.brief.spoken
          if !spoken.isEmpty {
            speaker.read(Brief.safe(item.project).clipped(16) + "。" + spoken, enqueue: true)
          }
        }
      }
    } catch {
      note = "T3 读取失败 · 可手动粘贴"
    }
  }
  func chat(_ mode: Delivery, entry: Entry) {
    guard !entry.body.trimmed.isEmpty else { return }
    speaker.stop()
    copy(mode.prompt(for: entry.body), "已复制 · 新建聊天后粘贴")
    if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") {
      NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) {
        _, error in
        if error != nil {
          Task { @MainActor in NSWorkspace.shared.open(URL(string: "https://chatgpt.com/")!) }
        }
      }
    } else {
      NSWorkspace.shared.open(URL(string: "https://chatgpt.com/")!)
    }
  }
  func copy(_ value: String, _ feedback: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(value, forType: .string)
    noticeTask?.cancel()
    notice = feedback
    noticeTask = Task {
      do {
        try await Task.sleep(nanoseconds: 3_000_000_000)
        notice = ""
      } catch {}
    }
  }
}

#if !PREVIEW
  @main
  struct EchoApp: App {
    @StateObject private var board = Workspace()
    @ViewState private var started = false
    var body: some Scene {
      Window("EchoCode", id: "main") {
        Dashboard(board: board, speaker: board.speaker).onAppear {
          if !started {
            started = true
            Task { await board.start() }
          }
        }
      }
      .defaultSize(width: 1010, height: 720)
      .windowStyle(.hiddenTitleBar)
      .windowResizability(.contentMinSize)
      MenuBarExtra("EchoCode", systemImage: "waveform.circle.fill") {
        Tray(board: board, speaker: board.speaker)
      }
    }
  }

  struct Tray: View {
    @ObservedObject var board: Workspace
    @ObservedObject var speaker: Speaker
    @Environment(\.openWindow) var openWindow
    var body: some View {
      Button("打开 EchoCode") {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
      }
      Divider()
      ForEach(Delivery.allCases, id: \.self) { mode in
        Button("最新回复 → ChatGPT · " + mode.rawValue) {
          if let entry = board.entries.first { board.chat(mode, entry: entry) }
        }.disabled(board.entries.first?.body.isEmpty != false)
      }
      Button("龙颜朗读最新简报") {
        if let e = board.entries.first {
          board.select(e)
          speaker.read(board.summary.spoken)
        }
      }.disabled(board.entries.isEmpty)
      Button("停止朗读") { speaker.stop() }.disabled(!speaker.playing)
      Toggle("新简报发送百炼并播报", isOn: $board.automatic)
      Divider()
      Button("退出 EchoCode") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
    }
  }

#endif
// CLT-only installations can lack the SwiftUI macros plugin.
typealias ViewState<T> = SwiftUI.State<T>
