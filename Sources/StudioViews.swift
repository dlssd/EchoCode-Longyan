import AppKit
import SwiftUI

extension Color {
  static let ink = Color(red: 0.08, green: 0.12, blue: 0.18)
  static let dim = Color(red: 0.36, green: 0.42, blue: 0.50)
  static let tealAccent = Color(red: 0.00, green: 0.44, blue: 0.38)
  static let mintSoft = Color(red: 0.88, green: 0.96, blue: 0.94)
  static let paper = Color(red: 0.968, green: 0.976, blue: 0.982)
  static let rail = Color(red: 0.068, green: 0.107, blue: 0.155)
  static let warnBg = Color(red: 1.0, green: 0.96, blue: 0.90)
  static let errBg = Color(red: 0.99, green: 0.93, blue: 0.93)
}

struct RootStudioView: View {
  @ObservedObject var studio: StudioModel

  var body: some View {
    HStack(spacing: 0) {
      sidebar
      VStack(spacing: 0) {
        if !studio.errorBanner.isEmpty {
          errorBar
        }
        Group {
          switch studio.tab {
          case .studio:
            StudioWorkspaceView(studio: studio, player: studio.player)
          case .audition:
            AuditionCenterView(studio: studio, player: studio.player)
          case .settings:
            SettingsCenterView(studio: studio)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .background(Color.paper)
    }
    .frame(minWidth: 1020, minHeight: 680)
    .environment(\.colorScheme, .light)
    .tint(Color.tealAccent)
  }

  private var errorBar: some View {
    HStack(spacing: 10) {
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(Color(red: 0.78, green: 0.2, blue: 0.18))
      Text(studio.errorBanner)
        .font(.system(size: 13))
        .foregroundStyle(Color.ink)
        .textSelection(.enabled)
        .lineLimit(3)
      Spacer()
      Button("去设置检查") { studio.tab = .settings }
        .buttonStyle(.bordered)
        .controlSize(.small)
      Button {
        studio.errorBanner = ""
      } label: {
        Image(systemName: "xmark")
          .foregroundStyle(Color.dim)
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 10)
    .background(Color.errBg)
    .overlay(alignment: .bottom) { Divider() }
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 10) {
        Image(systemName: "waveform")
          .font(.system(size: 18, weight: .semibold))
          .foregroundStyle(Color.rail)
          .frame(width: 34, height: 34)
          .background(Color.mint, in: RoundedRectangle(cornerRadius: 10))
        VStack(alignment: .leading, spacing: 1) {
          Text("EchoCode")
            .font(.system(size: 18, weight: .bold, design: .rounded))
          Text("百炼配音工作台")
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.65))
        }
      }
      .padding(.top, 34)
      .padding(.horizontal, 16)

      HStack(spacing: 7) {
        Circle()
          .fill(studio.hasSavedCredentials ? Color.mint : Color.orange)
          .frame(width: 7, height: 7)
        Text(studio.hasSavedCredentials ? "已连百炼钥匙串" : "待配置 API Key")
          .font(.system(size: 11.5))
          .foregroundStyle(.white.opacity(0.8))
      }
      .padding(.horizontal, 17)

      Rectangle().fill(.white.opacity(0.1)).frame(height: 1)

      VStack(spacing: 4) {
        ForEach(StudioTab.allCases) { item in
          Button {
            studio.tab = item
          } label: {
            HStack(spacing: 10) {
              Image(systemName: item.icon)
                .frame(width: 18)
              Text(item.rawValue)
                .font(.system(size: 13.5, weight: studio.tab == item ? .semibold : .regular))
              Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
              studio.tab == item ? Color.white.opacity(0.16) : Color.clear,
              in: RoundedRectangle(cornerRadius: 10)
            )
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 10)

      Spacer()

      Rectangle().fill(.white.opacity(0.1)).frame(height: 1)

      VStack(alignment: .leading, spacing: 11) {
        Text("快捷直达")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(.white.opacity(0.5))

        Link(
          destination: URL(
            string: "https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota")!
        ) {
          Label("百炼免费额度 ↗", systemImage: "safari")
            .font(.system(size: 12.5))
            .foregroundStyle(.white.opacity(0.88))
        }

        Link(
          destination: URL(
            string: "https://bailian.console.aliyun.com/cn-beijing/model/settings/api-key")!
        ) {
          Label("API Key 管理 ↗", systemImage: "key")
            .font(.system(size: 12.5))
            .foregroundStyle(.white.opacity(0.88))
        }

        Button {
          studio.openOutputFolder()
        } label: {
          Label("打开导出目录", systemImage: "folder")
            .font(.system(size: 12.5))
        }
        .buttonStyle(.plain)

        Button {
          studio.copyAICallGuide()
        } label: {
          Label("复制 AI 调用说明", systemImage: "sparkles")
            .font(.system(size: 12.5))
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 16)
      .padding(.bottom, 20)
    }
    .frame(width: 194)
    .frame(maxHeight: .infinity)
    .foregroundStyle(.white)
    .background(Color.rail.ignoresSafeArea())
  }
}

// MARK: - Tab 1: 配音工作台

struct StudioWorkspaceView: View {
  @ObservedObject var studio: StudioModel
  @ObservedObject var player: StudioPlayer
  @ViewState private var previewTab: TimelinePreviewTab = .sentences
  @ViewState private var showExportOptions = false

  var body: some View {
    VStack(spacing: 0) {
      topToolbar
      Divider()
      HSplitView {
        scriptEditorColumn
          .frame(minWidth: 470, idealWidth: 560)
        timelineColumn
          .frame(minWidth: 340, idealWidth: 420)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private var topToolbar: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 8) {
          TextField("项目名称", text: $studio.projectName)
            .textFieldStyle(.plain)
            .font(.system(size: 19, weight: .bold))
            .foregroundStyle(Color.ink)
            .frame(maxWidth: 260)
          if !studio.notice.isEmpty {
            Text(studio.notice)
              .font(.system(size: 12, weight: .medium))
              .foregroundStyle(Color.tealAccent)
              .padding(.horizontal, 9)
              .padding(.vertical, 3)
              .background(Color.mintSoft, in: Capsule())
              .lineLimit(1)
          }
        }
        Text("整段直接合成，不乱切逗号句号，语气连贯不断层 · 自动输出精确时间轴与字幕")
          .font(.system(size: 11.5))
          .foregroundStyle(Color.dim)
      }

      Spacer()

      Picker("", selection: $studio.format) {
        ForEach(AudioFormat.allCases) { f in
          Text(f.shortTitle).tag(f)
        }
      }
      .pickerStyle(.segmented)
      .frame(width: 112)
      .help("选择音频导出格式：WAV 无损适合剪辑，MP3 体积更小")

      Button {
        studio.synthesizeAll(thenExport: false, autoPlay: false)
      } label: {
        HStack(spacing: 6) {
          if studio.isSynthesizingAll {
            ProgressView().controlSize(.small)
          } else {
            Image(systemName: "waveform.path")
          }
          Text(studio.isSynthesizingAll ? "合成中…" : "合成配音")
        }
      }
      .buttonStyle(.borderedProminent)
      .disabled(studio.isSynthesizingAll)
      .keyboardShortcut(.return, modifiers: .command)

      Button {
        studio.exportAudioAndTimeline()
      } label: {
        Label("导出音频与时间轴", systemImage: "square.and.arrow.down")
      }
      .buttonStyle(.bordered)
      .disabled(studio.isSynthesizingAll)
    }
    .padding(.horizontal, 20)
    .padding(.top, 22)
    .padding(.bottom, 14)
    .background(Color.white)
  }

  private var scriptEditorColumn: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Text(studio.blocks.count == 1 ? "文案编辑（整段自然合成）" : "多角色 / 分镜段落（共 \(studio.blocks.count) 段）")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Color.ink)
        Spacer()
        if studio.blocks.count == 1 {
          Button("填入示例文案") { studio.loadSampleScript() }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(Color.tealAccent)
          if studio.blocks[0].text.contains("\n\n") {
            Button("按空行拆段") { studio.splitFirstBlockByBlankLines() }
              .buttonStyle(.bordered)
              .controlSize(.small)
          }
        } else {
          Button("合并回整段") { studio.mergeBlocksIntoSingle() }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        Button {
          studio.addBlock()
        } label: {
          Label("添加角色段落", systemImage: "plus")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("仅在需要切换角色或单独微调某段语速时才需要加段")
      }
      .padding(.horizontal, 18)
      .padding(.vertical, 10)
      .background(Color.paper)

      ScrollView {
        VStack(spacing: 14) {
          ForEach(Array(studio.blocks.indices), id: \.self) { idx in
            ScriptBlockCard(
              studio: studio,
              block: $studio.blocks[idx],
              index: idx,
              isMultiBlock: studio.blocks.count > 1
            )
          }
          if studio.blocks.count > 1 && studio.format == .wav {
            HStack(spacing: 10) {
              Image(systemName: "pause.circle")
                .foregroundStyle(Color.dim)
              Text("段落之间自动留白")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.dim)
              Slider(value: $studio.gapSeconds, in: 0...1.5, step: 0.05)
                .frame(width: 150)
              Text(String(format: "%.2f 秒", studio.gapSeconds))
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.ink)
              Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.black.opacity(0.06)))
          }
        }
        .padding(18)
      }
    }
    .background(Color.paper)
  }

  private var timelineColumn: some View {
    VStack(spacing: 0) {
      playerCard
      Divider()
      HStack(spacing: 8) {
        Picker("", selection: $previewTab) {
          ForEach(TimelinePreviewTab.allCases) { t in
            Text(t.rawValue).tag(t)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()

        Spacer()

        if !studio.combinedSentences.isEmpty {
          Button {
            switch previewTab {
            case .sentences, .txt:
              studio.copyText(studio.previewTxt, feedback: "已复制时间轴文本")
            case .srt:
              studio.copyText(studio.previewSRT, feedback: "已复制 SRT 字幕")
            case .json:
              studio.copyText(studio.previewJSON, feedback: "已复制 JSON 清单")
            }
          } label: {
            Image(systemName: "doc.on.doc")
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
          .help("复制当前预览内容")
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(Color.white)

      Divider()

      Group {
        if studio.combinedSentences.isEmpty {
          VStack(spacing: 12) {
            Image(systemName: "text.alignleft")
              .font(.system(size: 32))
              .foregroundStyle(Color.dim.opacity(0.5))
            Text("合成后会在这里自动生成时间轴")
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(Color.ink)
            Text("点击任意一句即可直接跳到那一秒试听，方便核对科普视频的画面节奏。")
              .font(.system(size: 12))
              .foregroundStyle(Color.dim)
              .multilineTextAlignment(.center)
              .frame(maxWidth: 260)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .padding()
        } else {
          switch previewTab {
          case .sentences:
            sentenceTimelineList
          case .txt:
            rawTextPreview(studio.previewTxt)
          case .srt:
            rawTextPreview(studio.previewSRT)
          case .json:
            rawTextPreview(studio.previewJSON)
          }
        }
      }
      .background(Color.paper)

      Divider()
      exportFooter
    }
    .background(Color.white)
  }

  private var playerCard: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Button {
          if player.isPlaying {
            player.togglePause()
          } else {
            studio.playMasterOrBlock()
          }
        } label: {
          Image(systemName: player.isPlaying && !player.isPaused ? "pause.fill" : "play.fill")
            .font(.system(size: 14))
            .frame(width: 34, height: 34)
            .background(Color.tealAccent, in: Circle())
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .disabled(studio.isSynthesizingAll)

        if player.isPlaying {
          Button {
            player.stop()
          } label: {
            Image(systemName: "stop.fill")
              .font(.system(size: 12))
              .frame(width: 28, height: 28)
              .background(Color.black.opacity(0.06), in: Circle())
              .foregroundStyle(Color.ink)
          }
          .buttonStyle(.plain)
        }

        VStack(alignment: .leading, spacing: 3) {
          HStack {
            Text(studio.hasSynthesizedAudio ? "完整试听" : "尚未合成")
              .font(.system(size: 13, weight: .semibold))
              .foregroundStyle(Color.ink)
            Spacer()
            Text(
              "\(TimelineExporter.formatClock(player.isPlaying ? player.currentMs : 0)) / \(TimelineExporter.formatClock(studio.combinedDurationMs))"
            )
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(Color.dim)
          }
          Slider(
            value: Binding(
              get: { Double(player.isPlaying ? player.currentMs : 0) },
              set: { val in
                if player.isPlaying {
                  player.seek(toMs: Int(val))
                } else if studio.hasSynthesizedAudio {
                  studio.playMasterOrBlock(startMs: Int(val))
                }
              }),
            in: 0...Double(max(1, studio.combinedDurationMs))
          )
          .controlSize(.small)
          .disabled(!studio.hasSynthesizedAudio)
        }
      }

      HStack(spacing: 12) {
        Label("\(studio.combinedSentences.count) 句", systemImage: "text.quote")
        if studio.totalTokensUsed > 0 {
          Label("\(studio.totalTokensUsed) Token", systemImage: "gauge.medium")
        }
        Spacer()
        if let exp = studio.lastExport {
          Text("已导出 · \(exp.folderURL.lastPathComponent)")
            .foregroundStyle(Color.tealAccent)
            .lineLimit(1)
        }
      }
      .font(.system(size: 11.5))
      .foregroundStyle(Color.dim)
    }
    .padding(16)
    .background(Color.white)
  }

  private var sentenceTimelineList: some View {
    ScrollView {
      LazyVStack(spacing: 6) {
        ForEach(studio.combinedSentences) { cue in
          let active =
            player.isPlaying && player.currentMs >= cue.beginMs && player.currentMs <= max(cue.endMs, cue.beginMs + 100)
          Button {
            studio.playMasterOrBlock(startMs: cue.beginMs, endMs: cue.endMs + 80)
          } label: {
            HStack(alignment: .top, spacing: 10) {
              VStack(alignment: .leading, spacing: 2) {
                Text(TimelineExporter.formatClock(cue.beginMs))
                  .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                  .foregroundStyle(active ? Color.tealAccent : Color.ink)
                Text(TimelineExporter.formatSeconds(cue.durationMs))
                  .font(.system(size: 10.5, design: .monospaced))
                  .foregroundStyle(Color.dim)
              }
              .frame(width: 62, alignment: .leading)

              Text(cue.text)
                .font(.system(size: 13))
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

              Image(systemName: active ? "speaker.wave.2.fill" : "play.circle")
                .font(.system(size: 14))
                .foregroundStyle(active ? Color.tealAccent : Color.dim.opacity(0.6))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
              active ? Color.mintSoft : Color.white,
              in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 10)
                .stroke(active ? Color.tealAccent.opacity(0.45) : Color.black.opacity(0.06))
            )
          }
          .buttonStyle(.plain)
        }
      }
      .padding(14)
    }
  }

  private func rawTextPreview(_ content: String) -> some View {
    ScrollView {
      Text(content)
        .font(.system(size: 11.5, design: .monospaced))
        .foregroundStyle(Color.ink)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }
  }

  private var exportFooter: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 12) {
        Toggle("时间轴 TXT", isOn: $studio.writeTimestampsTxt).toggleStyle(.checkbox)
        Toggle("SRT 字幕", isOn: $studio.writeSRT).toggleStyle(.checkbox)
        Toggle("AI JSON", isOn: $studio.writeJSON).toggleStyle(.checkbox)
        Spacer()
        if studio.blocks.count > 1 {
          Picker("", selection: $studio.exportMode) {
            ForEach(ExportMode.allCases) { m in Text(m.rawValue).tag(m) }
          }
          .labelsHidden()
          .frame(width: 140)
        }
      }
      .font(.system(size: 12))

      HStack(spacing: 8) {
        Button {
          studio.copyForAI()
        } label: {
          Label("复制时间轴给 AI", systemImage: "sparkles")
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .disabled(studio.combinedSentences.isEmpty)

        Button {
          studio.openOutputFolder()
        } label: {
          Label("打开目录", systemImage: "folder")
        }
        .buttonStyle(.bordered)
      }
    }
    .padding(14)
    .background(Color.white)
  }
}

