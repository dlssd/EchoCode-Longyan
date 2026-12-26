import Foundation

@main
struct EchoVoiceCLI {
  static func main() async {
    let args = Array(CommandLine.arguments.dropFirst())
    guard let cmd = args.first else {
      printUsage()
      exit(0)
    }

    switch cmd {
    case "help", "-h", "--help":
      printUsage()
    case "voices":
      runVoices(Array(args.dropFirst()))
    case "test":
      await runTest(Array(args.dropFirst()))
    case "synth":
      await runSynth(Array(args.dropFirst()))
    default:
      fail("未知子命令：\(cmd)。可用子命令：synth、voices、test、help")
    }
  }

  static func printUsage() {
    print(
      """
      echo-voice — EchoCode 本机百炼配音工具（共用 macOS 钥匙串密钥）

      用法:
        echo-voice synth --text "文案" [选项]
        echo-voice synth --text-file script.txt [选项]
        echo-voice voices [--search 关键词]
        echo-voice test [--model qwen-audio-3.1-tts-flash] [--voice longyan_v3.1]

      synth 选项:
        --text <文本>          直接传入待合成文案
        --text-file <路径>     从 UTF-8 文本文件读取文案
        --voice <音色ID>       默认 longyan_v3.1（龙颜）
        --model <模型ID>       默认 qwen-audio-3.1-tts-flash
        --rate <0.5~2.0>       语速，默认 1.0
        --pitch <0.5~2.0>      音调，默认 1.0
        --tone <语气指令>      自然语言语气/方言描述，可选
        --format <wav|mp3>     音频格式，默认 wav
        --out <输出根目录>      默认 ~/Documents/EchoCode配音
        --name <项目名>        导出目录与音频文件名前缀，默认 配音
      """)
  }

  static func parseFlags(_ args: [String]) -> [String: String] {
    var out: [String: String] = [:]
    var i = 0
    while i < args.count {
      let key = args[i]
      if key.hasPrefix("--") {
        let name = String(key.dropFirst(2))
        if i + 1 < args.count && !args[i + 1].hasPrefix("--") {
          out[name] = args[i + 1]
          i += 2
        } else {
          out[name] = "true"
          i += 1
        }
      } else {
        i += 1
      }
    }
    return out
  }

  static func runVoices(_ args: [String]) {
    let flags = parseFlags(args)
    let search = (flags["search"] ?? "").lowercased()
    var list = VoiceCatalog.builtIn
    if let data = UserDefaults(suiteName: "io.github.dlssd.EchoCode")?.data(forKey: "customVoices"),
      let custom = try? JSONDecoder().decode([VoiceProfile].self, from: data)
    {
      list.append(contentsOf: custom)
    }
    if !search.isEmpty {
      list = list.filter {
        $0.name.lowercased().contains(search) || $0.id.lowercased().contains(search)
          || $0.gender.lowercased().contains(search) || $0.traits.lowercased().contains(search)
          || $0.scenario.lowercased().contains(search) || $0.category.rawValue.contains(search)
      }
    }
    let payload = list.map { v -> [String: Any] in
      [
        "id": v.id, "name": v.name, "gender": v.gender, "category": v.category.rawValue,
        "traits": v.traits, "scenario": v.scenario, "model": v.model,
      ]
    }
    printJSON(["count": payload.count, "voices": payload])
  }

  static func runTest(_ args: [String]) async {
    let flags = parseFlags(args)
    let model = flags["model"] ?? VoiceCatalog.defaultModel
    let voice = flags["voice"] ?? "longyan_v3.1"
    let report = await Longyan.testConnection(model: model, voiceID: voice)
    printJSON([
      "ok": report.ok,
      "title": report.title,
      "detail": report.detail,
      "latency_ms": report.latencyMs,
      "model": report.model,
      "voice": report.voiceID,
    ])
    if !report.ok { exit(1) }
  }

  static func runSynth(_ args: [String]) async {
    let flags = parseFlags(args)
    var text = flags["text"] ?? ""
    if let filePath = flags["text-file"], !filePath.isEmpty {
      do {
        text = try String(contentsOfFile: (filePath as NSString).expandingTildeInPath, encoding: .utf8)
      } catch {
        fail("读取文案文件失败：\(error.localizedDescription)")
      }
    }
    text = text.trimmed
    if text.isEmpty { fail("请通过 --text 或 --text-file 提供待配音文案") }

    let voiceID = flags["voice"] ?? "longyan_v3.1"
    let model = flags["model"] ?? VoiceCatalog.defaultModel
    let rate = Double(flags["rate"] ?? "1.0") ?? 1.0
    let pitch = Double(flags["pitch"] ?? "1.0") ?? 1.0
    let tone = flags["tone"] ?? ""
    let format = AudioFormat(rawValue: (flags["format"] ?? "wav").lowercased()) ?? .wav
    let name = flags["name"] ?? String(text.prefix(12))
    let outDir: URL = {
      if let custom = flags["out"], !custom.isEmpty {
        return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath)
      }
      return TimelineExporter.defaultOutputRoot
    }()

    var options = SynthOptions()
    options.model = model
    options.voiceID = voiceID
    options.format = format
    options.rate = rate
    options.pitch = pitch
    options.instruction = tone
    options.wordTimestampEnabled = true
    options.sanitize = false

    do {
      let res = try await Longyan.synthesize(text, options: options)
      let voiceName = VoiceCatalog.builtIn.first(where: { $0.id == voiceID })?.name ?? voiceID
      let seg = ExportSegmentInput(
        index: 0, note: "", text: text, voiceID: voiceID, voiceName: voiceName, model: model,
        rate: options.clampedRate, pitch: options.clampedPitch, instruction: tone,
        targetDurationSeconds: nil, result: res)
      let config = ExportConfig(
        outputRoot: outDir, projectName: name, format: format, mode: .merged, gapSeconds: 0)
      let bundle = try TimelineExporter.export(segments: [seg], config: config)

      var output: [String: Any] = [
        "ok": true,
        "folder": bundle.folderURL.path,
        "format": format.rawValue,
        "total_duration_ms": bundle.totalDurationMs,
        "total_duration_clock": TimelineExporter.formatClock(bundle.totalDurationMs),
        "voice": voiceID,
        "model": model,
        "total_tokens": res.totalTokens,
        "sentence_count": bundle.combinedSentences.count,
      ]
      if let a = bundle.masterAudioURL { output["audio_path"] = a.path }
      if let t = bundle.timestampsTxtURL { output["timestamps_txt"] = t.path }
      if let s = bundle.srtURL { output["subtitles_srt"] = s.path }
      if let j = bundle.jsonURL { output["timeline_json"] = j.path }
      printJSON(output)
    } catch {
      let ns = error as NSError
      if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorUserAuthenticationRequired {
        fail("尚未开启免密凭据或钥匙串未授权：请打开 EchoCode →「API 与设置」点击「开启 AI 免密调用」（仅需操作一次），之后 T3 Code / AI 调用不再弹 Mac 开机密码。")
      }
      fail(error.localizedDescription)
    }
  }

  static func printJSON(_ obj: [String: Any]) {
    if let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
      let str = String(data: data, encoding: .utf8)
    {
      print(str)
    }
  }

  static func fail(_ message: String) -> Never {
    let payload: [String: Any] = ["ok": false, "error": message]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]),
      let str = String(data: data, encoding: .utf8)
    {
      FileHandle.standardError.write(Data((str + "\n").utf8))
    }
    exit(1)
  }
}
