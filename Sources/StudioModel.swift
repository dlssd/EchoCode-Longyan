import AppKit
import AVFoundation
import Foundation
import SwiftUI

struct ScriptBlock: Identifiable, Codable, Equatable {
  var id: UUID = UUID()
  var note: String = ""
  var text: String = ""
  var voiceID: String = "longyan_v3.1"
  var tonePreset: TonePreset = .science
  var customInstruction: String = ""
  var rate: Double = 1.0
  var pitch: Double = 1.0
  var targetSecondsText: String = ""

  var effectiveInstruction: String {
    switch tonePreset {
    case .custom:
      return VoiceCatalog.clampInstruction(customInstruction)
    default:
      return tonePreset.instruction
    }
  }

  var targetSeconds: Double? {
    let cleaned = targetSecondsText.trimmed
    guard !cleaned.isEmpty, let v = Double(cleaned), v > 0 else { return nil }
    return v
  }

  /// Fingerprint used to detect whether text/voice/tone/rate/pitch changed since last synthesis.
  func synthFingerprint(model: String, format: AudioFormat) -> String {
    "\(model)|\(format.rawValue)|\(voiceID)|\(tonePreset.rawValue)|\(effectiveInstruction)|\(String(format: "%.2f", rate))|\(String(format: "%.2f", pitch))|\(text.trimmed)"
  }
}

struct PersistedStudioState: Codable {
  var projectName: String
  var model: String
  var format: AudioFormat
  var exportMode: ExportMode
  var gapSeconds: Double
  var writeTimestampsTxt: Bool
  var writeSRT: Bool
  var writeJSON: Bool
  var outputRootPath: String
  var defaultVoiceID: String
  var blocks: [ScriptBlock]
}

@MainActor
final class StudioPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
  @Published var isPlaying = false
  @Published var isPaused = false
  @Published var currentMs = 0
  @Published var durationMs = 0
  @Published var activeLabel = ""
  @Published var playingSampleVoiceID: String?
  @Published var loadingSampleVoiceID: String?

  private var player: AVAudioPlayer?
  private var timer: Timer?
  private var stopAtMs: Int?
  private var sampleTask: Task<Void, Never>?
  private var sampleCache: [String: Data] = [:]

  func stop() {
    sampleTask?.cancel()
    sampleTask = nil
    timer?.invalidate()
    timer = nil
    player?.stop()
    player = nil
    isPlaying = false
    isPaused = false
    currentMs = 0
    stopAtMs = nil
    playingSampleVoiceID = nil
    loadingSampleVoiceID = nil
  }

  func play(data: Data, label: String, startMs: Int = 0, endMs: Int? = nil) {
    stop()
    do {
      let p = try AVAudioPlayer(data: data)
      p.delegate = self
      p.prepareToPlay()
      let total = Int((p.duration * 1000).rounded())
      durationMs = total
      let clampedStart = max(0, min(startMs, max(0, total - 50)))
      p.currentTime = Double(clampedStart) / 1000.0
      stopAtMs = endMs
      activeLabel = label
      player = p
      guard p.play() else {
        stop()
        return
      }
      isPlaying = true
      isPaused = false
      currentMs = clampedStart
      startTimer()
    } catch {
      stop()
    }
  }

  func togglePause() {
    guard let p = player else { return }
    if isPaused {
      p.play()
      isPaused = false
      startTimer()
    } else {
      p.pause()
      isPaused = true
      timer?.invalidate()
      timer = nil
    }
  }

  func seek(toMs ms: Int) {
    guard let p = player else { return }
    let clamped = max(0, min(ms, durationMs))
    p.currentTime = Double(clamped) / 1000.0
    currentMs = clamped
    stopAtMs = nil
  }

  func playOfficialSample(voice: VoiceProfile, onError: @escaping (String) -> Void) {
    if playingSampleVoiceID == voice.id || loadingSampleVoiceID == voice.id {
      stop()
      return
    }
    stop()
    guard let url = URL(string: voice.sampleURL), !voice.sampleURL.isEmpty else {
      onError("该自定义音色没有官方样音，请点击「试读台词」通过 API 试听")
      return
    }
    if let cached = sampleCache[voice.id] {
      playingSampleVoiceID = voice.id
      play(data: cached, label: "官方样音 · \(voice.name)")
      playingSampleVoiceID = voice.id
      return
    }
    loadingSampleVoiceID = voice.id
    sampleTask = Task {
      do {
        let (data, resp) = try await URLSession.shared.data(from: url)
        try Task.checkCancellation()
        guard (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 128 else {
          throw URLError(.badServerResponse)
        }
        sampleCache[voice.id] = data
        loadingSampleVoiceID = nil
        play(data: data, label: "官方样音 · \(voice.name)")
        playingSampleVoiceID = voice.id
      } catch {
        guard !Task.isCancelled else { return }
        loadingSampleVoiceID = nil
        onError("官方样音加载失败（可点击「试读台词」直接用 API 试听）")
      }
    }
  }

  private func startTimer() {
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
      Task { @MainActor [weak self] in
        guard let self, let p = self.player, self.isPlaying, !self.isPaused else { return }
        let nowMs = Int((p.currentTime * 1000).rounded())
        self.currentMs = nowMs
        if let end = self.stopAtMs, nowMs >= end {
          self.stop()
        }
      }
    }
  }

  nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    let id = ObjectIdentifier(player)
    Task { @MainActor in
      if let p = self.player, ObjectIdentifier(p) == id {
        self.timer?.invalidate()
        self.timer = nil
        self.isPlaying = false
        self.isPaused = false
        self.currentMs = 0
        self.playingSampleVoiceID = nil
        self.stopAtMs = nil
      }
    }
  }
}