struct ScriptBlockCard: View {
  @ObservedObject var studio: StudioModel
  @Binding var block: ScriptBlock
  let index: Int
  let isMultiBlock: Bool
  @ViewState private var showTags = false

  private var result: SynthResult? { studio.blockResults[block.id] }
  private var isBusy: Bool { studio.synthesizingBlockIDs.contains(block.id) }
  private var isDirty: Bool { studio.isBlockDirty(block) }

  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      // Header row
      HStack(spacing: 8) {
        if isMultiBlock {
          Text(String(format: "#%02d", index + 1))
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(Color.tealAccent)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.mintSoft, in: RoundedRectangle(cornerRadius: 6))

          TextField("镜头/段落备注（可选，如：开场画面）", text: $block.note)
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
            .frame(maxWidth: 200)
        }

        // Voice selector menu
        Menu {
          Section("收藏与推荐") {
            ForEach(studio.allVoices.filter { studio.favoriteVoiceIDs.contains($0.id) || $0.category == .featured }) { v in
              Button {
                block.voiceID = v.id
              } label: {
                Text("\(v.name)（\(v.gender) · \(v.traits)）")
              }
            }
          }
          Section("更多音色") {
            Button("去「音色库与试音」挑全部 \(studio.allVoices.count) 个音色…") {
              studio.tab = .audition
            }
          }
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "person.wave.2")
            Text(studio.voice(for: block.voiceID).name)
              .fontWeight(.medium)
          }
          .font(.system(size: 12.5))
          .foregroundStyle(Color.tealAccent)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.mintSoft, in: RoundedRectangle(cornerRadius: 8))

        // Tone picker
        Picker("", selection: $block.tonePreset) {
          ForEach(TonePreset.allCases) { t in
            Text(t.rawValue).tag(t)
          }
        }
        .labelsHidden()
        .frame(width: 108)
        .controlSize(.small)

        Spacer()

        Button {
          showTags.toggle()
        } label: {
          Label("情绪标签", systemImage: showTags ? "chevron.up" : "face.smiling")
            .font(.system(size: 11.5))
            .fixedSize()
        }
        .buttonStyle(.bordered)
        .controlSize(.small)

        if let res = result {
          durationBadge(actualMs: res.durationMs)
        }

        if isMultiBlock {
          Button {
            studio.removeBlock(block.id)
          } label: {
            Image(systemName: "trash")
              .foregroundStyle(Color.dim)
          }
          .buttonStyle(.plain)
          .help("删除此段")
        }
      }

      // Custom tone instruction input
      if block.tonePreset == .custom {
        HStack(spacing: 8) {
          TextField("输入语气/情感/方言指令，如：用略快且热情的语速做科技科普", text: $block.customInstruction)
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
          let w = VoiceCatalog.weightedLength(block.customInstruction)
          Text("\(w)/100")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(w > 100 ? Color.red : Color.dim)
            .fixedSize()
        }
      }

      // Speed, pitch & optional target duration
      HStack(spacing: 14) {
        HStack(spacing: 6) {
          Text("语速")
            .font(.system(size: 12))
            .foregroundStyle(Color.dim)
            .fixedSize()
          Slider(value: $block.rate, in: 0.5...2.0, step: 0.05)
            .frame(width: 105)
            .controlSize(.small)
          Text(String(format: "%.2g×", block.rate))
            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
            .frame(width: 36, alignment: .leading)
          Menu("快选") {
            ForEach([0.85, 0.95, 1.0, 1.1, 1.2, 1.35, 1.5], id: \.self) { r in
              Button(String(format: "%.2g×", r)) { block.rate = r }
            }
          }
          .menuStyle(.borderlessButton)
          .font(.system(size: 11))
          .fixedSize()
        }

        HStack(spacing: 5) {
          Text("音调")
            .font(.system(size: 12))
            .foregroundStyle(Color.dim)
            .fixedSize()
          Slider(value: $block.pitch, in: 0.7...1.3, step: 0.05)
            .frame(width: 72)
            .controlSize(.small)
          Text(String(format: "%.2g", block.pitch))
            .font(.system(size: 11.5, design: .monospaced))
            .frame(width: 28, alignment: .leading)
        }

        if isMultiBlock {
          HStack(spacing: 4) {
            Text("目标秒数")
              .font(.system(size: 11.5))
              .foregroundStyle(Color.dim)
              .fixedSize()
            TextField("可选", text: $block.targetSecondsText)
              .textFieldStyle(.roundedBorder)
              .controlSize(.small)
              .frame(width: 52)
          }
        }

        Spacer(minLength: 0)
      }

      if showTags {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 6) {
            ForEach(EmotionTag.presets) { item in
              Button {
                block.text += item.tag
              } label: {
                Text("\(item.label) \(item.tag)")
                  .font(.system(size: 11))
                  .padding(.horizontal, 8)
                  .padding(.vertical, 4)
                  .background(Color.paper, in: Capsule())
                  .overlay(Capsule().stroke(Color.black.opacity(0.08)))
              }
              .buttonStyle(.plain)
              .help(item.hint)
            }
          }
        }
      }

      // Main script TextEditor
      ZStack(alignment: .topLeading) {
        TextEditor(text: $block.text)
          .font(.system(size: 14.5))
          .lineSpacing(5)
          .scrollContentBackground(.hidden)
          .padding(10)
          .frame(minHeight: isMultiBlock ? 105 : 270)
          .background(Color.paper, in: RoundedRectangle(cornerRadius: 10))
          .overlay(
            RoundedRectangle(cornerRadius: 10).stroke(Color.black.opacity(0.08)))

        if block.text.isEmpty {
          Text("把配音文案直接粘贴在这里……\n无需手动拆句，百炼会整段自然连贯合成，并在右侧自动生成精确到毫秒的逐句时间轴。")
            .font(.system(size: 13.5))
            .foregroundStyle(Color.dim.opacity(0.65))
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .allowsHitTesting(false)
        }
      }

      // Bottom bar per card
      HStack(spacing: 10) {
        Text("\(block.text.trimmed.count) 字")
          .font(.system(size: 11.5, design: .monospaced))
          .foregroundStyle(Color.dim)
        if !block.tonePreset.summary.isEmpty {
          Text("· \(block.tonePreset.summary)")
            .font(.system(size: 11.5))
            .foregroundStyle(Color.dim)
            .lineLimit(1)
        }
        Spacer()
        if !block.text.isEmpty {
          Button("清空") {
            block.text = ""
          }
          .buttonStyle(.plain)
          .font(.system(size: 11.5))
          .foregroundStyle(Color.dim)
        }
        if isMultiBlock {
          Button {
            if let r = result, !isDirty {
              studio.player.play(data: r.audioData, label: "段落 \(index + 1) · \(studio.voice(for: block.voiceID).name)")
            } else {
              studio.synthesizeBlock(block.id, autoPlay: true)
            }
          } label: {
            if isBusy {
              ProgressView().controlSize(.small)
            } else {
              Label(result != nil && !isDirty ? "试听此段" : "合成并试听", systemImage: "play.fill")
            }
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
          .disabled(isBusy || block.text.trimmed.isEmpty)
        }
      }
    }
    .padding(16)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(isDirty && result != nil ? Color.orange.opacity(0.4) : Color.black.opacity(0.07))
    )
  }

  @ViewBuilder
  private func durationBadge(actualMs: Int) -> some View {
    let sec = Double(actualMs) / 1000.0
    if let target = block.targetSeconds {
      let diff = sec - target
      let aligned = abs(diff) <= 0.35
      let label =
        aligned
        ? String(format: "%.2fs · 已对齐", sec)
        : (diff > 0
          ? String(format: "%.2fs · 超长 +%.2fs", sec, diff)
          : String(format: "%.2fs · 偏短 %.2fs", sec, diff))
      Text(label)
        .font(.system(size: 11, weight: .semibold, design: .monospaced))
        .foregroundStyle(aligned ? Color.tealAccent : Color(red: 0.72, green: 0.32, blue: 0.04))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(aligned ? Color.mintSoft : Color.warnBg, in: Capsule())
    } else {
      Text(String(format: "%.2fs", sec) + (isDirty ? "（已改）" : ""))
        .font(.system(size: 11, weight: .medium, design: .monospaced))
        .foregroundStyle(isDirty ? Color.orange : Color.dim)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.paper, in: Capsule())
    }
  }
}

