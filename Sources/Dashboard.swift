import SwiftUI

extension Color {
  static let ink = Color(red: 0.08, green: 0.12, blue: 0.18)
  static let dim = Color(red: 0.33, green: 0.39, blue: 0.47)
  static let teal = Color(red: 0.00, green: 0.42, blue: 0.37)
  static let paper = Color(red: 0.968, green: 0.976, blue: 0.982)
  static let rail = Color(red: 0.068, green: 0.107, blue: 0.155)
}
extension SectionKind {
  var color: Color {
    switch self {
    case .ask: return Color(red: 0.64, green: 0.31, blue: 0.03)
    case .result: return .teal
    case .risk: return Color(red: 0.73, green: 0.2, blue: 0.18)
    case .next: return Color(red: 0.2, green: 0.31, blue: 0.72)
    }
  }
  var icon: String {
    switch self {
    case .ask: return "hand.tap"
    case .result: return "checkmark.circle"
    case .risk: return "exclamationmark.triangle"
    case .next: return "arrow.right.circle"
    }
  }
}

enum Panel: String, Identifiable {
  case paste, prompt, voice
  var id: String { rawValue }
}
struct Dashboard: View {
  @ObservedObject var board: Workspace
  @ObservedObject var speaker: Speaker
  @ViewState private var panel: Panel?
  @ViewState private var draft = ""

  @ViewState private var consent = ""

  @ViewState private var route = CloudRoute()
  @ViewState private var ali = ""