enum StudioTab: String, CaseIterable, Identifiable {
  case studio = "配音工作台"
  case audition = "音色库与试音"
  case settings = "API 与设置"
  var id: String { rawValue }
  var icon: String {
    switch self {
    case .studio: return "waveform.badge.mic"
    case .audition: return "music.mic"
    case .settings: return "slider.horizontal.3"
    }
  }
}

enum TimelinePreviewTab: String, CaseIterable, Identifiable {
  case sentences = "逐句时间轴"
  case txt = "TXT"
  case srt = "SRT"
  case json = "JSON"
  var id: String { rawValue }
}

@MainActor
final class StudioModel: ObservableObject {
  let player = StudioPlayer()

  @Published var tab: StudioTab = .studio
  @Published var projectName: String = "科普视频配音" { didSet { scheduleSave() } }
  @Published var model: String = VoiceCatalog.defaultModel { didSet { scheduleSave() } }
  @Published var format: AudioFormat = .wav { didSet { scheduleSave() } }
  @Published var exportMode: ExportMode = .merged { didSet { scheduleSave() } }
  @Published var gapSeconds: Double = 0.25 { didSet { scheduleSave(); rebuildPreview() } }
  @Published var writeTimestampsTxt: Bool = true { didSet { scheduleSave() } }
  @Published var writeSRT: Bool = true { didSet { scheduleSave() } }
  @Published var writeJSON: Bool = true { didSet { scheduleSave() } }
  @Published var outputRootPath: String = TimelineExporter.defaultOutputRoot.path {
    didSet { scheduleSave() }
  }
  @Published var defaultVoiceID: String = "longyan_v3.1" { didSet { scheduleSave() } }

  @Published var blocks: [ScriptBlock] = [ScriptBlock()] { didSet { scheduleSave() } }
  @Published var blockResults: [UUID: SynthResult] = [:]
  @Published var blockFingerprints: [UUID: String] = [:]
  @Published var synthesizingBlockIDs: Set<UUID> = []
  @Published var isSynthesizingAll = false

