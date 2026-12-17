import CryptoKit
import Foundation

enum SetupFailure: String, LocalizedError {
  case version = "需要 /Applications 中匹配的 T3 Code (Beta) 0.1.16 Apple 芯片版本。"
  case damaged = "资源校验失败。请检查安装版本，原有前端未被修改。"
  case busy = "已安装或存在同名文件。请先恢复 T3 内置前端并停用旧版工具。"
  case launch = "注册失败，请检查系统登录项权限或本机端口 49873 是否被占用。"
  case config = "找不到安装资源，请使用完整的 EchoCode 安装包。"
  case removal = "没有找到由本安装器创建的记录，未修改已有文件。"
  var errorDescription: String? { rawValue }
}

enum Installer {
  static let fm = FileManager.default
  static let label = "io.github.dlssd.T3Longyan"
  static let domain = "gui/\(getuid())"
  static let home = fm.homeDirectoryForCurrentUser.appendingPathComponent(
    "Library/Application Support/EchoCode")
  static let plist = fm.homeDirectoryForCurrentUser.appendingPathComponent(
    "Library/LaunchAgents/" + label + ".plist")
  static let folder = home.appendingPathComponent("T3-Longyan")
  static let helper = home.appendingPathComponent("T3Longyan")
  static let marker = home.appendingPathComponent(".installer-060")
  static let source = URL(fileURLWithPath: "/Applications/T3 Code (Beta).app/Contents/Resources")
  static func hash(_ d: Data) -> String {
    SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
  }
  static func mkdir(_ dir: URL) throws {
    try fm.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }
  static func render(to dir: URL, resources: URL, pair: [String]) throws {
    guard pair.count == 2, pair.allSatisfy({ $0.count == 64 && $0.allSatisfy { $0.isHexDigit } })
    else { throw SetupFailure.damaged }
    let archive = source.appendingPathComponent("app.asar")
    guard let file = try? Data(contentsOf: archive, options: .mappedIfSafe),
      hash(file) == "b3633a09e93a6f227742043f82c797e49b1db2da704ef13492426ecf41ec80b2"
    else { throw SetupFailure.version }
    func int(_ offset: Int) -> Int {
      file[offset..<offset + 4].reversed().reduce(0) { $0 * 256 + Int($1) }
    }
    let base = 8 + int(4)
    typealias Obj = [String: Any]
    var tree = try JSONSerialization.jsonObject(with: file[16..<16 + int(12)]) as? Obj
    for key in ["apps", "server", "dist", "client"] {
      tree = (tree?["files"] as? Obj)?[key] as? Obj
    }
    let ops = try JSONDecoder().decode(
      [String: [[String]]].self,
      from: Data(contentsOf: resources.appendingPathComponent("recipe.json")))
    let adapter = try String(
      contentsOf: resources.appendingPathComponent("longyan.js"), encoding: .utf8
    )
    .replacingOccurrences(of: "AUTH_TOKEN", with: pair[0]).replacingOccurrences(
      of: "PROOF_TOKEN", with: pair[1])
    var patched = 0
    func copy(_ entry: Obj, _ rel: String) throws {
      let dest = dir.appendingPathComponent(rel)
      if let children = entry["files"] as? [String: Obj] {
        try mkdir(dest)
        for (name, child) in children {
          guard name != "..", !name.contains("/") else { throw SetupFailure.damaged }
          try copy(child, rel.isEmpty ? name : rel + "/" + name)
        }
        return
      }
      var data: Data
      if entry["unpacked"] as? Bool == true {
        data = try Data(
          contentsOf: source.appendingPathComponent(
            "app.asar.unpacked/apps/server/dist/client/" + rel))
      } else {
        guard let pos = Int(entry["offset"] as? String ?? ""), let size = entry["size"] as? Int
        else { throw SetupFailure.damaged }
        data = file.subdata(in: base + pos..<base + pos + size)
      }
      guard let digest = (entry["integrity"] as? Obj)?["hash"] as? String, hash(data) == digest
      else { throw SetupFailure.damaged }
      if let changes = ops[dest.lastPathComponent] {
        var js = String(decoding: data, as: UTF8.self)
        if rel.hasPrefix("assets/readAloud-") {
          guard let start = js.range(of: "function Pn(e,t,n,r){if(!(`speechSynthesis`"),
            let end = js.range(of: "var Fn=[", range: start.upperBound..<js.endIndex)
          else { throw SetupFailure.damaged }
          js.replaceSubrange(start.lowerBound..<end.lowerBound, with: adapter)
        }
        for op in changes {
          guard op.count == 2, js.contains(op[0]) else { throw SetupFailure.damaged }
          js = js.replacingOccurrences(of: op[0], with: op[1])
        }
        data = Data(js.utf8)
        patched += 1
      }
      try data.write(to: dest)
    }
    guard let tree else { throw SetupFailure.damaged }
    try copy(tree, "")
    guard patched == 3, fm.fileExists(atPath: dir.appendingPathComponent("index.html").path) else {
      throw SetupFailure.damaged
    }
  }
  static func launch(_ args: [String]) throws -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    try p.run()
    p.waitUntilExit()
    return p.terminationStatus == 0
  }
  static func install() throws {
    guard let resources = Bundle.main.resourceURL else { throw SetupFailure.config }
    try mkdir(home)
    try mkdir(plist.deletingLastPathComponent())
    guard ![folder, plist, helper, marker].contains(where: { fm.fileExists(atPath: $0.path) }),
      try !launch(["print", domain + "/" + label])
    else { throw SetupFailure.busy }
    let stage = home.appendingPathComponent(UUID().uuidString)
    try mkdir(stage)
    defer { try? fm.removeItem(at: stage) }
    let pairFile = home.appendingPathComponent("pair")
    let pair: [String]
    if fm.fileExists(atPath: pairFile.path) {
      pair = try String(contentsOf: pairFile, encoding: .utf8).split(separator: "\n").map(
        String.init)
    } else {
      pair = (0..<2).map { _ in SymmetricKey(size: .bits256).withUnsafeBytes { hash(Data($0)) } }
      try Data(pair.joined(separator: "\n").utf8).write(to: pairFile, options: .withoutOverwriting)
      try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: pairFile.path)
    }
    let client = stage.appendingPathComponent("client")
    try render(to: client, resources: resources, pair: pair)
    let config: [String: Any] = [
      "Label": label, "ProgramArguments": [helper.path], "ThrottleInterval": 1,
      "Sockets": [
        "Voice": [
          "SockFamily": "IPv4", "SockType": "stream", "SockNodeName": "127.0.0.1",
          "SockServiceName": "49873",
        ]
      ],
    ]
    let xml = try PropertyListSerialization.data(fromPropertyList: config, format: .xml, options: 0)
    var created = [URL]()
    do {
      try fm.copyItem(at: resources.appendingPathComponent("T3Longyan"), to: helper)
      created.append(helper)
      try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
      try fm.moveItem(at: client, to: folder)
      created.append(folder)
      try xml.write(to: plist, options: .withoutOverwriting)
      created.append(plist)
      try Data(hash(xml).utf8).write(to: marker, options: .withoutOverwriting)
      created.append(marker)
      guard try launch(["bootstrap", domain, plist.path]) else { throw SetupFailure.launch }
    } catch {
      for url in created.reversed() { try? fm.removeItem(at: url) }
      throw error
    }
  }
  static func disable() throws {
    guard let saved = try? String(contentsOf: marker, encoding: .utf8),
      try saved == hash(Data(contentsOf: plist))
    else { throw SetupFailure.removal }
    if try launch(["print", domain + "/" + label]) {
      guard try launch(["bootout", domain + "/" + label]) else { throw SetupFailure.launch }
    }
    for url in [plist, helper, folder, marker] where fm.fileExists(atPath: url.path) {
      try fm.trashItem(at: url, resultingItemURL: nil)
    }
  }
}
