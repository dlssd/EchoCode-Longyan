import AppKit
import SwiftUI

#if !PREVIEW
  @main
  struct EchoApp: App {
    @StateObject private var studio = StudioModel()
    var body: some Scene {
      Window("EchoCode 配音工作台", id: "main") {
        RootStudioView(studio: studio)
      }
      .defaultSize(width: 1120, height: 740)
      .windowStyle(.hiddenTitleBar)
      .windowResizability(.contentMinSize)
      .commands {
        CommandGroup(after: .newItem) {
          Button("合成配音") { studio.synthesizeAll() }
            .keyboardShortcut(.return, modifiers: .command)
          Button("导出音频与时间轴") { studio.exportAudioAndTimeline() }
            .keyboardShortcut("e", modifiers: .command)
          Divider()
          Button("打开导出目录") { studio.openOutputFolder() }
            .keyboardShortcut("o", modifiers: [.command, .shift])
        }
      }

      MenuBarExtra("EchoCode", systemImage: "waveform.circle.fill") {
        Tray(studio: studio)
      }
    }
  }

  struct Tray: View {
    @ObservedObject var studio: StudioModel
    @Environment(\.openWindow) var openWindow
    var body: some View {
      Button("打开 EchoCode 配音台") {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
      }
      Button("打开导出目录") { studio.openOutputFolder() }
      Button("复制 AI 调用说明") { studio.copyAICallGuide() }
      Divider()
      Link(
        "打开百炼免费额度 ↗",
        destination: URL(
          string: "https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota")!)
      Divider()
      Button("退出 EchoCode") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
    }
  }
#endif

// CLT-only installations can lack the SwiftUI macros plugin.
typealias ViewState<T> = SwiftUI.State<T>
