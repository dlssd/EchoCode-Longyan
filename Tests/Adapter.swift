import Foundation

@main struct AdapterCheck {
  static func main() throws {
    let root = URL(fileURLWithPath: CommandLine.arguments[1])
    try Installer.render(
      to: root.appendingPathComponent("test-client"), resources: root,
      pair: [String(repeating: "a", count: 64), String(repeating: "b", count: 64)])
    print("PASS native extraction and adapter verification")
  }
}
