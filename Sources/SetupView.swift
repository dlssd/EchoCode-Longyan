import SwiftUI

struct SetupView: View {
  @ViewState private var status = ""
  @ViewState private var busy = false
  @ViewState private var confirm = false
  @ViewState private var installed = Installer.fm.fileExists(atPath: Installer.marker.path)
  @ViewState private var existing = Installer.fm.fileExists(atPath: Installer.folder.path)
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Divider()
      Text("T3 Code 朗读按钮 · 可选").font(.headline)
      Text("适配 Apple 芯片版 T3 Code (Beta) 0.1.16。安装会在本机生成约 156 MB 的前端副本，并注册只在朗读时运行的用户工具。请只信任你审阅过的前端。")
        .font(.callout).fixedSize(horizontal: false, vertical: true)
      HStack {
        if existing {
          Button("复制前端路径") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(Installer.folder.path, forType: .string)
            status = "在 T3「查看 → 使用自定义前端」粘贴路径，启用后选择「百炼云端 · 龙颜」。"
          }.buttonStyle(.borderedProminent)
          if installed { Button("停用并移除") { confirm = true } }
        } else {
          Button("安装 T3 朗读组件") { run(false) }.buttonStyle(.borderedProminent)
        }
        if busy { ProgressView().controlSize(.small) }
        Link("使用说明", destination: URL(string: "https://github.com/dlssd/EchoCode-Longyan#readme")!)
      }.disabled(busy)
      Text(
        status.isEmpty ? (existing ? "已有前端。复制路径，在 T3「查看 → 使用自定义前端」中启用。" : "只使用简报功能时无需安装。") : status
      )
      .font(.callout).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }.alert("已经在 T3 恢复内置前端了吗？", isPresented: $confirm) {
      Button("取消", role: .cancel) {}
      Button("已恢复，移除组件", role: .destructive) { run(true) }
    } message: {
      Text("将停用按需启动工具，把组件和自定义前端移入废纸篓。保留钥匙串密钥和对话。")
    }
  }
  private func run(_ remove: Bool) {
    busy = true
    status = remove ? "正在移除…" : "正在验证 T3 版本和资源…"
    Task { @MainActor in
      do {
        try await Task.detached(priority: .userInitiated) {
          if remove { try Installer.disable() } else { try Installer.install() }
        }.value
        status = remove ? "已移除朗读组件。" : "安装完成。请复制路径并在 T3 中启用。"
      } catch { status = error.localizedDescription }
      installed = Installer.fm.fileExists(atPath: Installer.marker.path)
      existing = Installer.fm.fileExists(atPath: Installer.folder.path)
      busy = false
    }
  }
}
