import SwiftUI

@main struct Preview {
  @MainActor static func main() throws {
    let app = NSApplication.shared
    app.appearance = NSAppearance(named: .aqua)

    let studio = StudioModel()
    studio.hasSavedCredentials = true
    studio.workspaceID = "llm-example-workspace"
    studio.outputRootPath = "~/Documents/EchoCode配音"
    studio.blocks = [
      ScriptBlock(
        text: StudioModel.sampleScript,
        voiceID: "longyan_v3.1",
        tonePreset: .science,
        rate: 1.05,
        pitch: 1.0)
    ]
    studio.combinedDurationMs = 14820
    studio.totalTokensUsed = 286
    studio.combinedSentences = [
      SentenceCue(index: 0, text: "你有没有发现，做科普视频最头疼的往往不是写稿，而是配音和画面总是差那么半秒？", beginMs: 0, endMs: 4920, words: []),
      SentenceCue(index: 1, text: "今天我们用升级后的 EchoCode 配音台，把整段文案一次连贯合成，语气自然不断层，同时自动输出精确到百分之一秒的逐句时间轴和字幕文件。", beginMs: 4920, endMs: 11250, words: []),
      SentenceCue(index: 2, text: "不管你是直接拖进剪映，还是交给 AI 帮你剪辑对齐，都省心很多。", beginMs: 11250, endMs: 14820, words: []),
    ]
    studio.previewTxt = "[00:00.00 -> 00:04.92] (4.92s) 你有没有发现..."

    let tabs: [(StudioTab, String)] = [
      (.studio, "docs/studio-zh.png"),
      (.audition, "docs/audition-zh.png"),
      (.settings, "docs/settings-zh.png"),
    ]
    for (tab, path) in tabs {
      studio.tab = tab
      let view = RootStudioView(studio: studio).frame(width: 1120, height: 740)
      let hosting = NSHostingView(rootView: view)
      let win = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1120, height: 740), styleMask: [.borderless],
        backing: .buffered, defer: false)
      win.contentView = hosting
      hosting.layoutSubtreeIfNeeded()
      win.displayIfNeeded()
      let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)!
      hosting.cacheDisplay(in: hosting.bounds, to: rep)
      try rep.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: path))
    }
    print("Public docs screenshots saved")
  }
}
