import Darwin
import Foundation

@main
struct T3Longyan {
  static func main() async throws {
    signal(SIGPIPE, SIG_IGN)
    let server = voiceListener()
    guard server >= 0 else {exit(1)}
    let pair = try String(contentsOf: Longyan.home.appendingPathComponent("pair"), encoding: .utf8)
      .split(separator: "\n")
    guard pair.count == 2, pair.allSatisfy({ $0.count == 64 }) else { exit(1) }
    var p = pollfd(fd: server, events: Int16(POLLIN), revents: 0)
    while poll(&p, 1, 5000) > 0 {
      let fd = accept(server, nil, nil)
      guard fd >= 0 else { break }
      defer { close(fd) }
      var timeout = timeval(tv_sec: 5, tv_usec: 0)
      for option in [SO_RCVTIMEO, SO_SNDTIMEO] {
        setsockopt(fd, SOL_SOCKET, option, &timeout, socklen_t(MemoryLayout<timeval>.size))
      }
      await serve(fd, String(pair[0]), String(pair[1]))
    }
  }
  static func serve(_ fd: Int32, _ auth: String, _ proof: String) async {
    func reply(_ status: Int, _ data: Data = Data(), _ mime: String = "text/plain") {
      let head =
        "HTTP/1.1 \(status) Result\r\nAccess-Control-Allow-Origin: t3code://app\r\nAccess-Control-Allow-Headers: x-echo, content-type\r\nAccess-Control-Allow-Methods: POST, GET, OPTIONS\r\nAccess-Control-Allow-Private-Network: true\r\nCache-Control: no-store\r\nConnection: close\r\nContent-Type: \(mime)\r\nContent-Length: \(data.count)\r\n\r\n"
      (Data(head.utf8) + data).withUnsafeBytes { b in
        var i = 0
        while i < b.count {
          let n = send(fd, b.baseAddress!.advanced(by: i), b.count - i, 0)
          if n <= 0 { return }
          i += n
        }
      }
    }
    var all = Data()
    var buf = [UInt8](repeating: 0, count: 8192)
    while all.count < 20000 {
      let n = recv(fd, &buf, 8192, 0)
      if n <= 0 { return }
      all.append(contentsOf: buf.prefix(n))
      guard let end = all.range(of: Data("\r\n\r\n".utf8)) else { continue }
      let lines = String(decoding: all[..<end.lowerBound], as: UTF8.self).lowercased().components(
        separatedBy: "\r\n")
      guard lines.contains("host: 127.0.0.1:49873"),
        lines.filter({ $0.hasPrefix("origin:") }).allSatisfy({ $0 == "origin: t3code://app" })
      else { return reply(403) }
      if lines[0].hasPrefix("options /") { return reply(204) }
      guard lines.contains("x-echo: " + auth) else { return reply(403) }
      if lines[0].hasPrefix("get /ready ") { return reply(200, Data(proof.utf8)) }
      guard lines[0].hasPrefix("post /voice "),
        let length = lines.first(where: { $0.hasPrefix("content-length: ") }),
        let size = Int(length.dropFirst(16)), (1...8000).contains(size)
      else { return reply(400) }
      let body = all[end.upperBound...]
      if body.count < size { continue }
      guard body.count == size, let text = String(data: body, encoding: .utf8), text.count <= 1000
      else { return reply(413) }
      do {
        let (audio, _) = try await Longyan.synth(text)
        reply(200, audio, "audio/wav")
      } catch { reply(502, Data(String((error as NSError).code).utf8)) }
      return
    }
    reply(413)
  }
}
