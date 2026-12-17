import Foundation
import SQLite3

struct Entry: Identifiable, Equatable {
  let id: String
  let thread: String
  let project: String
  let title: String
  let stamp: String
  let provider: String
  let state: String
  let body: String

  static let demo = Entry(
    id: "demo", thread: "", project: "示例项目", title: "搜索页与导出功能验收", stamp: "", provider: "Gemini",
    state: "completed", body: Brief.sample)
  var snippet: String {
    if state == "waiting" { return "等待你的输入或批准" }
    if state == "failed" { return "执行失败 · " + title }
    let first = Brief.safe(String(body.prefix(210))).sub(#"[#\s]+"#, " ").trimmed
    return first.isEmpty || id == "demo" ? title : first.clipped(64)
  }
  var time: String {
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let date = iso.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp) else {
      return ""
    }
    let fmt = DateFormatter()
    fmt.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "MM/dd HH:mm"
    return fmt.string(from: date)
  }
  var brief: Brief {
    var b = Brief(body)
    if state == "failed" {
      b.sections[.risk] = ["本轮执行失败，请回到 T3 查看详情"] + (b.sections[.risk] ?? [])
    } else if state == "waiting" {
      b.sections[.ask] = ["T3 正在等待你的输入或批准，请回到会话检查"]
    }
    return b
  }
}

enum InboxError: Error { case open, query }
enum Inbox {
  static let path = NSHomeDirectory() + "/.t3/userdata/statev2.sqlite"
  // With WAL, don't use immutable: the newest completed replies may live in the WAL.
  static func load(_ path: String = path, coordinators: Bool = true) throws -> [Entry] {
    var db: OpaquePointer?
    let err = sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
    defer { sqlite3_close(db) }
    guard err == SQLITE_OK, sqlite3_db_readonly(db, "main") == 1 else { throw InboxError.open }
    sqlite3_busy_timeout(db, 350)
    let query = """
      WITH recent AS (
          SELECT r.run_id, r.thread_id, coalesce(p.title,'T3 Code') AS project,
                 t.title, coalesce(r.completed_at,r.requested_at) AS stamp, r.provider, r.status
          FROM orchestration_v2_projection_runs r
          JOIN orchestration_v2_projection_threads t ON t.thread_id=r.thread_id
          LEFT JOIN projection_projects p ON t.project_id=p.project_id
          WHERE t.deleted_at IS NULL AND t.archived_at IS NULL AND p.deleted_at IS NULL
            AND r.status IN ('completed','failed','waiting')
            AND r.thread_id NOT LIKE '%delegated-task%'
            AND json_extract(r.payload_json, '$.delegatedTaskId') IS NULL
            AND (?1=0 OR lower(r.provider) LIKE '%antigravity%' OR lower(r.provider) LIKE '%gemini%'
                 OR lower(json_extract(t.payload_json,'$.modelSelection.model')) LIKE '%gemini%')
          ORDER BY stamp DESC, r.ordinal DESC LIMIT 24
      )
      SELECT *, CASE WHEN status='waiting' THEN '' ELSE (
        SELECT json_extract(m.payload_json, '$.text')
        FROM orchestration_v2_projection_messages m
        WHERE m.run_id=recent.run_id AND m.role='assistant' AND m.streaming=0
          AND length(trim(json_extract(m.payload_json,'$.text')))>0
        ORDER BY m.created_at DESC,m.updated_at DESC,m.rowid DESC LIMIT 1
      ) END FROM recent ORDER BY stamp DESC
      """
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else { throw InboxError.query }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_int(stmt, 1, coordinators ? 1 : 0)
    func field(_ n: Int32) -> String {
      sqlite3_column_text(stmt, n).map { String(cString: $0) } ?? ""
    }
    var rows: [Entry] = []
    while true {
      let rc = sqlite3_step(stmt)
      if rc == SQLITE_DONE { break }
      guard rc == SQLITE_ROW else { throw InboxError.query }
      let body = field(7)
      if field(6) == "completed" && body.trimmed.isEmpty { continue }
      rows.append(
        Entry(
          id: field(0) + "-" + field(6), thread: field(1), project: field(2), title: field(3),
          stamp: field(4), provider: field(5), state: field(6), body: body))
    }
    return rows
  }
}

// Arm on a baseline, then notify only on transitions observed while the app is running.
struct Watch {
  var seen = Set<String>()
  var armed = false
  var newest = ""
  mutating func observe(_ rows: [Entry]) -> [Entry] {
    let fresh =
      armed
      ? rows.filter { !seen.contains($0.id) && ($0.stamp >= newest || $0.state == "waiting") } : []
    newest = max(newest, rows.map(\.stamp).max() ?? "")
    seen.formUnion(rows.map(\.id))
    armed = true
    return fresh.reversed()
  }
}
