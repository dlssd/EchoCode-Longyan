import Foundation

enum ExportMode: String, CaseIterable, Identifiable, Codable {
  case merged = "整轨音频（推荐）"
  case perSegment = "按段拆分音频"
  case both = "整轨 + 分段全都要"
  var id: String { rawValue }
}

struct ExportSegmentInput {
  var index: Int
  var note: String
  var text: String
  var voiceID: String
  var voiceName: String
  var model: String
  var rate: Double
  var pitch: Double
  var instruction: String
  var targetDurationSeconds: Double?
  var result: SynthResult
}

struct ExportConfig {
  var outputRoot: URL
  var projectName: String
  var format: AudioFormat
  var mode: ExportMode
  var gapSeconds: Double
  var writeTimestampsTxt: Bool = true
  var writeSRT: Bool = true
  var writeJSON: Bool = true
}

struct ExportBundle {
  var folderURL: URL
  var masterAudioURL: URL?
  var segmentAudioURLs: [URL]
  var timestampsTxtURL: URL?
  var srtURL: URL?
  var jsonURL: URL?
  var scriptURL: URL?
  var totalDurationMs: Int
  var combinedSentences: [SentenceCue]
  var timestampsText: String
  var srtText: String
  var jsonText: String
  var aiHandoffPrompt: String
}