  // Combined preview for player & timeline inspector
  @Published var masterAudioData: Data?
  @Published var combinedDurationMs: Int = 0
  @Published var combinedSentences: [SentenceCue] = []
  @Published var previewTxt: String = ""
  @Published var previewSRT: String = ""
  @Published var previewJSON: String = ""
  @Published var totalTokensUsed: Int = 0
  @Published var lastExport: ExportBundle?

  // Audition state
  @Published var customVoices: [VoiceProfile] = []
  @Published var favoriteVoiceIDs: Set<String> = ["longyan_v3.1", "yuxiaoyun_v3.1", "anmingyuan_v3.1", "longshu_v3.1"]
  @Published var auditionCategory: VoiceCategory = .featured
  @Published var auditionSearch: String = ""
  @Published var auditionSelectedVoiceID: String = "longyan_v3.1"
  @Published var auditionText: String =
    "大家好，欢迎来到今天的科普时间。这句试音台词用来听音色质感、语速和自然停顿的效果。"
  @Published var auditionTone: TonePreset = .science
  @Published var auditionCustomInstruction: String = ""
  @Published var auditionRate: Double = 1.0
  @Published var auditionPitch: Double = 1.0
  @Published var isAuditionSynthesizing = false

  // Credentials & Diagnostics
  @Published var workspaceID: String = ""
  @Published var apiKeyInput: String = ""
  @Published var hasSavedCredentials: Bool = false
  @Published var allowLocalNoPrompt: Bool = true
  @Published var hasLocalNoPromptFile: Bool = false
  @Published var isTestingConnection: Bool = false
  @Published var connectionReport: ConnectionReport?

  // Toast / status feedback
  @Published var notice: String = ""
  @Published var errorBanner: String = ""

  private var noticeTask: Task<Void, Never>?
  private var saveTask: Task<Void, Never>?

  private static var stateURL: URL {
    Longyan.home.appendingPathComponent("studio-state.json")
  }

  static let sampleScript = """
    你有没有发现，做科普视频最头疼的往往不是写稿，而是配音和画面总是差那么半秒？
    今天我们用升级后的 EchoCode 配音台，把整段文案一次连贯合成，语气自然不断层，同时自动输出精确到百分之一秒的逐句时间轴和字幕文件。
    不管你是直接拖进剪映，还是交给 AI 帮你剪辑对齐，都省心很多。
    """

  init() {
    loadPreferences()
    loadState()
    refreshCredentialStatus()
    TimelineExporter.ensureAIGuide(in: outputRootURL)
  }

  var outputRootURL: URL {
    URL(fileURLWithPath: (outputRootPath as NSString).expandingTildeInPath)
  }

  var allVoices: [VoiceProfile] {
    VoiceCatalog.builtIn + customVoices
  }

  func voice(for id: String) -> VoiceProfile {
    allVoices.first(where: { $0.id == id })
      ?? VoiceProfile(
        id: id, name: id, model: model, gender: "未知", category: .custom,
        traits: "自定义音色", scenario: "自定义", sampleURL: "", isCustom: true)
  }

  var filteredAuditionVoices: [VoiceProfile] {
    let q = auditionSearch.trimmed.lowercased()
    return allVoices.filter { v in
      let catMatch: Bool
      switch auditionCategory {
      case .all: catMatch = true
      case .favorites: catMatch = favoriteVoiceIDs.contains(v.id)
      case .custom: catMatch = v.isCustom
      default: catMatch = v.category == auditionCategory
      }
      guard catMatch else { return false }
      if q.isEmpty { return true }
      return v.name.lowercased().contains(q) || v.id.lowercased().contains(q)
        || v.traits.lowercased().contains(q) || v.scenario.lowercased().contains(q)
        || v.gender.lowercased().contains(q) || v.category.rawValue.contains(q)
    }
  }

  func isBlockDirty(_ block: ScriptBlock) -> Bool {
    guard blockResults[block.id] != nil else { return true }
    return blockFingerprints[block.id] != block.synthFingerprint(model: model, format: format)
  }

  var hasSynthesizedAudio: Bool {
    masterAudioData != nil && !combinedSentences.isEmpty
  }

