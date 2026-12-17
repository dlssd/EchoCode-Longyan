import AVFoundation
import Foundation

@MainActor final class Speaker: NSObject, ObservableObject, AVAudioPlayerDelegate {
  @Published var status = ""
  @Published var playing = false
  @Published var paused = false
  @Published var loading = false
  @Published var speed: Float = 1
  private var player: AVAudioPlayer?
  private var request: Task<Void, Never>?
  private var pending = [String]()
  private var tested = ""
  func stop() {
    request?.cancel()
    request = nil
    pending = []
    player?.stop()
    player = nil
    playing = false
    paused = false
    loading = false
    status = ""
    tested = ""
  }
  func togglePause() {
    guard let player else { return }
    if paused { player.play() } else { player.pause() }
    paused.toggle()
  }
  func read(_ text: String, enqueue: Bool = false) {
    if !enqueue { stop() }
    var rest = Brief.safe(text).trimmed
    while !rest.isEmpty {
      let part = rest.prefix(500)
      let end =
        part.count == rest.count
        ? rest.endIndex
        : part.lastIndex(where: { "。！？\n".contains($0) }).map { rest.index(after: $0) }
          ?? part.endIndex
      pending.append(String(rest[..<end]))
      rest = String(rest[end...]).trimmed
    }
    if !playing { advance() }
  }
  private func advance() {
    player = nil
    playing = false
    paused = false
    guard !pending.isEmpty else {
      status = tested
      return
    }
    do {
      let (route, key) = try Longyan.load()
      play(pending.removeFirst(), key: key, route: route)
    } catch {
      stop()
      status = "请在语音设置里连接百炼"
    }
  }
  func cloud(_ text: String, key: String, route: CloudRoute) {
    stop()
    play(text, key: key, route: route)
  }
  func play(_ text: String, key: String, route: CloudRoute) {
    loading = true
    playing = true
    status = "正在生成语音…"
    request = Task {
      do {
        let (data, tokens) = try await Longyan.fetch(text, route: route, key: key)
        try Task.checkCancellation()
        let p = try AVAudioPlayer(data: data)
        p.delegate = self
        p.enableRate = true
        p.rate = speed
        player = p
        guard p.play() else { throw URLError(.cannotDecodeContentData) }
        loading = false
        tested =
          String(format: "已播放 %.1f 秒", p.duration) + (tokens > 0 ? " · 本段 \(tokens) Token" : "")
        status = route.target == .qwen ? "千问 · " + route.voice.rawValue : "Fish Audio"
      } catch {
        guard !Task.isCancelled else { return }
        stop()
        status = "合成失败（\((error as NSError).code)）请检查百炼额度与网络"
      }
    }
  }
  nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    let id = ObjectIdentifier(player)
    Task { @MainActor in if let p = self.player, ObjectIdentifier(p) == id { self.advance() } }
  }
}
