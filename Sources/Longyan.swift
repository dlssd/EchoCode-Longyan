import Foundation
import Security

enum Longyan {
  static let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
    "Library/Application Support/EchoCode")
  static let identity: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "io.github.dlssd.EchoCode.bailian",
    kSecAttrAccount as String: "longyan",
  ]
  static func save(_ key: String, workspace: String) -> Bool {
    guard key.trimmed.hasPrefix("sk-"), key.trimmed.count > 20,
      CloudRoute(workspace: workspace).ready
    else { return false }
    let data = Data((workspace.trimmed + "\n" + key.trimmed).utf8)
    let attrs = [kSecValueData as String: data]
    let code = SecItemAdd(identity.merging(attrs) { _, b in b } as CFDictionary, nil)
    return code == errSecSuccess
      || (code == errSecDuplicateItem
        && SecItemUpdate(identity as CFDictionary, attrs as CFDictionary) == errSecSuccess)
  }
  static func load() throws -> (CloudRoute, String) {
    var q = identity
    q[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let d = result as? Data
    else { throw URLError(.userAuthenticationRequired) }
    let parts = String(decoding: d, as: UTF8.self).components(separatedBy: "\n")
    guard parts.count == 2 else { throw URLError(.badURL) }
    return (CloudRoute(workspace: parts[0]), parts[1])
  }
  static func fetch(_ text: String, route: CloudRoute, key: String) async throws -> (Data, Int) {
    let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    var req = try route.request(text: text, key: key)
    if route.target == .qwen {
      req.setValue("enable", forHTTPHeaderField: "X-DashScope-SSE")
    }
    let (data, response) = try await session.data(for: req)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else { throw NSError(domain: "百炼", code: status) }
    if route.target == .fish { return (data, 0) }
    var audio = Data()
    var tokens = 0
    for line in String(decoding: data, as: UTF8.self).split(whereSeparator: { $0.isNewline })
    where line.hasPrefix("data:") {
      guard
        let event = try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8))
          as? [String: Any]
      else { continue }
      if let usage = event["usage"] as? [String: Any] {
        let total =
          usage["total_tokens"] as? Int
          ?? ((usage["input_tokens"] as? Int ?? 0) + (usage["output_tokens"] as? Int ?? 0))
        tokens = max(tokens, total)
      }
      if let out = event["output"] as? [String: Any], let clip = out["audio"] as? [String: Any],
        let encoded = clip["data"] as? String, let bytes = Data(base64Encoded: encoded)
      {
        audio.append(bytes)
      }
    }
    guard audio.count > 44 else { throw URLError(.cannotDecodeContentData) }
    if audio.starts(with: Data("RIFF".utf8)),
      let block = audio.range(of: Data("data".utf8), in: 12..<min(512, audio.count)),
      block.upperBound + 4 <= audio.count
    {
      func size(_ value: Int) -> Data {
        var n = UInt32(value).littleEndian
        return withUnsafeBytes(of: &n) { Data($0) }
      }
      audio.replaceSubrange(4..<8, with: size(audio.count - 8))
      audio.replaceSubrange(
        block.upperBound..<block.upperBound + 4, with: size(audio.count - block.upperBound - 4))
    }
    return (audio, tokens)
  }
  static func synth(_ text: String) async throws -> (Data, Int) {
    let (route, key) = try load()
    return try await fetch(Brief.safe(text).trimmed, route: route, key: key)
  }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