// MARK: - Tab 2: 音色库与试音工具

struct AuditionCenterView: View {
  @ObservedObject var studio: StudioModel
  @ObservedObject var player: StudioPlayer
  @ViewState private var showAddCustom = false
  @ViewState private var newName = ""
  @ViewState private var newID = ""
  @ViewState private var newModel = VoiceCatalog.defaultModel
  @ViewState private var newGender = "女"
  @ViewState private var newTraits = ""

  var body: some View {
    VStack(spacing: 0) {
      auditionHeader
      Divider()
      filterBar
      Divider()
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 295), spacing: 12)], spacing: 12) {
          ForEach(studio.filteredAuditionVoices) { voice in
            voiceCard(voice)
          }
        }
        .padding(18)
      }
      .background(Color.paper)
    }
    .sheet(isPresented: $showAddCustom) {
      addCustomVoiceSheet
    }
  }

  private var auditionHeader: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text("百炼音色库与试音台（内置 \(studio.allVoices.count) 个官方 3.1 音色）")
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(Color.ink)
          Text("「官方样音」完全免费不耗额度；「试读台词」可搭配下方语气和语速实时试听真实效果。")
            .font(.system(size: 12))
            .foregroundStyle(Color.dim)
        }
        Spacer()
        if player.isPlaying {
          Button {
            player.stop()
          } label: {
            Label("停止播放（\(player.activeLabel)）", systemImage: "stop.circle.fill")
          }
          .buttonStyle(.bordered)
          .tint(.orange)
        }
        Button {
          showAddCustom = true
        } label: {
          Label("添加自定义音色", systemImage: "plus")
        }
        .buttonStyle(.borderedProminent)
      }

      // Live audition台词 + tone + speed box
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 10) {
          TextField("输入你想试音的台词…", text: $studio.auditionText)
            .textFieldStyle(.roundedBorder)
          Picker("语气", selection: $studio.auditionTone) {
            ForEach(TonePreset.allCases) { t in Text(t.rawValue).tag(t) }
          }
          .labelsHidden()
          .frame(width: 112)
          HStack(spacing: 4) {
            Text("语速").font(.system(size: 12)).foregroundStyle(Color.dim)
            Slider(value: $studio.auditionRate, in: 0.5...2.0, step: 0.05).frame(width: 90)
            Text(String(format: "%.2g×", studio.auditionRate))
              .font(.system(size: 11.5, design: .monospaced))
              .frame(width: 34)
          }
        }
        if studio.auditionTone == .custom {
          TextField("自定义试音语气或方言指令（如：请用四川话开心一点说）", text: $studio.auditionCustomInstruction)
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
        }
      }
      .padding(12)
      .background(Color.paper, in: RoundedRectangle(cornerRadius: 10))
    }
    .padding(.horizontal, 20)
    .padding(.top, 22)
    .padding(.bottom, 14)
    .background(Color.white)
  }

  private var filterBar: some View {
    HStack(spacing: 12) {
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass").foregroundStyle(Color.dim)
        TextField("搜索音色、特点、方言…", text: $studio.auditionSearch)
          .textFieldStyle(.plain)
          .font(.system(size: 13))
        if !studio.auditionSearch.isEmpty {
          Button {
            studio.auditionSearch = ""
          } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(Color.dim)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(Color.paper, in: RoundedRectangle(cornerRadius: 8))
      .frame(width: 220)

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(VoiceCategory.allCases) { cat in
            let selected = studio.auditionCategory == cat
            Button {
              studio.auditionCategory = cat
            } label: {
              Text(cat == .favorites ? "★ 收藏" : cat.rawValue)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(selected ? Color.tealAccent : Color.paper, in: Capsule())
                .foregroundStyle(selected ? .white : Color.ink)
            }
            .buttonStyle(.plain)
          }
        }
      }
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 10)
    .background(Color.white)
  }

  private func voiceCard(_ v: VoiceProfile) -> some View {
    let isFav = studio.favoriteVoiceIDs.contains(v.id)
    let isCurrent = studio.defaultVoiceID == v.id
    let isSamplePlaying = player.playingSampleVoiceID == v.id
    let isSampleLoading = player.loadingSampleVoiceID == v.id
    let isLiveBusy = studio.isAuditionSynthesizing && studio.auditionSelectedVoiceID == v.id

    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Text(v.name)
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(Color.ink)
        Text(v.gender)
          .font(.system(size: 10.5, weight: .medium))
          .padding(.horizontal, 6)
          .padding(.vertical, 2)
          .background(Color.paper, in: Capsule())
          .foregroundStyle(Color.dim)
        if isCurrent {
          Text("当前选用")
            .font(.system(size: 10.5, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.mintSoft, in: Capsule())
            .foregroundStyle(Color.tealAccent)
        }
        Spacer()
        Button {
          studio.toggleFavorite(v.id)
        } label: {
          Image(systemName: isFav ? "star.fill" : "star")
            .foregroundStyle(isFav ? Color.orange : Color.dim.opacity(0.5))
        }
        .buttonStyle(.plain)
        .help(isFav ? "取消收藏" : "加入收藏")

        if v.isCustom {
          Button {
            studio.removeCustomVoice(v.id)
          } label: {
            Image(systemName: "trash").foregroundStyle(Color.dim)
          }
          .buttonStyle(.plain)
        }
      }

      Text(v.traits)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(Color.ink.opacity(0.85))
      Text(v.scenario)
        .font(.system(size: 11.5))
        .foregroundStyle(Color.dim)
        .lineLimit(2)
      Text(v.id)
        .font(.system(size: 10.5, design: .monospaced))
        .foregroundStyle(Color.dim.opacity(0.75))

      Divider()

      HStack(spacing: 7) {
        if !v.sampleURL.isEmpty {
          Button {
            player.playOfficialSample(voice: v) { msg in studio.errorBanner = msg }
          } label: {
            if isSampleLoading {
              ProgressView().controlSize(.small)
            } else {
              Label(isSamplePlaying ? "停止" : "样音", systemImage: isSamplePlaying ? "stop.fill" : "play.fill")
            }
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
          .help("播放阿里云官方免费样音（不耗额度）")
        }

        Button {
          studio.auditionCustomText(voiceID: v.id)
        } label: {
          if isLiveBusy {
            ProgressView().controlSize(.small)
          } else {
            Label("试读台词", systemImage: "waveform")
          }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(studio.isAuditionSynthesizing)
        .help("使用上方输入框的台词、语气和语速实时调用百炼试听")

        Spacer()

        Button("选用") {
          studio.applyVoiceToStudio(v.id)
          studio.tab = .studio
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
      }
    }
    .padding(14)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(isCurrent ? Color.tealAccent.opacity(0.55) : Color.black.opacity(0.07))
    )
  }

  private var addCustomVoiceSheet: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("添加自定义 / 复刻音色").font(.title3.bold())
      Text("可添加阿里云官网新上线或通过百炼「音色复刻/设计」获得的音色 ID，保存后立即可在配音工作台使用。")
        .font(.callout)
        .foregroundStyle(Color.dim)
      TextField("显示名称（如：我的复刻音色）", text: $newName)
      TextField("百炼音色 ID（voice 参数）", text: $newID)
      TextField("所属模型（默认 qwen-audio-3.1-tts-flash）", text: $newModel)
      HStack {
        Picker("性别", selection: $newGender) {
          Text("女").tag("女")
          Text("男").tag("男")
          Text("童声").tag("童声")
        }
        .frame(width: 140)
        TextField("声音特点备注（可选）", text: $newTraits)
      }
      HStack {
        Spacer()
        Button("取消") { showAddCustom = false }.keyboardShortcut(.cancelAction)
        Button("添加音色") {
          studio.addCustomVoice(
            name: newName, id: newID, model: newModel, gender: newGender, traits: newTraits)
          newName = ""
          newID = ""
          newTraits = ""
          showAddCustom = false
        }
        .buttonStyle(.borderedProminent)
        .disabled(newID.trimmed.isEmpty)
        .keyboardShortcut(.defaultAction)
      }
    }
    .padding(24)
    .frame(width: 460)
  }
}

