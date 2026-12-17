import Foundation
import SQLite3

@main
struct Check {
  static func main() throws {
    let b = Brief(Brief.sample)
    precondition(b.sections[.ask]?.first == "是否批准将预览版发布到正式站？")
    precondition(b.sections.count == 4 && b.spoken.count < 135 && !b.spoken.contains("重新运行"))
    let tagged = Brief("【等你决定】无\n【本轮结果】签名已验证\n【尚未解决】无\n【下一步】去预览\n【简报结束】\n请确认之前提过的旧问题。")
    precondition(tagged.structured && tagged.sections.count == 2 && !tagged.spoken.contains("旧问题"))
    let bad = Brief(
      "## 已完成\n构建未通过。\n\u{60}\u{60}\u{60}sh\n构建成功\n\u{60}\u{60}\u{60}\n密码：example-value\nhttps://example.invalid"
    )
    precondition(
      bad.sections[.risk] == ["构建未通过"] && !bad.clean.contains("example")
        && !bad.clean.contains("成功"))
    precondition(Brief("正在处理\n正在处理").spoken.isEmpty)
    precondition(Brief("已修复搜索。已修复搜索。").sections[.result]?.count == 1)
    precondition(Brief("下一步：打开手机预览").sections[.next]?.first == "打开手机预览")
    let original = "原样保留。\n\n下一段。"
    precondition(Delivery.original.prompt(for: original).contains(original))
    precondition(
      Delivery.report.prompt(for: original).contains("口语")
        || Delivery.report.prompt(for: original).contains("自然的中文"))
    var route = CloudRoute()
    route.workspace = "bad@other.invalid/"
    precondition(!route.ready)
    route.workspace = "ws-demo123"
    let req = try route.request(text: "例子", key: "TEST")
    precondition(req.url?.host == "ws-demo123.cn-beijing.maas.aliyuncs.com")
    let obj = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String: Any]
    let input = obj["input"] as! [String: Any]
    precondition(
      input["instruction"] as? String == route.tone.instruction && input["text"] as? String == "例子")
    let sample = Data(
      #"{"output":{"audio":{"url":"https://example.oss-cn-beijing.aliyuncs.com/demo.wav"}}}"#.utf8)
    let url = try CloudRoute.resultURL(sample)
    precondition(url.lastPathComponent == "demo.wav")
    precondition(
      (try? CloudRoute.resultURL(
        Data(#"{"output":{"audio":{"url":"https://other.invalid/path"}}}"#.utf8))) == nil)
    route.target = .fish
    let other = try route.request(text: "例子", key: "TEST")
    precondition(
      other.url?.host == "openrouter.ai"
        && String(decoding: other.httpBody!, as: UTF8.self).contains(":free"))
    print("PASS · 原文保留、口语指令、语音路由、请求体、域名限制")
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
    defer { try? FileManager.default.removeItem(atPath: path) }
    var db: OpaquePointer?
    precondition(sqlite3_open(path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    let setup = """
      CREATE TABLE projection_projects(project_id,title,deleted_at);
      CREATE TABLE orchestration_v2_projection_threads(thread_id,title,project_id,payload_json,deleted_at,archived_at);
      CREATE TABLE orchestration_v2_projection_runs(run_id,thread_id,status,provider,completed_at,requested_at,ordinal,payload_json);
      CREATE TABLE orchestration_v2_projection_messages(run_id,role,streaming,created_at,updated_at,payload_json);
      INSERT INTO orchestration_v2_projection_threads VALUES ('a','主控','p','{}',null,null),('thread:delegated-task:x','助手','p','{}',null,null);
      INSERT INTO orchestration_v2_projection_runs VALUES ('1','a','completed','antigravity','2026-01-01','',1,'{}'),('2','thread:delegated-task:x','failed','antigravity','2026-01-02','',1,'{}'),('3','a','failed','codex','2026-01-03','',2,'{}');
      INSERT INTO orchestration_v2_projection_messages VALUES ('1','assistant',0,1,1,'{"text":"中间步骤"}'),('1','assistant',0,2,2,'{"text":"最终结果"}'),('1','user',0,3,3,'{"text":"用户输入"}'),('1','assistant',1,4,4,'{"text":"流式"}');
      """
    precondition(sqlite3_exec(db, setup, nil, nil, nil) == SQLITE_OK)
    let main = try Inbox.load(path)
    let all = try Inbox.load(path, coordinators: false)
    precondition(main.count == 1 && main.first?.body == "最终结果" && all.count == 2)
    var watch = Watch()
    precondition(
      watch.observe(main).isEmpty && watch.observe(all).count == 1 && watch.observe(all).isEmpty)
    precondition(all.first!.brief.spoken.contains("执行失败"))
    print("PASS · 提取、结构简报、代码过滤、去重、只读导入、主控筛选、播报基线与失败")
    if CommandLine.arguments.contains("--live") {
      let current = try Inbox.load()
      let brief = current.first?.brief
      print(
        "只读检查 · 主控记录", current.count, "分类", brief?.sections.count ?? 0, "原字数",
        current.first?.body.count ?? 0, "口播字数", brief?.spoken.count ?? 0)
    }
  }
}