  // MARK: - Credentials & Diagnostics

  func refreshCredentialStatus() {
    hasLocalNoPromptFile = Longyan.hasLocalNoPromptFile
    if let local = Longyan.loadFromLocalNoPromptFile() {
      workspaceID = local.workspace
      hasSavedCredentials = true
      allowLocalNoPrompt = true
      return
    }
    if let creds = try? Longyan.loadCredentials() {
      workspaceID = creds.workspace
      hasSavedCredentials = true
    } else {
      workspaceID = UserDefaults.standard.string(forKey: "workspace") ?? ""
      hasSavedCredentials = false
    }
  }

  func saveCredentials() {
    let ws = workspaceID.trimmed
    let keyToSave: String
    if !apiKeyInput.trimmed.isEmpty {
      keyToSave = apiKeyInput.trimmed
    } else if let existing = try? Longyan.loadCredentials() {
      keyToSave = existing.key
    } else {
      errorBanner = "请先填写百炼 API Key（以 sk- 开头）"
      return
    }
    if Longyan.save(keyToSave, workspace: ws, allowLocalNoPrompt: allowLocalNoPrompt) {
      if !allowLocalNoPrompt { Longyan.removeLocalNoPromptFile() }
      apiKeyInput = ""
      hasSavedCredentials = true
      hasLocalNoPromptFile = Longyan.hasLocalNoPromptFile
      errorBanner = ""
      flash(
        hasLocalNoPromptFile
          ? "密钥已保存，且已开启本机 AI 免弹窗调用（不再弹开机密码）"
          : "百炼密钥已安全存入钥匙串（与 T3 Code 共用）")
    } else {
      errorBanner = "保存失败：请检查北京业务空间 ID 格式与 API Key（需以 sk- 开头）"
    }
  }

  func enableLocalNoPromptNow() {
    errorBanner = ""
    do {
      try Longyan.enableLocalNoPromptFromKeychain()
      hasLocalNoPromptFile = Longyan.hasLocalNoPromptFile
      hasSavedCredentials = true
      allowLocalNoPrompt = true
      flash("已开启 AI 免密调用！以后 T3 Code 调用配音不再弹开机密码")
    } catch {
      errorBanner = "无法从钥匙串同步：请先确认已保存百炼 API Key，或在上方重新粘贴一次密钥后点「保存到钥匙串」"
    }
  }

  func disableLocalNoPromptNow() {
    Longyan.removeLocalNoPromptFile()
    hasLocalNoPromptFile = false
    allowLocalNoPrompt = false
    flash("已移除本机免密文件，切回仅钥匙串验证模式")
  }

  func runConnectionTest() {
    isTestingConnection = true
    errorBanner = ""
    let testModel = model
    let testVoice = defaultVoiceID
    Task {
      let report = await Longyan.testConnection(model: testModel, voiceID: testVoice)
      connectionReport = report
      isTestingConnection = false
      if report.ok {
        flash("百炼连接正常 · \(report.latencyMs)ms")
      }
    }
  }

  // MARK: - Script Blocks Management

  func addBlock() {
    let lastVoice = blocks.last?.voiceID ?? defaultVoiceID
    let lastTone = blocks.last?.tonePreset ?? .science
    let lastRate = blocks.last?.rate ?? 1.0
    blocks.append(
      ScriptBlock(voiceID: lastVoice, tonePreset: lastTone, rate: lastRate))
  }

  func removeBlock(_ id: UUID) {
    guard blocks.count > 1 else {
      blocks[0].text = ""
      blockResults.removeAll()
      blockFingerprints.removeAll()
      rebuildPreview()
      return
    }
    blocks.removeAll { $0.id == id }
    blockResults.removeValue(forKey: id)
    blockFingerprints.removeValue(forKey: id)
    rebuildPreview()
  }