// MARK: - Tab 3: API 与设置

struct SettingsCenterView: View {
  @ObservedObject var studio: StudioModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        Text("API 与系统设置")
          .font(.system(size: 22, weight: .bold))
          .foregroundStyle(Color.ink)

        apiCard
        bailianShortcutsCard
        aiBridgeCard
        t3IsolationCard
      }
      .padding(26)
      .frame(maxWidth: 820, alignment: .leading)
    }
    .background(Color.paper)
  }

  private var apiCard: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Label("阿里云百炼 API 连接", systemImage: "key.fill")
          .font(.headline)
        Spacer()
        Text(studio.hasSavedCredentials ? "钥匙串已配置" : "未配置密钥")
          .font(.system(size: 11.5, weight: .semibold))
          .padding(.horizontal, 9)
          .padding(.vertical, 3)
          .background(studio.hasSavedCredentials ? Color.mintSoft : Color.warnBg, in: Capsule())
          .foregroundStyle(studio.hasSavedCredentials ? Color.tealAccent : Color.orange)
      }

      Text("密钥加密保存在本机 macOS 钥匙串中，与 T3 Code 朗读共用同一把钥匙。不会写入源码或聊天记录。")
        .font(.callout)
        .foregroundStyle(Color.dim)

      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text("北京业务空间 ID").font(.caption).foregroundStyle(Color.dim)
          TextField("例如 llm-xxxx", text: $studio.workspaceID)
            .textFieldStyle(.roundedBorder)
        }
        VStack(alignment: .leading, spacing: 4) {
          Text("语音合成模型").font(.caption).foregroundStyle(Color.dim)
          Picker("", selection: $studio.model) {
            ForEach(VoiceCatalog.supportedModels, id: \.self) { m in
              Text(m).tag(m)
            }
          }
          .labelsHidden()
        }
        .frame(width: 230)
      }

      VStack(alignment: .leading, spacing: 4) {
        Text("百炼 API Key").font(.caption).foregroundStyle(Color.dim)
        SecureField(
          studio.hasSavedCredentials ? "已安全保存（留空则保持当前密钥不变）" : "粘贴 sk- 开头的百炼 API Key",
          text: $studio.apiKeyInput
        )
        .textFieldStyle(.roundedBorder)
      }

      Toggle("同时写入本机私密凭据（0600 仅本人可读），让 T3 Code / AI 调用不再弹 Mac 开机密码", isOn: $studio.allowLocalNoPrompt)
        .toggleStyle(.checkbox)
        .font(.system(size: 12.5))
        .foregroundStyle(Color.ink)

      HStack(spacing: 10) {
        Button("保存设置") {
          studio.saveCredentials()
        }
        .buttonStyle(.borderedProminent)

        Button {
          studio.runConnectionTest()
        } label: {
          if studio.isTestingConnection {
            HStack(spacing: 6) {
              ProgressView().controlSize(.small)
              Text("正在检测…")
            }
          } else {
            Label("测试连接 & 异常诊断", systemImage: "stethoscope")
          }
        }
        .buttonStyle(.bordered)
        .disabled(studio.isTestingConnection)
      }

      // Dedicated no-prompt AI bridge card
      HStack(alignment: .center, spacing: 10) {
        Image(systemName: studio.hasLocalNoPromptFile ? "checkmark.shield.fill" : "lock.open.fill")
          .foregroundStyle(studio.hasLocalNoPromptFile ? Color.tealAccent : Color.orange)
          .font(.system(size: 16))
        VStack(alignment: .leading, spacing: 2) {
          Text(
            studio.hasLocalNoPromptFile
              ? "本机 AI 免密调用已开启（T3 Code 调用 echo-voice 不再弹 Mac 开机密码）"
              : "T3 Code 模型调用时老弹 Mac 开机密码？点右侧按钮一键开启免弹窗调用"
          )
          .font(.system(size: 12.5, weight: .semibold))
          .foregroundStyle(Color.ink)
          Text("原理：把百炼密钥同步到 ~/Library/Application Support/EchoCode/credentials.json（0600 仅当前 Mac 账号可读，不进项目与 GitHub）。")
            .font(.system(size: 11))
            .foregroundStyle(Color.dim)
        }
        Spacer()
        if studio.hasLocalNoPromptFile {
          Button("切回仅钥匙串") { studio.disableLocalNoPromptNow() }
            .buttonStyle(.bordered)
            .controlSize(.small)
        } else {
          Button("开启 AI 免密调用") { studio.enableLocalNoPromptNow() }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
      }
      .padding(12)
      .background(studio.hasLocalNoPromptFile ? Color.mintSoft : Color.warnBg, in: RoundedRectangle(cornerRadius: 10))

      if let report = studio.connectionReport {
        HStack(alignment: .top, spacing: 10) {
          Image(systemName: report.ok ? "checkmark.circle.fill" : "exclamationmark.octagon.fill")
            .foregroundStyle(report.ok ? Color.tealAccent : Color.red)
            .font(.system(size: 16))
          VStack(alignment: .leading, spacing: 3) {
            Text(report.title).font(.system(size: 13, weight: .semibold))
            Text(report.detail).font(.system(size: 12)).foregroundStyle(Color.dim)
          }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(report.ok ? Color.mintSoft : Color.errBg, in: RoundedRectangle(cornerRadius: 10))
      }
    }
    .padding(18)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.black.opacity(0.07)))
  }

  private var bailianShortcutsCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label("百炼控制台快捷直达（随时查额度、用量与密钥异常）", systemImage: "globe")
        .font(.headline)

      LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
        consoleLink(
          title: "免费额度 & 用完即停",
          subtitle: "查看 90 天免费额度剩余与到期日",
          icon: "gift.fill",
          url: "https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota")
        consoleLink(
          title: "模型用量统计",
          subtitle: "查 qwen-audio-3.1-tts-flash 实际消耗",
          icon: "chart.bar.fill",
          url: "https://bailian.console.aliyun.com/cn-beijing/costing-balance/usage-statistics")
        consoleLink(
          title: "API Key 管理",
          subtitle: "检查密钥是否过期、权限或重新生成",
          icon: "key.viewfinder",
          url: "https://bailian.console.aliyun.com/cn-beijing/model/settings/api-key")
        consoleLink(
          title: "官方音色库文档",
          subtitle: "浏览全部官方音色 ID 与最新方言支持",
          icon: "books.vertical.fill",
          url: "https://help.aliyun.com/zh/model-studio/qwen-audio-tts-voice-list")
      }
    }
    .padding(18)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.black.opacity(0.07)))
  }

  private func consoleLink(title: String, subtitle: String, icon: String, url: String) -> some View {
    Link(destination: URL(string: url)!) {
      HStack(spacing: 11) {
        Image(systemName: icon)
          .font(.system(size: 16))
          .foregroundStyle(Color.tealAccent)
          .frame(width: 34, height: 34)
          .background(Color.mintSoft, in: RoundedRectangle(cornerRadius: 8))
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)
          Text(subtitle).font(.system(size: 11)).foregroundStyle(Color.dim).lineLimit(1)
        }
        Spacer()
        Image(systemName: "arrow.up.right").font(.system(size: 11)).foregroundStyle(Color.dim)
      }
      .padding(11)
      .background(Color.paper, in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.black.opacity(0.05)))
    }
    .buttonStyle(.plain)
  }

  private var aiBridgeCard: some View {
    let cliInstalled = FileManager.default.isExecutableFile(atPath: TimelineExporter.cliBinaryPath)
    return VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("导出目录与 AI 直接调用联动", systemImage: "sparkles")
          .font(.headline)
        Spacer()
        Text(cliInstalled ? "AI 本机桥接已就绪" : "未安装 CLI 桥接")
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(cliInstalled ? Color.tealAccent : Color.dim)
      }

      HStack {
        Text(studio.outputRootPath)
          .font(.system(size: 12, design: .monospaced))
          .foregroundStyle(Color.ink)
          .textSelection(.enabled)
          .lineLimit(1)
        Spacer()
        Button("更改目录") { studio.chooseOutputFolder() }.buttonStyle(.bordered).controlSize(.small)
        Button("打开目录") { studio.openOutputFolder() }.buttonStyle(.bordered).controlSize(.small)
      }
      .padding(10)
      .background(Color.paper, in: RoundedRectangle(cornerRadius: 8))

      Text("不用自己敲终端。点下方按钮复制调用说明发给 T3 Code 或其他 AI，AI 就能直接调用本机 echo-voice 工具生成任意音色配音与精确时间轴，并保存到上面的文件夹。")
        .font(.callout)
        .foregroundStyle(Color.dim)

      Button {
        studio.copyAICallGuide()
      } label: {
        Label("复制给 AI 的本机调用说明", systemImage: "doc.on.doc")
      }
      .buttonStyle(.borderedProminent)
    }
    .padding(18)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.black.opacity(0.07)))
  }

  private var t3IsolationCard: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label("T3 Code 朗读组件（独立隔离）", systemImage: "link")
        .font(.headline)
      Text("T3 Code 回复下方的龙颜朗读按钮由独立后台工具 T3Longyan 负责，与本配音工作台完全隔离，关闭或升级 EchoCode 都不会影响 T3 朗读。")
        .font(.callout)
        .foregroundStyle(Color.dim)
      SetupView()
    }
    .padding(18)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.black.opacity(0.07)))
  }
}
