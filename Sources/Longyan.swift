import AVFoundation
import Foundation
import Security

struct WordCue: Codable, Hashable, Identifiable {
  var text: String
  var beginMs: Int
  var endMs: Int
  var id: String { "\(beginMs)-\(endMs)-\(text)" }
}

struct SentenceCue: Codable, Hashable, Identifiable {
  var index: Int
  var text: String
  var beginMs: Int
  var endMs: Int
  var words: [WordCue]
  var id: String { "\(index)-\(beginMs)-\(endMs)" }
  var durationMs: Int { max(0, endMs - beginMs) }
}

struct SynthResult: Equatable {
  var audioData: Data
  var format: AudioFormat
  var sampleRate: Int
  var durationMs: Int
  var sentences: [SentenceCue]
  var inputTokens: Int
  var outputTokens: Int
  var totalTokens: Int
  var characters: Int
  var requestID: String
  var model: String
  var voiceID: String
  var rate: Double
  var pitch: Double
  var instruction: String
}

struct ConnectionReport {
  var ok: Bool
  var title: String
  var detail: String
  var latencyMs: Int
  var model: String
  var voiceID: String
}

struct BailianError: LocalizedError {
  let httpStatus: Int
  let code: String
  let serverMessage: String
  let summary: String
  let suggestion: String

  var errorDescription: String? {
    if suggestion.isEmpty { return summary }
    return "\(summary)（\(suggestion)）"
  }

  static func from(status: Int, body: Data) -> BailianError {
    var code = ""
    var msg = ""
    if let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
      code = (obj["code"] as? String) ?? ""
      msg = (obj["message"] as? String) ?? ""
    } else {
      msg = String(decoding: body.prefix(240), as: UTF8.self).trimmed
    }
    return classify(status: status, code: code, message: msg)
  }

  static func classify(status: Int, code: String, message: String) -> BailianError {
    let lower = (code + " " + message).lowercased()
    if status == 401 || lower.contains("invalidapikey") || lower.contains("unauthorized") {
      return BailianError(
        httpStatus: status, code: code, serverMessage: message,
        summary: "百炼 API Key 无效或已过期（HTTP \(status)）",
        suggestion: "点击「API Key 管理」核对密钥是否失效或被删除，重新粘贴保存即可")
    }
    if lower.contains("allocationquota") || lower.contains("free") || lower.contains("arrearage")
      || lower.contains("exhausted") || lower.contains("quota")
    {
      return BailianError(
        httpStatus: status, code: code, serverMessage: message,
        summary: "免费额度已用完或触发用完即停（\(code.isEmpty ? "HTTP \(status)" : code)）",
        suggestion: "点击「免费额度」或「模型用量」查看对应模型的剩余额度")
    }
    if status == 403 || lower.contains("accessdenied") || lower.contains("forbidden") {
      return BailianError(
        httpStatus: status, code: code, serverMessage: message,
        summary: "当前密钥无权访问该模型或业务空间（HTTP \(status)）",
        suggestion: "检查密钥是否授权了所选模型，以及北京业务空间 ID 是否一致")
    }
    if status == 429 || lower.contains("throttl") || lower.contains("rate") {
      return BailianError(
        httpStatus: status, code: code, serverMessage: message,
        summary: "请求太频繁触发百炼限流（HTTP 429）",
        suggestion: "稍等 2 秒再重试")
    }
    if status == 400 || lower.contains("invalidparameter") || lower.contains("411") {
      return BailianError(
        httpStatus: status, code: code, serverMessage: message,
        summary: "参数或音色与模型不匹配（\(code.isEmpty ? "HTTP 400" : code)）",
        suggestion: message.isEmpty ? "请确认所选音色支持当前模型" : message)
    }
    if status == 404 {
      return BailianError(
        httpStatus: status, code: code, serverMessage: message,
        summary: "接口地址或北京业务空间 ID 不存在（HTTP 404）",
        suggestion: "检查「北京业务空间 ID」是否填对（只填空间 ID，不含域名）")
    }
    let detail = [code, message].filter { !$0.isEmpty }.joined(separator: ": ")
    return BailianError(
      httpStatus: status, code: code, serverMessage: message,
      summary: "百炼合成失败（HTTP \(status)\(detail.isEmpty ? "" : " · \(detail)")）",
      suggestion: "可点击「测试连接」或前往百炼控制台查看账号状态")
  }
}