  func splitFirstBlockByBlankLines() {
    guard blocks.count == 1 else { return }
    let src = blocks[0]
    let pieces = src.text
      .replacingOccurrences(of: "\r\n", with: "\n")
      .components(separatedBy: "\n\n")
      .map(\.trimmed)
      .filter { !$0.isEmpty }
    guard pieces.count > 1 else {
      flash("请先用空行隔开不同段落，再点拆段")
      return
    }
    blocks = pieces.enumerated().map { idx, piece in
      ScriptBlock(
        note: "段落 \(idx + 1)",
        text: piece,
        voiceID: src.voiceID,
        tonePreset: src.tonePreset,
        customInstruction: src.customInstruction,
        rate: src.rate,
        pitch: src.pitch)
    }
    blockResults.removeAll()
    blockFingerprints.removeAll()
    rebuildPreview()
    flash("已按空行拆为 \(pieces.count) 个段落，可分别调音色与语速")
  }

  func mergeBlocksIntoSingle() {
    guard blocks.count > 1 else { return }
    let first = blocks[0]
    let joined = blocks.map { $0.text.trimmed }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    blocks = [
      ScriptBlock(
        text: joined,
        voiceID: first.voiceID,
        tonePreset: first.tonePreset,
        customInstruction: first.customInstruction,
        rate: first.rate,
        pitch: first.pitch)
    ]
    blockResults.removeAll()
    blockFingerprints.removeAll()
    rebuildPreview()
    flash("已合并为整段自然合成模式")
  }

  func loadSampleScript() {
    blocks = [
      ScriptBlock(
        text: Self.sampleScript,
        voiceID: defaultVoiceID,
        tonePreset: .science,
        rate: 1.0,
        pitch: 1.0)
    ]
    blockResults.removeAll()
    blockFingerprints.removeAll()
    rebuildPreview()
    flash("已填入科普示例文案，点「合成配音」即可体验")
  }

  func applyVoiceToStudio(_ voiceID: String) {
    defaultVoiceID = voiceID
    if blocks.count == 1 {
      blocks[0].voiceID = voiceID
    } else if !blocks.isEmpty {
      blocks[blocks.count - 1].voiceID = voiceID
    }
    let name = voice(for: voiceID).name
    flash("已选用「\(name)」作为配音音色")
  }

  func applyVoiceToAllBlocks(_ voiceID: String) {
    defaultVoiceID = voiceID
    for i in blocks.indices {
      blocks[i].voiceID = voiceID
    }
    flash("全部段落已切换为「\(voice(for: voiceID).name)」")
  }

  // MARK: - Synthesis

  func synthesizeBlock(_ blockID: UUID, autoPlay: Bool = false) {
    guard let block = blocks.first(where: { $0.id == blockID }) else { return }
    guard !block.text.trimmed.isEmpty else {
      errorBanner = "请先输入配音文案"
      return
    }
    errorBanner = ""
    synthesizingBlockIDs.insert(blockID)
    let currentModel = model
    let currentFormat = format
    let fp = block.synthFingerprint(model: currentModel, format: currentFormat)
    var opts = SynthOptions()
    opts.model = currentModel
    opts.voiceID = block.voiceID
    opts.format = currentFormat
    opts.rate = block.rate
    opts.pitch = block.pitch
    opts.instruction = block.effectiveInstruction
    opts.wordTimestampEnabled = true
    opts.sanitize = false

    Task {
      do {
        let res = try await Longyan.synthesize(block.text, options: opts)
        blockResults[blockID] = res
        blockFingerprints[blockID] = fp
        synthesizingBlockIDs.remove(blockID)
        rebuildPreview()
        flash("合成完成 · \(TimelineExporter.formatSeconds(res.durationMs)) · \(res.sentences.count) 句时间轴")
        if autoPlay {
          player.play(data: res.audioData, label: voice(for: block.voiceID).name)
        }
      } catch {
        synthesizingBlockIDs.remove(blockID)
        handleError(error)
      }
    }
  }