  var body: some View {
    HStack(spacing: 0) {
      sidebar
      VStack(alignment: .leading, spacing: 0) {
        title
        Divider()
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            if board.raw {
              Text(board.selected.body.isEmpty ? "等待你在 T3 内处理" : board.selected.body)
                .font(.system(size: 14)).lineSpacing(6).textSelection(.enabled).frame(
                  maxWidth: .infinity, alignment: .leading)
            } else {
              ForEach(SectionKind.allCases, id: \.self) { kind in
                if let lines = board.summary.sections[kind], !lines.isEmpty {
                  block(kind, lines)
                }
              }
              if board.summary.sections.isEmpty {
                Text("没有可提取的正文，切到原文查看。").padding()
              }
              HStack {
                Image(systemName: "info.circle")
                Text(board.summary.structured ? "使用主控写好的简报" : "本机规则摘录，重要决定请核对原文")
                Spacer()
                Button("复制简报") { board.copy(board.summary.report, "已复制简报") }.foregroundStyle(
                  Color.teal
                ).buttonStyle(.plain)
              }.font(.system(size: 12)).foregroundStyle(Color.dim)
            }
          }.padding(.horizontal, 26).padding(.vertical, 20)
        }.id(board.selected.id + String(board.raw))
        player
      }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper)
    }
    .frame(minWidth: 865, minHeight: 605)
    .environment(\.colorScheme, .light).tint(Color.teal)
    .sheet(item: $panel) { kind in panelView(kind).preferredColorScheme(.light) }
    .onChange(of: board.coordinator) { board.filter() }
  }
  var sidebar: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 10) {
        Image(systemName: "waveform").font(.system(size: 19, weight: .semibold)).foregroundStyle(
          Color.rail
        )
        .frame(width: 34, height: 34).background(Color.mint, in: RoundedRectangle(cornerRadius: 10))
        Text("EchoCode").font(.system(size: 21, weight: .semibold, design: .rounded))
        Spacer()
        Button {
          Task { await board.refresh() }
        } label: {
          Image(systemName: "arrow.clockwise")
        }.help("刷新")
      }.padding(.top, 34).padding(.horizontal, 18)
      HStack(spacing: 7) {
        Circle().fill(board.entries.isEmpty ? Color.orange : Color.mint).frame(width: 7, height: 7)
        Text(board.note).font(.system(size: 12)).foregroundStyle(.white.opacity(0.8))
      }.padding(.horizontal, 19)
      Toggle("仅 Gemini / Antigravity 主控", isOn: $board.coordinator)
        .toggleStyle(.switch).controlSize(.small).padding(.horizontal, 17).font(.system(size: 12))
      Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
      Text("最近任务").foregroundStyle(.white.opacity(0.64)).font(.system(size: 12, weight: .semibold))
        .padding(.horizontal, 19)
      ScrollView {
        LazyVStack(spacing: 5) {
          ForEach(board.entries) { entry in
            Button {
              board.select(entry)
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                HStack {
                  Text(entry.project).lineLimit(1).fontWeight(.semibold)
                  Spacer()
                  Text(entry.time).font(.system(size: 11, design: .monospaced)).foregroundStyle(
                    .white.opacity(0.68))
                }
                Text(entry.snippet).lineLimit(2).font(.system(size: 12)).foregroundStyle(
                  .white.opacity(0.78)
                ).multilineTextAlignment(.leading)
              }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(
                  board.selected.id == entry.id ? .white.opacity(0.14) : .clear,
                  in: RoundedRectangle(cornerRadius: 10)
                )
                .contentShape(Rectangle())
            }
          }
        }.padding(.horizontal, 9)
      }
      VStack(alignment: .leading, spacing: 15) {
        Button {
          draft = ""
          panel = .paste
        } label: {
          Label("粘贴长回复", systemImage: "doc.on.clipboard")
        }.keyboardShortcut("n")
        Button {
          panel = .prompt
        } label: {
          Label("给 Gemini 的简报指令", systemImage: "text.bubble")
        }
        Button {
          board.select(.demo)
        } label: {
          Label("查看示例", systemImage: "play.rectangle")
        }
        Button {
          NSApplication.shared.terminate(nil)
        } label: {
          Label("退出 EchoCode", systemImage: "power")
        }.help("停止同步和自动简报，T3 Code 仍可独立朗读")
      }.font(.system(size: 13)).padding(.horizontal, 19).padding(.bottom, 22)
    }.frame(width: 242).frame(maxHeight: .infinity).foregroundStyle(.white).buttonStyle(.plain)
      .background(Color.rail.ignoresSafeArea())
  }
  var title: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        Text("任务简报").font(.system(size: 23, weight: .bold))
        Spacer()
        Picker("", selection: $board.raw) {
          Text("重点").tag(false)
          Text("原文").tag(true)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 124)
        Toggle("自动发给百炼播报", isOn: $board.automatic).toggleStyle(.switch).controlSize(.small)
          .help("开启后会把新任务简报发给阿里云，不补读历史")
      }
      Text(board.selected.title).id(board.selected.id).font(.system(size: 16, weight: .medium))
        .lineLimit(2)
        .textSelection(.enabled)
      HStack(spacing: 10) {
        Text(board.selected.project).lineLimit(1)
        Text("·")
        Text(board.selected.provider).lineLimit(1)
        Text(board.selected.time)
        Spacer()
        Text(
          board.notice.isEmpty
            ? "原文 \(board.selected.body.count) 字  →  口播 \(board.summary.spoken.count) 字"
            : board.notice
        )
        .foregroundStyle(Color.teal).lineLimit(1)
      }.font(.system(size: 12)).foregroundStyle(Color.dim)
    }.padding(.horizontal, 26).padding(.top, 30).padding(.bottom, 18).foregroundStyle(Color.ink)
  }
  func block(_ kind: SectionKind, _ lines: [String]) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Label(kind.rawValue, systemImage: kind.icon).font(.system(size: 14, weight: .semibold))
        Spacer()
        Button {
          speaker.read(lines.joined(separator: "。"))
        } label: {
          Image(systemName: "speaker.wave.2").frame(width: 24, height: 20)
        }
        .buttonStyle(.plain).help("发送到百炼，用龙颜朗读" + kind.rawValue).accessibilityLabel(
          "朗读" + kind.rawValue)
      }.foregroundStyle(kind.color)
      ForEach(lines.indices, id: \.self) { i in
        Text(lines[i]).font(.system(size: 15, weight: kind == .ask ? .medium : .regular))
          .lineSpacing(4)
          .foregroundStyle(Color.ink).textSelection(.enabled).fixedSize(
            horizontal: false, vertical: true)
      }
    }.padding(.horizontal, 18).padding(.vertical, 15).frame(
      maxWidth: .infinity, alignment: .leading
    )
    .background(
      kind == .ask ? Color(red: 1, green: 0.967, blue: 0.91) : Color.white,
      in: RoundedRectangle(cornerRadius: 14)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 14).stroke(kind.color.opacity(kind == .ask ? 0.22 : 0.10)))
  }
  var player: some View {
    VStack(spacing: 11) {
      Divider()
      HStack(spacing: 12) {
        Button("▶  龙颜读简报") { speaker.read(board.summary.spoken) }.buttonStyle(.borderedProminent)
        Button("读正文") { speaker.read(board.summary.clean) }
        Menu("转到 ChatGPT") {
          ForEach(Delivery.allCases, id: \.self) { mode in
            Button(mode.rawValue + " · 复制并打开") { board.chat(mode, entry: board.selected) }
          }
        }.fixedSize()
        Spacer()
        Button {
          consent = board.summary.narration
          panel = .voice
        } label: {
          Label("语音设置", systemImage: "waveform")
        }
      }.padding(.horizontal, 22)
      HStack(spacing: 10) {
        if speaker.playing {
          Button(speaker.paused ? "继续" : "暂停") { speaker.togglePause() }.disabled(speaker.loading)
          Button("停止") { speaker.stop() }
        }
        Text(speaker.status.isEmpty ? "点击朗读会把所选文字发送到阿里云百炼。" : speaker.status)
          .font(.system(size: 12)).foregroundStyle(Color.dim).lineLimit(2)
        Spacer()
        Picker("", selection: $speaker.speed) {
          ForEach([0.85, 1.0, 1.15, 1.3, 1.5, 1.75, 2.0] as [Float], id: \.self) { n in
            Text(String(format: "%g×", n)).tag(n)
          }
        }.labelsHidden().frame(width: 74).disabled(speaker.playing).help("EchoCode 内播放速度")
      }.padding(.horizontal, 22).padding(.bottom, 14)
    }.background(Color.white)
  }
  var voiceEditor: some View {
    VStack(alignment: .leading, spacing: 13) {
      Text("龙颜 · 千问 3.1 Flash").font(.title2.bold())
      Text("T3 Code 和 EchoCode 共用钥匙串里的百炼密钥。只在朗读时发送文字。免费额度用完即停由百炼控制台管理。")
        .fixedSize(horizontal: false, vertical: true)
      TextField("北京业务空间 ID", text: $route.workspace)
      SecureField("百炼 API Key", text: $ali)
      Button("存入钥匙串并试听") {
        if Longyan.save(ali, workspace: route.workspace) {
          ali = ""
          panel = nil
          speaker.read("你好，我是龙颜。语音已经接通，现在可以直接听任务简报了。")
        } else {
          speaker.status = "保存失败，请检查密钥和空间"
          panel = nil
        }
      }.disabled(ali.isEmpty || !route.ready)
      Link(
        "查看百炼免费额度",
        destination: URL(
          string: "https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota")!)
      SetupView()
    }.onAppear {
      route.workspace =
        (try? Longyan.load().0.workspace) ?? UserDefaults.standard.string(forKey: "workspace") ?? ""
    }
  }
  @ViewBuilder func panelView(_ kind: Panel) -> some View {
    VStack(alignment: .leading, spacing: 18) {
      if kind == .paste {
        Text("粘贴长回复").font(.title2.bold())
        Text("支持任意助手的中文回复。内容只在内存中处理。").foregroundStyle(Color.dim)
        TextEditor(text: $draft).font(.body).frame(height: 220).padding(8).background(
          .background, in: RoundedRectangle(cornerRadius: 10))
      } else if kind == .prompt {
        Text("让 Gemini 直接写一份简报").font(.title2.bold())
        Text("把这段指令发给 T3 的主控一次。之后 EchoCode 会优先使用它写好的四行简报。").foregroundStyle(Color.dim)
        Text(Brief.prompt).lineSpacing(5).textSelection(.enabled)
      } else {
        voiceEditor
      }
      HStack {
        Spacer()
        Button("取消") { panel = nil }.keyboardShortcut(.cancelAction)
        switch kind {
        case .paste:
          Button("整理简报") {
            board.select(
              Entry(
                id: "paste", thread: "", project: "手动输入", title: "粘贴的回复", stamp: "",
                provider: "本机提取", state: "completed", body: draft))
            draft = ""
            panel = nil
          }.disabled(draft.trimmed.isEmpty).keyboardShortcut(.defaultAction)
        case .prompt:
          Button("复制指令") {
            board.copy(Brief.prompt, "已复制给 Gemini 的指令")
            panel = nil
          }.keyboardShortcut(.defaultAction)
        case .voice:
          Button("试听龙颜") {
            panel = nil
            speaker.read("今天的任务简报已经整理好了。我们先听重点，再决定下一步。")
          }
        }
      }
    }.padding(26).frame(width: 510)
  }
}
