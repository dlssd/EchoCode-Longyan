import Foundation

extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  func sub(_ pattern: String, _ replace: String = "") -> String {
    replacingOccurrences(of: pattern, with: replace, options: .regularExpression)
  }
  func has(_ pattern: String) -> Bool { range(of: pattern, options: .regularExpression) != nil }
  func clipped(_ n: Int) -> String { count <= n ? self : String(prefix(n - 1)) + "…" }
}

enum SectionKind: String, CaseIterable, Hashable {
  case ask = "等你决定"
  case result = "本轮结果"
  case risk = "尚未解决"
  case next = "下一步"
  static func detect(_ s: String) -> SectionKind? {
    if s.has("无需(你|您)?确认|不需要(你|您)?确认|没有待确认") { return .result }
    if s.has(
      "等你|等您|待确认|需要.{0,5}(批准|确认|拍板|选择|决定|授权)|请.{0,4}(确认|选择|批准|决定|授权)|是否(同意|批准|允许|授权|需要)|要不要|你来决定|需你|等确认"
    ) {
      return .ask
    }
    if s.has("^(下一步|后续|接下来|建议|计划|明天|接着|后面|推荐下一步)") { return .next }
    if s.has(
      "未(完成|通过|验证|执行|上线|部署|解决|发布|测试|合并|覆盖|提交)|仍(需|缺|有|待)|尚[未缺需]|阻塞|卡在|卡住|暂未|还[差缺需没]|无法|风险|待处理|待解决|有待|不能|未能|待验证"
    ) {
      return .risk
    }
    if s.has(
      "已(经|把|将|完成|修复|合并|通过|上线|提交|更新|发布|实现|解决|同步|部署|推送|恢复|生成)|完成了|修好了|修复了|测试通过|全部通过|测试全绿|成功|已全部|已[一-龥]{0,3}(完成|修复|解决)|结论|结果|交付|验收通过|[0-9] 项.{0,6}通过"
    ) {
      return .result
    }
    if s.has("失败|报错|异常|超时|出错|错误|缺少") { return .risk }
    return nil
  }
}