  func synthesizeAll(thenExport: Bool = false, autoPlay: Bool = false) {
    let validBlocks = blocks.filter { !$0.text.trimmed.isEmpty }
    guard !validBlocks.isEmpty else {
      errorBanner = "请先输入需要配音的文案"
      return
    }
    errorBanner = ""
    isSynthesizingAll = true
    let currentModel = model
    let currentFormat = format

    Task {
      do {
        for block in validBlocks {
          let fp = block.synthFingerprint(model: currentModel, format: currentFormat)
          if blockResults[block.id] != nil && blockFingerprints[block.id] == fp {
            continue
          }
          synthesizingBlockIDs.insert(block.id)
          var opts = SynthOptions()
          opts.model = currentModel
          opts.voiceID = block.voiceID
          opts.format = currentFormat
          opts.rate = block.rate
          opts.pitch = block.pitch
          opts.instruction = block.effectiveInstruction
          opts.wordTimestampEnabled = true
          opts.sanitize = false

          let res = try await Longyan.synthesize(block.text, options: opts)
          blockResults[block.id] = res
          blockFingerprints[block.id] = fp
          synthesizingBlockIDs.remove(block.id)
          rebuildPreview()
        }
        isSynthesizingAll = false
        rebuildPreview()
        if thenExport {
          performExportNow()
        } else {
          flash("合成完成 · 总时长 \(TimelineExporter.formatSeconds(combinedDurationMs))")
          if autoPlay, let audio = masterAudioData {
            player.play(data: audio, label: projectName)
          }
        }
      } catch {
        isSynthesizingAll = false
        synthesizingBlockIDs.removeAll()
        handleError(error)
      }
    }
  }

  func rebuildPreview() {
    let segs = currentExportSegments()
    guard !segs.isEmpty else {
      masterAudioData = nil
      combinedDurationMs = 0
      combinedSentences = []
      previewTxt = ""
      previewSRT = ""
      previewJSON = ""
      totalTokensUsed = 0
      return
    }
    let preview = TimelineExporter.buildPreview(
      projectName: projectName, segments: segs, format: format, gapSeconds: gapSeconds)
    combinedDurationMs = preview.totalMs
    combinedSentences = preview.sentences
    previewTxt = preview.txt
    previewSRT = preview.srt
    previewJSON = preview.json
    totalTokensUsed = segs.reduce(0) { $0 + $1.result.totalTokens }

    if segs.count == 1 {
      masterAudioData = segs[0].result.audioData
    } else if format == .wav {
      let gapMs = Int((max(0, gapSeconds) * 1000).rounded())
      masterAudioData = try? Longyan.concatenateWav(segs.map(\.result.audioData), gapMs: gapMs)
    } else {
      var combined = Data()
      for s in segs { combined.append(Longyan.stripID3Tag(s.result.audioData)) }
      masterAudioData = combined
    }
  }

  private func currentExportSegments() -> [ExportSegmentInput] {
    var out: [ExportSegmentInput] = []
    for (idx, block) in blocks.enumerated() {
      guard !block.text.trimmed.isEmpty, let res = blockResults[block.id] else { continue }
      out.append(
        ExportSegmentInput(
          index: idx,
          note: block.note,
          text: block.text.trimmed,
          voiceID: block.voiceID,
          voiceName: voice(for: block.voiceID).name,
          model: res.model,
          rate: res.rate,
          pitch: res.pitch,
          instruction: res.instruction,
          targetDurationSeconds: block.targetSeconds,
          result: res))
    }
    return out
  }

  func exportAudioAndTimeline() {
    let validBlocks = blocks.filter { !$0.text.trimmed.isEmpty }
    guard !validBlocks.isEmpty else {
      errorBanner = "请先输入配音文案"
      return
    }
    let needsSynth = validBlocks.contains { isBlockDirty($0) }
    if needsSynth {
      synthesizeAll(thenExport: true)
    } else {
      performExportNow()
    }
  }

