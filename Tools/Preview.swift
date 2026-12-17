import SwiftUI

@main struct Preview {
  @MainActor static func main() throws {
    let app = NSApplication.shared
    app.appearance = NSAppearance(named: .aqua)
    let board = Workspace()
    board.note = "演示数据 · 仅供预览"
    board.entries = [.demo]
    let view = Dashboard(board: board, speaker: board.speaker).frame(width: 1024, height: 785)
    let hosting = NSHostingView(rootView: view)
    let win = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1024, height: 785), styleMask: [.borderless],
      backing: .buffered, defer: false)
    win.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    win.displayIfNeeded()
    let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)!
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: "docs/preview.png"))
  }
}