enum Longyan {
  static let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
    "Library/Application Support/EchoCode")
  static let localCredFile = home.appendingPathComponent("credentials.json")
  static let identity: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "io.github.dlssd.EchoCode.bailian",
    kSecAttrAccount as String: "longyan",
  ]

  private static let cacheLock = NSLock()
  private static var cachedCredentials: (workspace: String, key: String)?

  static func clearCache() {
    cacheLock.lock()
    cachedCredentials = nil
    cacheLock.unlock()
  }

  static var hasLocalNoPromptFile: Bool {
    FileManager.default.fileExists(atPath: localCredFile.path)
  }

  static func writeLocalNoPromptFile(workspace: String, key: String) throws {
    let ws = workspace.trimmed
    let cleanKey = key.trimmed
    guard cleanKey.hasPrefix("sk-"), cleanKey.count > 20, CloudRoute(workspace: ws).ready else {
      throw URLError(.badURL)
    }
    let fm = FileManager.default
    try fm.createDirectory(
      at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let payload: [String: String] = ["workspace": ws, "api_key": cleanKey]
    let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
    let tmp = home.appendingPathComponent(".credentials-\(UUID().uuidString).tmp")
    guard fm.createFile(atPath: tmp.path, contents: data, attributes: [.posixPermissions: 0o600])
    else {
      throw URLError(.cannotWriteToFile)
    }
    if fm.fileExists(atPath: localCredFile.path) {
      let _ = try fm.replaceItemAt(localCredFile, withItemAt: tmp)
    } else {
      try fm.moveItem(at: tmp, to: localCredFile)
    }
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: localCredFile.path)
  }

  static func loadFromLocalNoPromptFile() -> (workspace: String, key: String)? {
    guard let data = try? Data(contentsOf: localCredFile),
      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let ws = (obj["workspace"] as? String)?.trimmed,
      let key = (obj["api_key"] as? String)?.trimmed,
      !ws.isEmpty, !key.isEmpty
    else { return nil }
    return (ws, key)
  }

  static func removeLocalNoPromptFile() {
    try? FileManager.default.removeItem(at: localCredFile)
    clearCache()
  }

  static func loadFromKeychainOnly() throws -> (workspace: String, key: String) {
    var q = identity
    q[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let d = result as? Data
    else { throw URLError(.userAuthenticationRequired) }
    let parts = String(decoding: d, as: UTF8.self).components(separatedBy: "\n")
    guard parts.count == 2 else { throw URLError(.badURL) }
    return (parts[0].trimmed, parts[1].trimmed)
  }

  /// Syncs existing macOS Keychain credentials into user-only (0600) local config so CLI/AI calls never prompt for Mac login password.
  static func enableLocalNoPromptFromKeychain() throws {
    cacheLock.lock()
    let memCached = cachedCredentials
    cacheLock.unlock()

    let creds: (workspace: String, key: String)
    if let existing = loadFromLocalNoPromptFile() {
      creds = existing
    } else if let mem = memCached {
      creds = mem
    } else {
      creds = try loadFromKeychainOnly()
    }
    try writeLocalNoPromptFile(workspace: creds.workspace, key: creds.key)
    cacheLock.lock()
    cachedCredentials = creds
    cacheLock.unlock()
  }

  static func save(_ key: String, workspace: String, allowLocalNoPrompt: Bool = true) -> Bool {
    guard key.trimmed.hasPrefix("sk-"), key.trimmed.count > 20,
      CloudRoute(workspace: workspace).ready
    else { return false }
    let ws = workspace.trimmed
    let cleanKey = key.trimmed
    let data = Data((ws + "\n" + cleanKey).utf8)
    let attrs = [kSecValueData as String: data]
    let code = SecItemAdd(identity.merging(attrs) { _, b in b } as CFDictionary, nil)
    let ok =
      code == errSecSuccess
      || (code == errSecDuplicateItem
        && SecItemUpdate(identity as CFDictionary, attrs as CFDictionary) == errSecSuccess)
    if ok {
      if allowLocalNoPrompt {
        try? writeLocalNoPromptFile(workspace: ws, key: cleanKey)
      }
      cacheLock.lock()
      cachedCredentials = (ws, cleanKey)
      cacheLock.unlock()
      UserDefaults.standard.set(ws, forKey: "workspace")
    }
    return ok
  }

  static func loadCredentials() throws -> (workspace: String, key: String) {
    cacheLock.lock()
    if let cached = cachedCredentials {
      cacheLock.unlock()
      return cached
    }
    cacheLock.unlock()

    // 1. Explicit environment variables (if provided)
    let env = ProcessInfo.processInfo.environment
    if let ws = env["ECHOCODE_WORKSPACE"]?.trimmed, let key = env["DASHSCOPE_API_KEY"]?.trimmed,
      !ws.isEmpty, !key.isEmpty
    {
      let creds = (ws, key)
      cacheLock.lock()
      cachedCredentials = creds
      cacheLock.unlock()
      return creds
    }

    // 2. User-only (0600) local credential file — zero macOS Keychain password prompts for AI/CLI!
    if let local = loadFromLocalNoPromptFile() {
      cacheLock.lock()
      cachedCredentials = local
      cacheLock.unlock()
      return local
    }

    // 3. Fallback to macOS Keychain
    let creds = try loadFromKeychainOnly()
    cacheLock.lock()
    cachedCredentials = creds
    cacheLock.unlock()
    return creds
  }

  static func load() throws -> (CloudRoute, String) {
    let creds = try loadCredentials()
    return (CloudRoute(workspace: creds.workspace), creds.key)
  }

  /// Backward-compatible SSE fetch used by T3Longyan helper.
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
    audio = fixWavHeader(audio)
    return (audio, tokens)
  }

  /// Backward-compatible entry point for T3 Code's isolated T3Longyan helper.
  static func synth(_ text: String) async throws -> (Data, Int) {
    let (route, key) = try load()
    return try await fetch(Brief.safe(text).trimmed, route: route, key: key)
  }

  // MARK: - Voiceover Studio Synthesis (Natural Continuous Text + Exact Timestamps)

  /// Splits text ONLY if it exceeds safe single-request size (1000 chars), keeping paragraphs intact.
  static func splitLongTextIfNeeded(_ text: String, limit: Int = 950) -> [String] {
    let cleaned = text.trimmed
    guard cleaned.count > limit else { return cleaned.isEmpty ? [] : [cleaned] }
    var chunks: [String] = []
    var rest = cleaned
    while !rest.isEmpty {
      if rest.count <= limit {
        chunks.append(rest)
        break
      }
      let window = rest.prefix(limit)
      var splitIndex: String.Index?
      // Prefer paragraph break first, then sentence-ending punctuation
      if let para = window.range(of: "\n\n", options: .backwards),
        window.distance(from: window.startIndex, to: para.lowerBound) > limit / 3
      {
        splitIndex = para.upperBound
      } else if let sent = window.lastIndex(where: { "。！？!?\n".contains($0) }),
        window.distance(from: window.startIndex, to: sent) > limit / 3
      {
        splitIndex = rest.index(after: sent)
      } else if let clause = window.lastIndex(where: { "，；,;、".contains($0) }),
        window.distance(from: window.startIndex, to: clause) > limit / 2
      {
        splitIndex = rest.index(after: clause)
      }
      let cut = splitIndex ?? window.endIndex
      let part = String(rest[..<cut]).trimmed
      if !part.isEmpty { chunks.append(part) }
      rest = String(rest[cut...]).trimmed
    }
    return chunks
  }

  static func synthesize(_ rawText: String, options: SynthOptions) async throws -> SynthResult {
    let creds = try loadCredentials()
    return try await synthesize(
      rawText, options: options, workspace: creds.workspace, key: creds.key)
  }

  static func synthesize(
    _ rawText: String, options: SynthOptions, workspace: String, key: String
  ) async throws -> SynthResult {
    let text = options.sanitize ? Brief.safe(rawText).trimmed : rawText.trimmed
    guard !text.isEmpty else {
      throw BailianError(
        httpStatus: 0, code: "EmptyText", serverMessage: "",
        summary: "配音文案不能为空", suggestion: "请输入或粘贴需要配音的文字")
    }
    let parts = splitLongTextIfNeeded(text, limit: 950)
    if parts.count == 1 {
      return try await synthesizeSingle(parts[0], options: options, workspace: workspace, key: key)
    }

    var results: [SynthResult] = []
    for part in parts {
      let r = try await synthesizeSingle(part, options: options, workspace: workspace, key: key)
      results.append(r)
    }
    return try mergeResults(results, gapMs: 0, options: options)
  }

  private static func synthesizeSingle(
    _ text: String, options: SynthOptions, workspace: String, key: String
  ) async throws -> SynthResult {
    var route = CloudRoute(workspace: workspace)
    route.model = options.model
    route.voiceIDOverride = options.voiceID
    route.instructionOverride = options.instruction
    route.format = options.format
    route.sampleRate = options.sampleRate
    route.rate = options.clampedRate
    route.pitch = options.clampedPitch
    route.volume = options.clampedVolume
    route.wordTimestampEnabled = options.wordTimestampEnabled

    let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }

    var req = try route.request(text: text, key: key, maxLength: 1200)
    req.setValue("enable", forHTTPHeaderField: "X-DashScope-SSE")

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(for: req)
    } catch {
      let ns = error as NSError
      if ns.code == NSURLErrorCancelled { throw error }
      throw BailianError(
        httpStatus: 0, code: "NetworkError", serverMessage: ns.localizedDescription,
        summary: "无法连接阿里云百炼服务（\(ns.localizedDescription)）",
        suggestion: "请检查网络连接、代理设置或业务空间 ID 是否正确")
    }

    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else {
      throw BailianError.from(status: status, body: data)
    }

    struct DraftSentence {
      var index: Int
      var text: String
      var words: [WordCue]
      var pcmStartByte: Int
      var pcmEndByte: Int
    }

    var streamAudio = Data()
    var wavHeaderStrippedCount = 0
    var wavDataOffset = 44
    var sentencesByIndex: [Int: DraftSentence] = [:]
    var sentenceOrder: [Int] = []
    var activeSentenceIndex: Int?
    var inputTokens = 0
    var outputTokens = 0
    var totalTokens = 0
    var characters = 0
    var requestID = ""
    var finalAudioURL: URL?

    func currentPcmBytes() -> Int {
      if options.format == .wav {
        return max(0, streamAudio.count - wavDataOffset)
      }
      return streamAudio.count
    }

    let rawString = String(decoding: data, as: UTF8.self)
    var sawDataLine = false

    for rawLine in rawString.split(whereSeparator: { $0.isNewline }) {
      let line = rawLine.trimmingCharacters(in: .whitespaces)
      guard line.hasPrefix("data:") else { continue }
      sawDataLine = true
      let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
      guard let jsonData = payload.data(using: .utf8),
        let event = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any]
      else { continue }

      if let errCode = event["code"] as? String, !errCode.isEmpty {
        let errMsg = (event["message"] as? String) ?? ""
        throw BailianError.classify(status: 200, code: errCode, message: errMsg)
      }
      if let rid = event["request_id"] as? String, !rid.isEmpty { requestID = rid }
      if let usage = event["usage"] as? [String: Any] {
        inputTokens = max(inputTokens, usage["input_tokens"] as? Int ?? 0)
        outputTokens = max(outputTokens, usage["output_tokens"] as? Int ?? 0)
        let tot =
          usage["total_tokens"] as? Int
          ?? ((usage["input_tokens"] as? Int ?? 0) + (usage["output_tokens"] as? Int ?? 0))
        totalTokens = max(totalTokens, tot)
        characters = max(characters, usage["characters"] as? Int ?? 0)
      }

      guard let out = event["output"] as? [String: Any] else { continue }
      let eventType = (out["type"] as? String) ?? ""
      let origText =
        ((out["original_text"] as? String)?.trimmed).flatMap { $0.isEmpty ? nil : $0 }
        ?? ((out["normalized_text"] as? String)?.trimmed).flatMap { $0.isEmpty ? nil : $0 }

      var sentIndex: Int?
      var parsedWords: [WordCue] = []
      if let sent = out["sentence"] as? [String: Any] {
        sentIndex = sent["index"] as? Int
        if let rawWords = sent["words"] as? [[String: Any]] {
          for w in rawWords {
            let wt = (w["text"] as? String) ?? ""
            let b = w["begin_time"] as? Int ?? 0
            let e = w["end_time"] as? Int ?? b
            if !wt.isEmpty || e > b {
              parsedWords.append(WordCue(text: wt, beginMs: b, endMs: max(b, e)))
            }
          }
        }
      }

      if let idx = sentIndex {
        if sentencesByIndex[idx] == nil {
          sentenceOrder.append(idx)
          sentencesByIndex[idx] = DraftSentence(
            index: idx, text: origText ?? "", words: [],
            pcmStartByte: currentPcmBytes(), pcmEndByte: currentPcmBytes())
        }
        if let t = origText, !t.isEmpty {
          sentencesByIndex[idx]?.text = t
        }
        if !parsedWords.isEmpty {
          // Merge words cleanly without duplicating exact same (beginMs, endMs, text)
          var existing = sentencesByIndex[idx]?.words ?? []
          if parsedWords.count >= existing.count
            && (existing.isEmpty || parsedWords.first?.beginMs == existing.first?.beginMs)
          {
            existing = parsedWords
          } else {
            for w in parsedWords where !existing.contains(w) {
              existing.append(w)
            }
          }
          sentencesByIndex[idx]?.words = existing
        }
        activeSentenceIndex = idx
      }

      if let clip = out["audio"] as? [String: Any] {
        if let urlStr = clip["url"] as? String, !urlStr.isEmpty, let u = URL(string: urlStr),
          CloudRoute.isAllowedAudioURL(u)
        {
          finalAudioURL = u
        }
        if let encoded = clip["data"] as? String, !encoded.isEmpty,
          let bytes = Data(base64Encoded: encoded)
        {
          if options.format == .wav {
            if streamAudio.isEmpty {
              streamAudio.append(bytes)
              if let header = parseWavHeader(streamAudio) {
                wavDataOffset = header.dataOffset
              }
            } else if bytes.count > 44 && bytes.starts(with: Data("RIFF".utf8)),
              let header = parseWavHeader(bytes)
            {
              // Guard against per-sentence WAV headers if server emits multiple
              streamAudio.append(bytes.subdata(in: header.dataOffset..<bytes.count))
              wavHeaderStrippedCount += 1
            } else {
              streamAudio.append(bytes)
            }
          } else {
            streamAudio.append(bytes)
          }
          if let idx = sentIndex ?? activeSentenceIndex {
            sentencesByIndex[idx]?.pcmEndByte = currentPcmBytes()
          }
        }
      }

      if eventType == "sentence-end", let idx = sentIndex {
        sentencesByIndex[idx]?.pcmEndByte = currentPcmBytes()
      }
    }

    if !sawDataLine {
      // Check if server returned a plain JSON error with HTTP 200
      if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let errCode = obj["code"] as? String
      {
        throw BailianError.classify(
          status: 200, code: errCode, message: (obj["message"] as? String) ?? "")
      }
      throw BailianError(
        httpStatus: 200, code: "EmptyStream", serverMessage: "",
        summary: "百炼返回了空音频数据",
        suggestion: "请检查文案或重试一次")
    }

    // Finalize audio bytes
    var finalAudio = streamAudio
    if options.format == .wav {
      guard finalAudio.count > 44 else {
        throw BailianError(
          httpStatus: 200, code: "EmptyAudio", serverMessage: "",
          summary: "未收到有效 WAV 音频数据",
          suggestion: "请检查文案内容并重试")
      }
      finalAudio = fixWavHeader(finalAudio)
    } else {
      // For MP3, prefer server-assembled URL if present (clean Xing/ID3 framing), fallback to stream bytes
      if let url = finalAudioURL {
        if let (downloaded, dlResp) = try? await session.data(from: url),
          (dlResp as? HTTPURLResponse)?.statusCode == 200, downloaded.count > 128
        {
          finalAudio = downloaded
        }
      }
      guard finalAudio.count > 128 else {
        throw BailianError(
          httpStatus: 200, code: "EmptyAudio", serverMessage: "",
          summary: "未收到有效 MP3 音频数据",
          suggestion: "请重试或切换 WAV 格式")
      }
    }

    let totalDurationMs = measureDurationMs(data: finalAudio, format: options.format, fallbackRate: options.sampleRate)

    // Normalize sentence & word timestamps into guaranteed cumulative milliseconds
    var finalSentences: [SentenceCue] = []
    let bytesPerSec: Double = {
      if options.format == .wav, let h = parseWavHeader(finalAudio), h.byteRate > 0 {
        return Double(h.byteRate)
      }
      return Double(options.sampleRate * 2)
    }()

    var prevEndMs = 0
    for (pos, idx) in sentenceOrder.enumerated() {
      guard let draft = sentencesByIndex[idx] else { continue }
      let sentenceText = draft.text.trimmed.isEmpty
        ? draft.words.map(\.text).joined().trimmed
        : draft.text.trimmed
      if sentenceText.isEmpty && draft.words.isEmpty && draft.pcmEndByte <= draft.pcmStartByte {
        continue
      }

      let byteStartMs =
        options.format == .wav
        ? Int((Double(draft.pcmStartByte) / bytesPerSec * 1000.0).rounded())
        : prevEndMs
      let byteEndMs =
        options.format == .wav
        ? Int((Double(draft.pcmEndByte) / bytesPerSec * 1000.0).rounded())
        : max(byteStartMs, prevEndMs)

      if !draft.words.isEmpty {
        let rawStart = draft.words.first!.beginMs
        // Detect if server resets timestamps per sentence vs emitting cumulative timestamps
        let shift: Int
        if pos > 0 && rawStart < prevEndMs - 80 {
          shift = options.format == .wav ? max(prevEndMs, byteStartMs) : prevEndMs
        } else {
          shift = 0
        }
        let shiftedWords = draft.words.map { w in
          WordCue(text: w.text, beginMs: w.beginMs + shift, endMs: max(w.beginMs + shift, w.endMs + shift))
        }
        let sBegin = shiftedWords.first!.beginMs
        let sEnd = max(sBegin, shiftedWords.last!.endMs)
        finalSentences.append(
          SentenceCue(
            index: finalSentences.count, text: sentenceText, beginMs: sBegin, endMs: sEnd,
            words: shiftedWords))
        prevEndMs = max(prevEndMs, sEnd)
      } else if options.format == .wav && byteEndMs > byteStartMs {
        finalSentences.append(
          SentenceCue(
            index: finalSentences.count, text: sentenceText, beginMs: byteStartMs, endMs: byteEndMs,
            words: []))
        prevEndMs = max(prevEndMs, byteEndMs)
      } else {
        // Temporary placeholder; will proportionally distribute below if MP3 omitted words
        finalSentences.append(
          SentenceCue(
            index: finalSentences.count, text: sentenceText, beginMs: prevEndMs, endMs: prevEndMs,
            words: []))
      }
    }

    // If MP3 had sentences without word timestamps (all 0 duration), estimate proportionally from total duration
    if !finalSentences.isEmpty && finalSentences.allSatisfy({ $0.durationMs == 0 }) && totalDurationMs > 0 {
      let totalChars = max(1, finalSentences.reduce(0) { $0 + max(1, $1.text.count) })
      var cursor = 0
      for i in finalSentences.indices {
        let weight = Double(max(1, finalSentences[i].text.count)) / Double(totalChars)
        let dur = i == finalSentences.count - 1 ? max(0, totalDurationMs - cursor) : Int((Double(totalDurationMs) * weight).rounded())
        finalSentences[i].beginMs = cursor
        finalSentences[i].endMs = cursor + dur
        cursor += dur
      }
    }

    if finalSentences.isEmpty {
      finalSentences = [
        SentenceCue(index: 0, text: text, beginMs: 0, endMs: totalDurationMs, words: [])
      ]
    }

    let _ = wavHeaderStrippedCount
    return SynthResult(
      audioData: finalAudio,
      format: options.format,
      sampleRate: options.sampleRate,
      durationMs: totalDurationMs,
      sentences: finalSentences,
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      totalTokens: totalTokens,
      characters: max(characters, text.count),
      requestID: requestID,
      model: options.model,
      voiceID: options.voiceID,
      rate: options.clampedRate,
      pitch: options.clampedPitch,
      instruction: options.instruction
    )
  }

  /// Merge multiple SynthResults into a single continuous audio track with optional silence gap (ms).
  static func mergeResults(_ results: [SynthResult], gapMs: Int, options: SynthOptions) throws
    -> SynthResult
  {
    guard let first = results.first else { throw URLError(.cannotDecodeContentData) }
    if results.count == 1 { return first }

    let mergedAudio: Data
    var allSentences: [SentenceCue] = []
    var cursorMs = 0

    if first.format == .wav {
      mergedAudio = try concatenateWav(results.map(\.audioData), gapMs: gapMs)
      for (idx, r) in results.enumerated() {
        for s in r.sentences {
          let shiftedWords = s.words.map {
            WordCue(text: $0.text, beginMs: $0.beginMs + cursorMs, endMs: $0.endMs + cursorMs)
          }
          allSentences.append(
            SentenceCue(
              index: allSentences.count, text: s.text, beginMs: s.beginMs + cursorMs,
              endMs: s.endMs + cursorMs, words: shiftedWords))
        }
        cursorMs += r.durationMs + (idx < results.count - 1 ? max(0, gapMs) : 0)
      }
    } else {
      // MP3 concatenation (direct frame concat; silence gap note handled via timestamps without altering frames)
      var combined = Data()
      for r in results {
        combined.append(stripID3Tag(r.audioData))
        for s in r.sentences {
          let shiftedWords = s.words.map {
            WordCue(text: $0.text, beginMs: $0.beginMs + cursorMs, endMs: $0.endMs + cursorMs)
          }
          allSentences.append(
            SentenceCue(
              index: allSentences.count, text: s.text, beginMs: s.beginMs + cursorMs,
              endMs: s.endMs + cursorMs, words: shiftedWords))
        }
        cursorMs += r.durationMs
      }
      mergedAudio = combined
    }

    let totalDuration = measureDurationMs(
      data: mergedAudio, format: first.format, fallbackRate: first.sampleRate)
    return SynthResult(
      audioData: mergedAudio,
      format: first.format,
      sampleRate: first.sampleRate,
      durationMs: max(totalDuration, cursorMs),
      sentences: allSentences,
      inputTokens: results.reduce(0) { $0 + $1.inputTokens },
      outputTokens: results.reduce(0) { $0 + $1.outputTokens },
      totalTokens: results.reduce(0) { $0 + $1.totalTokens },
      characters: results.reduce(0) { $0 + $1.characters },
      requestID: results.last?.requestID ?? "",
      model: options.model,
      voiceID: options.voiceID,
      rate: options.clampedRate,
      pitch: options.clampedPitch,
      instruction: options.instruction
    )
  }

  static func testConnection(model: String = "qwen-audio-3.1-tts-flash", voiceID: String = "longyan_v3.1")
    async -> ConnectionReport
  {
    let start = Date()
    do {
      var opts = SynthOptions()
      opts.model = model
      opts.voiceID = voiceID
      opts.format = .wav
      opts.wordTimestampEnabled = true
      let res = try await synthesize("连接正常。", options: opts)
      let ms = Int(Date().timeIntervalSince(start) * 1000)
      let tsInfo = res.sentences.first?.words.isEmpty == false ? " · 字级时间戳正常" : ""
      return ConnectionReport(
        ok: true,
        title: "连接正常（耗时 \(ms)ms）",
        detail: "模型 \(model) / 音色 \(voiceID) 可正常合成（\(res.totalTokens) Token\(tsInfo)）",
        latencyMs: ms, model: model, voiceID: voiceID)
    } catch let err as BailianError {
      let ms = Int(Date().timeIntervalSince(start) * 1000)
      return ConnectionReport(
        ok: false, title: err.summary, detail: err.suggestion,
        latencyMs: ms, model: model, voiceID: voiceID)
    } catch {
      let ms = Int(Date().timeIntervalSince(start) * 1000)
      let ns = error as NSError
      if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorUserAuthenticationRequired {
        return ConnectionReport(
          ok: false, title: "尚未配置百炼密钥",
          detail: "请在上方填写北京业务空间 ID 与百炼 API Key 后点击保存",
          latencyMs: ms, model: model, voiceID: voiceID)
      }
      return ConnectionReport(
        ok: false, title: "连接失败：\(error.localizedDescription)",
        detail: "请检查网络或前往百炼控制台确认账号与额度状态",
        latencyMs: ms, model: model, voiceID: voiceID)
    }
  }

  // MARK: - Audio Helpers (WAV Header / Duration / Concatenation)

  struct WavHeaderInfo {
    var sampleRate: Int
    var channels: Int
    var bitsPerSample: Int
    var byteRate: Int
    var dataOffset: Int
  }

  static func parseWavHeader(_ data: Data) -> WavHeaderInfo? {
    guard data.count >= 44, data.starts(with: Data("RIFF".utf8)) else { return nil }
    func u16(_ offset: Int) -> Int {
      guard offset + 2 <= data.count else { return 0 }
      return Int(data[offset]) | (Int(data[offset + 1]) << 8)
    }
    func u32(_ offset: Int) -> Int {
      guard offset + 4 <= data.count else { return 0 }
      return Int(data[offset]) | (Int(data[offset + 1]) << 8)
        | (Int(data[offset + 2]) << 16) | (Int(data[offset + 3]) << 24)
    }
    let channels = max(1, u16(22))
    let sampleRate = max(8000, u32(24))
    let bitsPerSample = max(8, u16(34))
    let byteRate = max(sampleRate * channels * (bitsPerSample / 8), u32(28))
    guard let block = data.range(of: Data("data".utf8), in: 12..<min(512, data.count)),
      block.upperBound + 4 <= data.count
    else { return nil }
    return WavHeaderInfo(
      sampleRate: sampleRate, channels: channels, bitsPerSample: bitsPerSample,
      byteRate: byteRate, dataOffset: block.upperBound + 4)
  }

  static func fixWavHeader(_ input: Data) -> Data {
    var audio = input
    if audio.starts(with: Data("RIFF".utf8)),
      let block = audio.range(of: Data("data".utf8), in: 12..<min(512, audio.count)),
      block.upperBound + 4 <= audio.count
    {
      func size(_ value: Int) -> Data {
        var n = UInt32(max(0, value)).littleEndian
        return withUnsafeBytes(of: &n) { Data($0) }
      }
      audio.replaceSubrange(4..<8, with: size(audio.count - 8))
      audio.replaceSubrange(
        block.upperBound..<block.upperBound + 4, with: size(audio.count - block.upperBound - 4))
    }
    return audio
  }

  static func concatenateWav(_ clips: [Data], gapMs: Int) throws -> Data {
    guard let first = clips.first, let header = parseWavHeader(first) else {
      throw URLError(.cannotDecodeContentData)
    }
    var out = Data(first.prefix(header.dataOffset))
    let frameSize = max(2, header.channels * (header.bitsPerSample / 8))
    let silenceFrames = Int((Double(max(0, gapMs)) / 1000.0 * Double(header.sampleRate)).rounded())
    let silence = Data(count: silenceFrames * frameSize)

    for (idx, clip) in clips.enumerated() {
      guard let h = parseWavHeader(clip), clip.count > h.dataOffset else { continue }
      out.append(clip.subdata(in: h.dataOffset..<clip.count))
      if idx < clips.count - 1 && !silence.isEmpty {
        out.append(silence)
      }
    }
    return fixWavHeader(out)
  }

  static func stripID3Tag(_ data: Data) -> Data {
    // Strip leading ID3v2 header when concatenating MP3 clips
    guard data.count > 10, data[0] == 0x49, data[1] == 0x44, data[2] == 0x33 else { return data }
    let size =
      (Int(data[6] & 0x7F) << 21) | (Int(data[7] & 0x7F) << 14) | (Int(data[8] & 0x7F) << 7)
      | Int(data[9] & 0x7F)
    let offset = 10 + size
    return offset < data.count ? data.subdata(in: offset..<data.count) : data
  }

  static func measureDurationMs(data: Data, format: AudioFormat, fallbackRate: Int) -> Int {
    if format == .wav, let h = parseWavHeader(data), h.byteRate > 0 {
      let pcmLen = max(0, data.count - h.dataOffset)
      return Int((Double(pcmLen) / Double(h.byteRate) * 1000.0).rounded())
    }
    if let player = try? AVAudioPlayer(data: data), player.duration > 0 {
      return Int((player.duration * 1000.0).rounded())
    }
    return 0
  }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