  private func performExportNow() {
    let segs = currentExportSegments()
    guard !segs.isEmpty else {
      errorBanner = "暂无可导出的音频，请先合成"
      return
    }
    let cfg = ExportConfig(
      outputRoot: outputRootURL,
      projectName: projectName.trimmed.isEmpty ? "配音" : projectName.trimmed,
      format: format,
      mode: blocks.count > 1 ? exportMode : .merged,
      gapSeconds: gapSeconds,
      writeTimestampsTxt: writeTimestampsTxt,
      writeSRT: writeSRT,
      writeJSON: writeJSON)
    do {
      let bundle = try TimelineExporter.export(segments: segs, config: cfg)
      lastExport = bundle
      errorBanner = ""
      flash("已导出到：\(bundle.folderURL.lastPathComponent)")
    } catch {
      handleError(error)
    }
  }

  func playMasterOrBlock(startMs: Int = 0, endMs: Int? = nil) {
    guard let data = masterAudioData else {
      synthesizeAll(autoPlay: true)
      return
    }
    player.play(data: data, label: projectName, startMs: startMs, endMs: endMs)
  }

  // MARK: - Audition

  func auditionCustomText(voiceID: String) {
    let text = auditionText.trimmed
    guard !text.isEmpty else {
      errorBanner = "请先输入试音台词"
      return
    }
    auditionSelectedVoiceID = voiceID
    errorBanner = ""
    isAuditionSynthesizing = true
    let instr =
      auditionTone == .custom
      ? VoiceCatalog.clampInstruction(auditionCustomInstruction) : auditionTone.instruction
    var opts = SynthOptions()
    opts.model = voice(for: voiceID).model
    opts.voiceID = voiceID
    opts.format = .wav
    opts.rate = auditionRate
    opts.pitch = auditionPitch
    opts.instruction = instr
    opts.wordTimestampEnabled = false
    opts.sanitize = false

    Task {
      do {
        let res = try await Longyan.synthesize(text, options: opts)
        isAuditionSynthesizing = false
        player.play(data: res.audioData, label: "实时试音 · \(voice(for: voiceID).name)")
        flash("试音完成 · \(voice(for: voiceID).name) · \(TimelineExporter.formatSeconds(res.durationMs))")
      } catch {
        isAuditionSynthesizing = false
        handleError(error)
      }
    }
  }

  func toggleFavorite(_ voiceID: String) {
    if favoriteVoiceIDs.contains(voiceID) {
      favoriteVoiceIDs.remove(voiceID)
    } else {
      favoriteVoiceIDs.insert(voiceID)
    }
    savePreferences()
  }

  func addCustomVoice(name: String, id: String, model: String, gender: String, traits: String) {
    let cleanID = id.trimmed
    let cleanName = name.trimmed.isEmpty ? cleanID : name.trimmed
    guard !cleanID.isEmpty else { return }
    let profile = VoiceProfile(
      id: cleanID, name: cleanName,
      model: model.trimmed.isEmpty ? VoiceCatalog.defaultModel : model.trimmed,
      gender: gender.trimmed.isEmpty ? "女" : gender.trimmed,
      category: .custom,
      traits: traits.trimmed.isEmpty ? "自定义音色" : traits.trimmed,
      scenario: "自定义扩展",
      sampleURL: "",
      isCustom: true)
    customVoices.removeAll { $0.id == cleanID }
    customVoices.insert(profile, at: 0)
    favoriteVoiceIDs.insert(cleanID)
    savePreferences()
    flash("已添加自定义音色「\(cleanName)」")
  }

  func removeCustomVoice(_ id: String) {
    customVoices.removeAll { $0.id == id }
    savePreferences()
  }

  // MARK: - Helpers & Clipboard / Finder

