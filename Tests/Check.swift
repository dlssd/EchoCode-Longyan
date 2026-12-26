import Foundation

@main
struct Check {
  static func main() throws {
    // 1. Backward-compatible Brief sanitization (still used by isolated T3Longyan helper)
    let bad = Brief.safe("测试 https://example.invalid 密码：secret123 `code`")
    precondition(!bad.contains("example.invalid") && !bad.contains("secret123") && bad.contains("测试"))

    // 2. Voice catalog & instruction weighted length rules (CJK=2, ASCII=1, max=100)
    precondition(VoiceCatalog.builtIn.count >= 80)
    precondition(VoiceCatalog.builtIn.first?.id == "longyan_v3.1")
    let ids = VoiceCatalog.builtIn.map(\.id)
    precondition(Set(ids).count == ids.count, "Duplicate voice IDs in VoiceCatalog")
    precondition(VoiceCatalog.weightedLength("你好ab") == 6)
    let longInstr = String(repeating: "语", count: 60)
    let clamped = VoiceCatalog.clampInstruction(longInstr, maxWeighted: 100)
    precondition(VoiceCatalog.weightedLength(clamped) == 100 && clamped.count == 50)

    // 3. CloudRoute request builder (rate, pitch, format, word_timestamp_enabled, instruction)
    var route = CloudRoute()
    route.workspace = "bad@other.invalid/"
    precondition(!route.ready)
    route.workspace = "ws-demo123"
    route.voiceIDOverride = "anmingyuan_v3.1"
    route.format = .mp3
    route.rate = 1.25
    route.pitch = 0.95
    route.wordTimestampEnabled = true
    route.instructionOverride = "用清晰自然的普通话做科普讲解。"
    let req = try route.request(text: "大家好，欢迎来到科普频道。", key: "TEST")
    precondition(req.url?.host == "ws-demo123.cn-beijing.maas.aliyuncs.com")
    let obj = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String: Any]
    let input = obj["input"] as! [String: Any]
    precondition(input["voice"] as? String == "anmingyuan_v3.1")
    precondition(input["format"] as? String == "mp3")
    precondition(input["rate"] as? Double == 1.25)
    precondition(input["pitch"] as? Double == 0.95)
    precondition(input["word_timestamp_enabled"] as? Bool == true)
    precondition(input["instruction"] as? String == "用清晰自然的普通话做科普讲解。")