struct Brief {
  var sections: [SectionKind: [String]] = [:]
  var structured = false
  var clean = ""
  var report: String {
    SectionKind.allCases.compactMap { k in
      guard let lines = sections[k], !lines.isEmpty else { return nil }
      return "【" + k.rawValue + "】" + lines.joined(separator: "。")
    }.joined(separator: "\n")
  }
  var spoken: String {
    SectionKind.allCases.compactMap { k in
      guard let first = sections[k]?.first else { return nil }
      let line = Self.short(first)
      return k.rawValue + "，" + line + (line.has("[。！？?!…]$") ? "" : "。")
    }.joined()
  }
  // Keep whole clauses, including negative qualifiers. Mark hard cuts explicitly.
  static func short(_ text: String) -> String {
    let s = text.sub(#"^(建议你现在|建议您现在|你可以先|建议现在)"#).sub(#"(?i)\s+/[a-z0-9_./-]+\s*"#, " ").sub(
      "（请知悉）")
    if s.count <= 46 { return s }
    if let idx = s.range(of: "尚未|仍未|未通过|但还|还没|未能|不能|暂未|并未", options: .regularExpression)?
      .lowerBound,
      s[..<idx].count >= 38
    {
      return String(s.prefix(16)) + "…" + String(s[idx...].prefix(32))
    }
    let area = s.prefix(42)
    if let pos = area.lastIndex(where: { "，,；：、".contains($0) }), area[..<pos].count >= 12 {
      return String(area[..<pos]) + "…"
    }
    return s.clipped(38)
  }
  var narration: String {
    let phrases: [SectionKind: String] = [
      .ask: "有件事需要你决定，", .result: "这次的进展是，", .risk: "还有一点要留意，", .next: "接下来，",
    ]
    return SectionKind.allCases.compactMap { k in
      guard let first = sections[k]?.first else { return nil }
      let clause = first.sub("^(接下来|下一步|本轮结果)[，,：: ]*")
      return (phrases[k] ?? "") + clause + (clause.has("[。！？?!…]$") ? "" : "。")
    }.joined(separator: "\n")
  }
  static let prompt = """
    请保持原有的任务分工。每轮最终回复的最前面单独写一份中文口播简报，严格用以下五行，然后再写详细过程。
    【等你决定】只写我现在需要确认的具体事项或选项
    【本轮结果】汇总各个子任务实际完成的结果和关键数字
    【尚未解决】真实失败、待验证的环节、尚未完成的部分
    【下一步】接下来谁做什么
    【简报结束】
    每项限 45 个汉字，无事项写“无”。不放链接、密钥、文件路径或代码，区分计划和事实，禁止把未验证写成已通过。过程只放在简报结束之后。
    """
  static let sample = """
    我先让两位助手分头检查搜索页和导出功能，接着核对了构建日志。
    ### 过程
    我在逐条检查输出。正在重新运行测试。
    ### 本轮结果
    搜索页加载时间从 3 秒降到 1 秒，导出功能已修复。28 项测试全部通过。
    ### 还需验证
    真机上的横屏布局尚未验证。
    ### 需要你确认
    是否批准将预览版发布到正式站？
    ### 下一步
    先用手机复核横屏，再安排发布。
    """
  static func safe(_ text: String) -> String {
    text.sub(#"(?is)\x60{3}.*?(?:\x60{3}|\z)|~~~.*?(?:~~~|\z)"#, "\n")
      .sub(#"(?i)\[([^\]\n]+)\]\([^\n)]*\)"#, "$1")
      .sub(#"(?im)https?://[^\s，。；）]+|(?:^|[ \t])[~/][^\s，。；）]+"#, " ")
      .sub(
        #"(?i)(sk-[a-z0-9_-]{8,}|gh[pousr]_[a-z0-9_]{8,}|[a-z0-9/_=-]{32,}|[a-z0-9_.+-]+@[a-z0-9.-]+\.[a-z]+)"#,
        "【隐藏】"
      )
      .sub(
        #"(?im)(password|authorization|bearer|api[_ -]?key|token|密码|口令|密钥|验证码)\s*[:：= ]+[^\s，。；]+"#,
        "【隐藏】"
      )
      .sub(#"[\x60*_~]"#).sub(#"[ \t]+"#, " ")
  }
  init(_ source: String) {
    let limited =
      source.count > 60000
      ? String(source.prefix(28000)) + "\n" + String(source.suffix(32000)) : source
    clean = Self.safe(limited)
    var mode: SectionKind?
    var skip = false
    var seen = Set<String>()
    var ranked: [SectionKind: [(Int, Int, String)]] = [:]
    var exact: [SectionKind: [String]] = [:]
    var fallback = [String]()
    var finished = false
    for (i, row) in clean.components(separatedBy: .newlines).enumerated() {
      let raw = row.trimmed
      if raw.isEmpty || raw.has(#"^(\||\$ |diff |@@|---|\+\+\+|\[?(INFO|WARN|DEBUG|TRACE)\b)"#) {
        continue
      }
      if raw.hasPrefix("【简报结束】") {
        finished = true
        continue
      }
      if let k = SectionKind.allCases.first(where: { raw.hasPrefix("【" + $0.rawValue + "】") }),
        !finished
      {
        let value = String(raw.dropFirst(k.rawValue.count + 2)).trimmed.sub("^[：:]", "").trimmed
        exact[k] = value.has("^(无|暂无|没有|无须|不需要)[。.]?$") || value.isEmpty ? [] : [value.clipped(120)]
        continue
      }
      let line = raw.sub(#"^[#>\s•●-]+"#).sub(#"^(?:[0-9]{1,2}|[一二三四五六七八九十]+)[.、)）]\s*"#).trimmed
      if line.isEmpty { continue }
      let head = line.has(
        "^(本轮结果|结果|总结|结论|已完成|本轮完成|进展|下一步|后续|接下来|建议|风险|待确认|需要你确认|过程|执行过程|待处理|尚未解决|等你决定|阻塞)[：:]?$")
      if raw.hasPrefix("#") || head || (line.count < 28 && line.hasSuffix("：")) {
        mode = SectionKind.detect(line)
        if line.has("总结|进展|本轮完成") { mode = .result }
        skip = line.has("执行过程|思考过程|过程记录|^过程|日志|调试记录|详细步骤|参考资料|文件清单")
        continue
      }
      let label = line.firstIndex(where: { $0 == "：" || $0 == ":" })
      var local = mode
      var body = line
      if let p = label, line[..<p].count <= 14, let k = SectionKind.detect(String(line[..<p])) {
        local = k
        if line[..<p].count <= 8 && !line[..<p].hasSuffix("已完成") {
          body = String(line[line.index(after: p)...])
        }
      }
      for part in body.sub("([。！？!?；;])", "$1\n").components(separatedBy: "\n") {
        let s = part.trimmed.sub("[。；;]+$").trimmed
        if s.count < 3 || s.has("告诉我[：:]$")
          || s.has("^(正在|我先|我正在|我来|让我先|接着检查|正在尝试|现在开始|Working|Running|先检查一下|我会先)")
        {
          continue
        }
        let direct = SectionKind.detect(s)
        if skip && direct == nil { continue }
        if !seen.insert(s).inserted { continue }
        if !skip { fallback.append(s) }
        guard var k = direct ?? local else { continue }
        if local == .ask && direct != .risk { k = .ask }
        if local == .next && direct != .ask && direct != .risk { k = .next }
        if s.has("^(无|暂无|没有)(风险|阻塞|需确认|待办|下一步|问题)") { continue }
        let score =
          (local == k ? 6 : 0) + (direct == k ? 3 : 0) + (s.count < 92 ? 1 : 0)
          + (k == .result && i < 4 ? 8 : 0)
        ranked[k, default: []].append((score, i, s.clipped(130)))
      }
    }
    if exact.count == 4 && finished && exact.values.contains(where: { !$0.isEmpty }) {
      structured = true
      sections = exact.filter { !$0.value.isEmpty }
      return
    }
    for (k, items) in ranked {
      let top = items.sorted { $0.0 > $1.0 }.prefix(2).sorted { $0.1 < $1.1 }
      sections[k] = top.map { $0.2 }
    }
    if sections.isEmpty, let last = fallback.last { sections[.result] = [last.clipped(130)] }
  }
}