  func chooseOutputFolder() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.prompt = "选择配音导出目录"
    panel.directoryURL = outputRootURL
    if panel.runModal() == .OK, let url = panel.url {
      outputRootPath = url.path
      TimelineExporter.ensureAIGuide(in: url)
      flash("导出目录已更新为：\(url.path)")
    }
  }

  func openOutputFolder() {
    let target = lastExport?.folderURL ?? outputRootURL
    try? FileManager.default.createDirectory(at: outputRootURL, withIntermediateDirectories: true)
    NSWorkspace.shared.open(target)
  }

  func copyForAI() {
    let text: String
    if let bundle = lastExport {
      text = bundle.aiHandoffPrompt
    } else {
      text = TimelineExporter.buildAIHandoffPrompt(
        projectName: projectName, folderPath: nil, masterAudioPath: nil,
        timestampsTxtPath: nil, srtPath: nil, jsonPath: nil,
        totalDurationMs: combinedDurationMs, combinedSentences: combinedSentences)
    }
    copyText(text, feedback: "已复制时间轴与文件路径，直接粘贴发给 AI 即可")
  }

  func copyAICallGuide() {
    TimelineExporter.ensureAIGuide(in: outputRootURL)
    copyText(
      TimelineExporter.aiDirectCallGuide(),
      feedback: "已复制 AI 直接调用指南，粘贴给任意 AI 即可自动调百炼配音")
  }

  func copyText(_ text: String, feedback: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    flash(feedback)
  }

  func flash(_ message: String) {
    noticeTask?.cancel()
    notice = message
    noticeTask = Task {
      try? await Task.sleep(nanoseconds: 4_000_000_000)
      if !Task.isCancelled { notice = "" }
    }
  }

  private func handleError(_ error: Error) {
    let ns = error as NSError
    if ns.code == NSURLErrorCancelled { return }
    if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorUserAuthenticationRequired {
      errorBanner = "还没有配置百炼 API Key，请前往「API 与设置」填写保存。"
      return
    }
    errorBanner = error.localizedDescription
  }

  // MARK: - Persistence

  private func savePreferences() {
    let ud = UserDefaults.standard
    if let data = try? JSONEncoder().encode(customVoices) {
      ud.set(data, forKey: "customVoices")
    }
    ud.set(Array(favoriteVoiceIDs), forKey: "favoriteVoiceIDs")
  }

  private func loadPreferences() {
    let ud = UserDefaults.standard
    if let data = ud.data(forKey: "customVoices"),
      let saved = try? JSONDecoder().decode([VoiceProfile].self, from: data)
    {
      customVoices = saved
    }
    if let favs = ud.stringArray(forKey: "favoriteVoiceIDs"), !favs.isEmpty {
      favoriteVoiceIDs = Set(favs)
    }
  }

  private func scheduleSave() {
    saveTask?.cancel()
    saveTask = Task {
      try? await Task.sleep(nanoseconds: 400_000_000)
      guard !Task.isCancelled else { return }
      persistStateNow()
    }
  }

  private func persistStateNow() {
    let snapshot = PersistedStudioState(
      projectName: projectName, model: model, format: format, exportMode: exportMode,
      gapSeconds: gapSeconds, writeTimestampsTxt: writeTimestampsTxt, writeSRT: writeSRT,
      writeJSON: writeJSON, outputRootPath: outputRootPath, defaultVoiceID: defaultVoiceID,
      blocks: blocks)
    try? FileManager.default.createDirectory(at: Longyan.home, withIntermediateDirectories: true)
    if let data = try? JSONEncoder().encode(snapshot) {
      try? data.write(to: Self.stateURL)
    }
  }

  private func loadState() {
    guard let data = try? Data(contentsOf: Self.stateURL),
      let saved = try? JSONDecoder().decode(PersistedStudioState.self, from: data)
    else { return }
    projectName = saved.projectName
    model = saved.model
    format = saved.format
    exportMode = saved.exportMode
    gapSeconds = saved.gapSeconds
    writeTimestampsTxt = saved.writeTimestampsTxt
    writeSRT = saved.writeSRT
    writeJSON = saved.writeJSON
    if !saved.outputRootPath.trimmed.isEmpty { outputRootPath = saved.outputRootPath }
    if !saved.defaultVoiceID.trimmed.isEmpty { defaultVoiceID = saved.defaultVoiceID }
    if !saved.blocks.isEmpty { blocks = saved.blocks }
  }
}