    // URL allowlist check
    let sample = Data(
      #"{"output":{"audio":{"url":"https://example.oss-cn-beijing.aliyuncs.com/demo.mp3"}}}"#.utf8)
    let url = try CloudRoute.resultURL(sample)
    precondition(url.lastPathComponent == "demo.mp3")
    precondition(
      (try? CloudRoute.resultURL(
        Data(#"{"output":{"audio":{"url":"https://other.invalid/path"}}}"#.utf8))) == nil)

    // 4. Long text safety splitter (keeps paragraphs intact under limit, splits only > limit)
    let shortText = "我吃完饭，然后等一下去看电影。这句不会被强行拆开。"
    precondition(Longyan.splitLongTextIfNeeded(shortText, limit: 950) == [shortText])
    let huge = Array(repeating: "这是一段完整的科普说明文字，包含正常标点。", count: 70).joined()
    let split = Longyan.splitLongTextIfNeeded(huge, limit: 500)
    precondition(split.count >= 3 && split.allSatisfy { $0.count <= 500 })

    // 5. Bailian error diagnostics
    let err401 = BailianError.from(
      status: 401, body: Data(#"{"code":"InvalidApiKey","message":"Invalid API-key provided."}"#.utf8))
    precondition(err401.summary.contains("无效或已过期"))
    let errQuota = BailianError.from(
      status: 403, body: Data(#"{"code":"AllocationQuota.FreeTierOnly","message":"Free tier exhausted"}"#.utf8))
    precondition(errQuota.summary.contains("免费额度"))

    // 6. WAV header fix, duration measurement & lossless WAV concatenation with silence gap
    func makeWav(durationMs: Int, sampleRate: Int = 24000) -> Data {
      let samples = sampleRate * durationMs / 1000
      let pcmBytes = samples * 2
      var d = Data()
      d.append(Data("RIFF".utf8))
      var riffSize = UInt32(36 + pcmBytes).littleEndian
      d.append(withUnsafeBytes(of: &riffSize) { Data($0) })
      d.append(Data("WAVEfmt ".utf8))
      var fmtSize = UInt32(16).littleEndian
      d.append(withUnsafeBytes(of: &fmtSize) { Data($0) })
      var audioFmt = UInt16(1).littleEndian
      var channels = UInt16(1).littleEndian
      var sr = UInt32(sampleRate).littleEndian
      var br = UInt32(sampleRate * 2).littleEndian
      var align = UInt16(2).littleEndian
      var bps = UInt16(16).littleEndian
      d.append(withUnsafeBytes(of: &audioFmt) { Data($0) })
      d.append(withUnsafeBytes(of: &channels) { Data($0) })
      d.append(withUnsafeBytes(of: &sr) { Data($0) })
      d.append(withUnsafeBytes(of: &br) { Data($0) })
      d.append(withUnsafeBytes(of: &align) { Data($0) })
      d.append(withUnsafeBytes(of: &bps) { Data($0) })
      d.append(Data("data".utf8))
      var dataSize = UInt32(pcmBytes).littleEndian
      d.append(withUnsafeBytes(of: &dataSize) { Data($0) })
      d.append(Data(repeating: 0x10, count: pcmBytes))
      return d
    }

    let wavA = makeWav(durationMs: 1000)
    let wavB = makeWav(durationMs: 1500)
    precondition(Longyan.measureDurationMs(data: wavA, format: .wav, fallbackRate: 24000) == 1000)
    let stitched = try Longyan.concatenateWav([wavA, wavB], gapMs: 500)
    precondition(Longyan.measureDurationMs(data: stitched, format: .wav, fallbackRate: 24000) == 3000)

    // 7. TimelineExporter TXT / SRT / JSON export bundle
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("echo-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let resA = SynthResult(
      audioData: wavA, format: .wav, sampleRate: 24000, durationMs: 1000,
      sentences: [
        SentenceCue(
          index: 0, text: "第一句测试文案。", beginMs: 0, endMs: 1000,
          words: [WordCue(text: "第一句", beginMs: 0, endMs: 400)])
      ],
      inputTokens: 10, outputTokens: 20, totalTokens: 30, characters: 8, requestID: "req-1",
      model: "qwen-audio-3.1-tts-flash", voiceID: "longyan_v3.1", rate: 1.0, pitch: 1.0, instruction: "")
    let resB = SynthResult(
      audioData: wavB, format: .wav, sampleRate: 24000, durationMs: 1500,
      sentences: [
        SentenceCue(index: 0, text: "第二句换男声讲解。", beginMs: 0, endMs: 1500, words: [])
      ],
      inputTokens: 12, outputTokens: 25, totalTokens: 37, characters: 9, requestID: "req-2",
      model: "qwen-audio-3.1-tts-flash", voiceID: "anmingyuan_v3.1", rate: 1.1, pitch: 1.0, instruction: "")

    let segs = [
      ExportSegmentInput(
        index: 0, note: "开场", text: "第一句测试文案。", voiceID: "longyan_v3.1", voiceName: "龙颜",
        model: "qwen-audio-3.1-tts-flash", rate: 1.0, pitch: 1.0, instruction: "",
        targetDurationSeconds: 1.0, result: resA),
      ExportSegmentInput(
        index: 1, note: "演示", text: "第二句换男声讲解。", voiceID: "anmingyuan_v3.1", voiceName: "安明远",
        model: "qwen-audio-3.1-tts-flash", rate: 1.1, pitch: 1.0, instruction: "",
        targetDurationSeconds: 1.0, result: resB),
    ]
    let bundle = try TimelineExporter.export(
      segments: segs,
      config: ExportConfig(
        outputRoot: tempDir, projectName: "测试项目", format: .wav, mode: .both, gapSeconds: 0.5))
    precondition(bundle.totalDurationMs == 3000)
    precondition(bundle.combinedSentences.count == 2)
    precondition(bundle.combinedSentences[1].beginMs == 1500 && bundle.combinedSentences[1].endMs == 3000)
    precondition(bundle.segmentAudioURLs.count == 2)
    precondition(bundle.masterAudioURL != nil && FileManager.default.fileExists(atPath: bundle.masterAudioURL!.path))
    precondition(bundle.srtText.contains("00:00:01,500 --> 00:00:03,000"))
    precondition(bundle.timestampsText.contains("超长 +0.50s"))
    precondition(bundle.jsonText.contains("\"begin_ms\" : 1500"))
    precondition(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent("AI调用说明.md").path))

    print("PASS · 音色库(\(VoiceCatalog.builtIn.count)个)、指令限长、百炼参数、报错诊断、WAV无损拼接、TXT/SRT/JSON时间轴导出全部通过")
  }
}