enum TimelineExporter {
  static var defaultOutputRoot: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Documents")
      .appendingPathComponent("EchoCode配音")
  }

  static var cliBinaryPath: String {
    Longyan.home.appendingPathComponent("echo-voice").path
  }

  static func formatClock(_ ms: Int) -> String {
    let clamped = max(0, ms)
    let minutes = clamped / 60000
    let seconds = (clamped % 60000) / 1000
    let centis = (clamped % 1000) / 10
    return String(format: "%02d:%02d.%02d", minutes, seconds, centis)
  }

  static func formatSRTTime(_ ms: Int) -> String {
    let clamped = max(0, ms)
    let hours = clamped / 3_600_000
    let minutes = (clamped % 3_600_000) / 60_000
    let seconds = (clamped % 60_000) / 1000
    let millis = clamped % 1000
    return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, millis)
  }

  static func formatSeconds(_ ms: Int) -> String {
    String(format: "%.2fs", Double(max(0, ms)) / 1000.0)
  }

  static func safeFileName(_ raw: String, fallback: String = "配音") -> String {
    let cleaned = raw.trimmed
      .replacingOccurrences(of: #"[/:\\?%*|\"<>]"#, with: "-", options: .regularExpression)
      .replacingOccurrences(of: #"\s+"#, with: "-", options: .regularExpression)
      .trimmingCharacters(in: CharacterSet(charactersIn: "-."))
    if cleaned.isEmpty { return fallback }
    return String(cleaned.prefix(36))
  }

  static func buildSRT(_ sentences: [SentenceCue]) -> String {
    var lines: [String] = []
    for (i, s) in sentences.enumerated() {
      let text = s.text.trimmed
      guard !text.isEmpty else { continue }
      let start = formatSRTTime(s.beginMs)
      let end = formatSRTTime(max(s.beginMs + 100, s.endMs))
      lines.append("\(i + 1)")
      lines.append("\(start) --> \(end)")
      lines.append(text)
      lines.append("")
    }
    return lines.joined(separator: "\n")
  }

  static func buildTimestampsTxt(
    projectName: String,
    masterAudioPath: String?,
    format: AudioFormat,
    sampleRate: Int,
    totalDurationMs: Int,
    segments: [ExportSegmentInput],
    segmentOffsets: [(startMs: Int, endMs: Int, filePath: String?)],
    combinedSentences: [SentenceCue]
  ) -> String {
    var out: [String] = []
    out.append("# EchoCode 配音时间轴")
    out.append("# 项目: \(projectName)")
    if let path = masterAudioPath {
      out.append("# 主音频: \(path)")
    }
    let voiceSummary = Array(Set(segments.map { "\($0.voiceName)(\($0.voiceID))" })).sorted()
      .joined(separator: "、")
    out.append(
      "# 总时长: \(formatClock(totalDurationMs)) (\(formatSeconds(totalDurationMs))) | 格式: \(format.shortTitle) \(sampleRate)Hz | 音色: \(voiceSummary)"
    )
    out.append("")

    if segments.count > 1 || segments.first?.targetDurationSeconds != nil
      || !(segments.first?.note.trimmed.isEmpty ?? true)
    {
      out.append("## 分段信息（供音画对齐与节奏微调）")
      for (idx, seg) in segments.enumerated() {
        let info = segmentOffsets[idx]
        let notePart = seg.note.trimmed.isEmpty ? "" : " | 镜头: \(seg.note.trimmed)"
        var targetPart = ""
        if let target = seg.targetDurationSeconds, target > 0 {
          let actualSec = Double(seg.result.durationMs) / 1000.0
          let diff = actualSec - target
          let status =
            abs(diff) <= 0.35
            ? "刚好对齐"
            : (diff > 0
              ? String(format: "超长 +%.2fs", diff) : String(format: "偏短 %.2fs", diff))
          targetPart = String(format: " | 目标: %.2fs（%@）", target, status)
        }
        let filePart = info.filePath.map { " | 文件: \($0)" } ?? ""
        out.append(
          String(
            format:
              "段落 %02d [%@ -> %@] (%@) | %@ | 语速 %.2g×%@%@%@",
            idx + 1, formatClock(info.startMs), formatClock(info.endMs),
            formatSeconds(seg.result.durationMs), seg.voiceName, seg.rate,
            notePart, targetPart, filePart)
        )
      }
      out.append("")
    }

    out.append("## 逐句时间轴")
    for s in combinedSentences {
      out.append(
        "[\(formatClock(s.beginMs)) -> \(formatClock(s.endMs))] (\(formatSeconds(s.durationMs))) \(s.text)"
      )
    }
    return out.joined(separator: "\n") + "\n"
  }

  static func buildTimelineJSON(
    projectName: String,
    folderPath: String,
    masterAudioPath: String?,
    format: AudioFormat,
    sampleRate: Int,
    gapMs: Int,
    totalDurationMs: Int,
    segments: [ExportSegmentInput],
    segmentOffsets: [(startMs: Int, endMs: Int, filePath: String?)],
    combinedSentences: [SentenceCue]
  ) -> String {
    let segDicts: [[String: Any]] = segments.enumerated().map { idx, seg in
      let off = segmentOffsets[idx]
      var d: [String: Any] = [
        "index": idx + 1,
        "note": seg.note,
        "text": seg.text,
        "voice_id": seg.voiceID,
        "voice_name": seg.voiceName,
        "model": seg.model,
        "rate": seg.rate,
        "pitch": seg.pitch,
        "instruction": seg.instruction,
        "start_ms": off.startMs,
        "end_ms": off.endMs,
        "duration_ms": seg.result.durationMs,
        "duration_seconds": (Double(seg.result.durationMs) / 1000.0 * 1000).rounded() / 1000,
        "start_clock": formatClock(off.startMs),
        "end_clock": formatClock(off.endMs),
      ]
      if let fp = off.filePath { d["audio_path"] = fp }
      if let target = seg.targetDurationSeconds, target > 0 {
        let targetMs = Int((target * 1000).rounded())
        d["target_duration_ms"] = targetMs
        d["delta_ms"] = seg.result.durationMs - targetMs
      }
      return d
    }

    let sentDicts: [[String: Any]] = combinedSentences.enumerated().map { idx, s in
      var d: [String: Any] = [
        "index": idx + 1,
        "text": s.text,
        "begin_ms": s.beginMs,
        "end_ms": s.endMs,
        "duration_ms": s.durationMs,
        "begin_clock": formatClock(s.beginMs),
        "end_clock": formatClock(s.endMs),
      ]
      if !s.words.isEmpty {
        d["words"] = s.words.map { w -> [String: Any] in
          ["text": w.text, "begin_ms": w.beginMs, "end_ms": w.endMs]
        }
      }
      return d
    }

    var root: [String: Any] = [
      "tool": "EchoCode Voice Studio",
      "project": projectName,
      "folder_path": folderPath,
      "format": format.rawValue,
      "sample_rate": sampleRate,
      "segment_gap_ms": gapMs,
      "total_duration_ms": totalDurationMs,
      "total_duration_seconds": (Double(totalDurationMs) / 1000.0 * 1000).rounded() / 1000,
      "total_duration_clock": formatClock(totalDurationMs),
      "segments": segDicts,
      "sentences": sentDicts,
    ]
    if let master = masterAudioPath { root["audio_path"] = master }

    guard
      let data = try? JSONSerialization.data(
        withJSONObject: root, options: [.prettyPrinted, .sortedKeys]),
      let str = String(data: data, encoding: .utf8)
    else { return "{}" }
    return str + "\n"
  }

  static func buildAIHandoffPrompt(
    projectName: String,
    folderPath: String?,
    masterAudioPath: String?,
    timestampsTxtPath: String?,
    srtPath: String?,
    jsonPath: String?,
    totalDurationMs: Int,
    combinedSentences: [SentenceCue]
  ) -> String {
    var lines: [String] = []
    lines.append("这是由 EchoCode 配音工作台生成的配音素材与精确时间轴，你可以直接读取这些文件来做视频剪辑、音画对齐或台词节奏微调：")
    lines.append("")
    lines.append("- 项目：\(projectName)")
    lines.append("- 总时长：\(formatClock(totalDurationMs))（\(formatSeconds(totalDurationMs))）")
    if let folder = folderPath { lines.append("- 导出目录：`\(folder)`") }
    if let audio = masterAudioPath { lines.append("- 配音文件：`\(audio)`") }
    if let txt = timestampsTxtPath { lines.append("- 时间轴文本：`\(txt)`") }
    if let srt = srtPath { lines.append("- 字幕文件：`\(srt)`") }
    if let json = jsonPath { lines.append("- 结构化时间轴（含字级时间戳）：`\(json)`") }
    lines.append("")
    lines.append("逐句时间轴：")
    for s in combinedSentences {
      lines.append(
        "- [\(formatClock(s.beginMs)) -> \(formatClock(s.endMs))] (\(formatSeconds(s.durationMs))) \(s.text)"
      )
    }
    lines.append("")
    lines.append("如果你需要重新生成某句配音（换音色、调语速或微调台词），可以直接调用本机工具：`\(cliBinaryPath)`。")
    return lines.joined(separator: "\n")
  }

  static func buildPreview(
    projectName: String,
    segments: [ExportSegmentInput],
    format: AudioFormat,
    gapSeconds: Double
  ) -> (totalMs: Int, sentences: [SentenceCue], txt: String, srt: String, json: String) {
    let gapMs = format == .wav ? Int((max(0, gapSeconds) * 1000).rounded()) : 0
    var cursor = 0
    var offsets: [(Int, Int, String?)] = []
    var allSentences: [SentenceCue] = []
    for (idx, seg) in segments.enumerated() {
      let start = cursor
      let end = cursor + seg.result.durationMs
      offsets.append((start, end, nil))
      for s in seg.result.sentences {
        let shiftedWords = s.words.map {
          WordCue(text: $0.text, beginMs: $0.beginMs + start, endMs: $0.endMs + start)
        }
        allSentences.append(
          SentenceCue(
            index: allSentences.count, text: s.text, beginMs: s.beginMs + start,
            endMs: s.endMs + start, words: shiftedWords))
      }
      cursor = end + (idx < segments.count - 1 ? gapMs : 0)
    }
    let sampleRate = segments.first?.result.sampleRate ?? 24000
    let txt = buildTimestampsTxt(
      projectName: projectName, masterAudioPath: nil, format: format, sampleRate: sampleRate,
      totalDurationMs: cursor, segments: segments, segmentOffsets: offsets,
      combinedSentences: allSentences)
    let srt = buildSRT(allSentences)
    let json = buildTimelineJSON(
      projectName: projectName, folderPath: "", masterAudioPath: nil, format: format,
      sampleRate: sampleRate, gapMs: gapMs, totalDurationMs: cursor, segments: segments,
      segmentOffsets: offsets, combinedSentences: allSentences)
    return (cursor, allSentences, txt, srt, json)
  }

  static func export(segments: [ExportSegmentInput], config: ExportConfig) throws -> ExportBundle {
    guard !segments.isEmpty else {
      throw BailianError(
        httpStatus: 0, code: "NothingToExport", serverMessage: "",
        summary: "还没有可导出的配音", suggestion: "请先点击「一键合成」生成配音后再导出")
    }
    let fm = FileManager.default
    try fm.createDirectory(at: config.outputRoot, withIntermediateDirectories: true)

    let df = DateFormatter()
    df.dateFormat = "yyyyMMdd-HHmmss"
    let stamp = df.string(from: Date())
    let cleanTitle = safeFileName(config.projectName, fallback: "配音")
    let folder = config.outputRoot.appendingPathComponent("\(stamp)-\(cleanTitle)")
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)

    let gapMs = config.format == .wav ? Int((max(0, config.gapSeconds) * 1000).rounded()) : 0
    var cursor = 0
    var offsets: [(startMs: Int, endMs: Int, filePath: String?)] = []
    var allSentences: [SentenceCue] = []
    var segURLs: [URL] = []

    let needSegments = config.mode == .perSegment || config.mode == .both
    let needMaster = config.mode == .merged || config.mode == .both || segments.count == 1

    for (idx, seg) in segments.enumerated() {
      let start = cursor
      let end = cursor + seg.result.durationMs
      var segFilePath: String?
      if needSegments {
        let label = seg.note.trimmed.isEmpty ? seg.voiceName : safeFileName(seg.note, fallback: seg.voiceName)
        let name = String(format: "%02d_%@.%@", idx + 1, label, config.format.fileExtension)
        let url = folder.appendingPathComponent(name)
        try seg.result.audioData.write(to: url)
        segURLs.append(url)
        segFilePath = url.path
      }
      offsets.append((start, end, segFilePath))
      for s in seg.result.sentences {
        let shiftedWords = s.words.map {
          WordCue(text: $0.text, beginMs: $0.beginMs + start, endMs: $0.endMs + start)
        }
        allSentences.append(
          SentenceCue(
            index: allSentences.count, text: s.text, beginMs: s.beginMs + start,
            endMs: s.endMs + start, words: shiftedWords))
      }
      cursor = end + (idx < segments.count - 1 ? gapMs : 0)
    }

    var masterURL: URL?
    var totalDurationMs = cursor
    if needMaster {
      let masterData: Data
      if segments.count == 1 {
        masterData = segments[0].result.audioData
      } else if config.format == .wav {
        masterData = try Longyan.concatenateWav(segments.map(\.result.audioData), gapMs: gapMs)
      } else {
        var combined = Data()
        for seg in segments { combined.append(Longyan.stripID3Tag(seg.result.audioData)) }
        masterData = combined
      }
      let url = folder.appendingPathComponent("\(cleanTitle).\(config.format.fileExtension)")
      try masterData.write(to: url)
      masterURL = url
      totalDurationMs = max(
        cursor,
        Longyan.measureDurationMs(
          data: masterData, format: config.format,
          fallbackRate: segments.first?.result.sampleRate ?? 24000))
    }

    let sampleRate = segments.first?.result.sampleRate ?? 24000
    let txtText = buildTimestampsTxt(
      projectName: config.projectName, masterAudioPath: masterURL?.path, format: config.format,
      sampleRate: sampleRate, totalDurationMs: totalDurationMs, segments: segments,
      segmentOffsets: offsets, combinedSentences: allSentences)
    let srtText = buildSRT(allSentences)
    let jsonText = buildTimelineJSON(
      projectName: config.projectName, folderPath: folder.path, masterAudioPath: masterURL?.path,
      format: config.format, sampleRate: sampleRate, gapMs: gapMs,
      totalDurationMs: totalDurationMs, segments: segments, segmentOffsets: offsets,
      combinedSentences: allSentences)

    var txtURL: URL?
    if config.writeTimestampsTxt {
      let u = folder.appendingPathComponent("timestamps.txt")
      try Data(txtText.utf8).write(to: u)
      txtURL = u
    }
    var srtURL: URL?
    if config.writeSRT {
      let u = folder.appendingPathComponent("subtitles.srt")
      try Data(srtText.utf8).write(to: u)
      srtURL = u
    }
    var jsonURL: URL?
    if config.writeJSON {
      let u = folder.appendingPathComponent("timeline.json")
      try Data(jsonText.utf8).write(to: u)
      jsonURL = u
    }
    let scriptURL = folder.appendingPathComponent("script.txt")
    let fullScript = segments.map(\.text).joined(separator: "\n\n")
    try Data(fullScript.utf8).write(to: scriptURL)

    ensureAIGuide(in: config.outputRoot)

    let prompt = buildAIHandoffPrompt(
      projectName: config.projectName, folderPath: folder.path, masterAudioPath: masterURL?.path,
      timestampsTxtPath: txtURL?.path, srtPath: srtURL?.path, jsonPath: jsonURL?.path,
      totalDurationMs: totalDurationMs, combinedSentences: allSentences)

    return ExportBundle(
      folderURL: folder,
      masterAudioURL: masterURL,
      segmentAudioURLs: segURLs,
      timestampsTxtURL: txtURL,
      srtURL: srtURL,
      jsonURL: jsonURL,
      scriptURL: scriptURL,
      totalDurationMs: totalDurationMs,
      combinedSentences: allSentences,
      timestampsText: txtText,
      srtText: srtText,
      jsonText: jsonText,
      aiHandoffPrompt: prompt
    )
  }

  static func aiDirectCallGuide() -> String {
    """
    # EchoCode 本机配音工具 · AI 直接调用指南

    本机已配置好阿里云百炼语音合成（密钥安全存储在 macOS 钥匙串中，无需在聊天里传递 API Key）。
    任何 AI 助手（T3 Code / Codex / Claude / Gemini）都可以直接运行下面这个本机命令，一键生成配音文件与精确到毫秒的时间轴：

    - 工具路径：`\(cliBinaryPath)`
    - 默认输出目录：`\(defaultOutputRoot.path)`

    ## 常用命令

    1. **生成配音 + 自动输出 `timestamps.txt` / `subtitles.srt` / `timeline.json`**
       ```sh
       "\(cliBinaryPath)" synth \\
         --text "大家好，今天我们来聊聊这个功能是怎么实现的。" \\
         --voice longyan_v3.1 \\
         --rate 1.0 \\
         --tone "用清晰自然的普通话讲解科普，重点略微加重。" \\
         --format wav \\
         --name 科普开场
       ```
       - 如果文案较长，建议先写入文件，再用 `--text-file /path/to/script.txt`。
       - 支持参数：
         - `--voice`：音色 ID（默认 `longyan_v3.1` 龙颜，也可用 `yuxiaoyun_v3.1`、`anmingyuan_v3.1`、`longshu_v3.1` 等）
         - `--model`：模型 ID（默认 `qwen-audio-3.1-tts-flash`）
         - `--rate`：语速 `0.5` ~ `2.0`（默认 `1.0`）
         - `--pitch`：音调 `0.5` ~ `2.0`（默认 `1.0`）
         - `--tone`：自然语言语气指令（可不填，默认自然原声）
         - `--format`：`wav`（默认）或 `mp3`
         - `--out`：导出根目录（默认 `\(defaultOutputRoot.path)`）
         - `--name`：项目名称
       - 命令执行成功后会在 stdout 输出 JSON，包含 `audio_path`、`timestamps_txt`、`subtitles_srt`、`timeline_json`、`total_duration_ms` 和逐句时间轴。

    2. **查看内置音色库**
       ```sh
       "\(cliBinaryPath)" voices
       "\(cliBinaryPath)" voices --search 男
       ```

    3. **检查百炼连接是否正常**
       ```sh
       "\(cliBinaryPath)" test
       ```
    """
  }

  static func ensureAIGuide(in outputRoot: URL) {
    let fm = FileManager.default
    try? fm.createDirectory(at: outputRoot, withIntermediateDirectories: true)
    let guideURL = outputRoot.appendingPathComponent("AI调用说明.md")
    try? Data(aiDirectCallGuide().utf8).write(to: guideURL)
  }
}
