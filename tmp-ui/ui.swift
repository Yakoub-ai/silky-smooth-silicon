import AppKit
import ApplicationServices
// ui dump <process> | ui press <process> <name> | ui side <process> <name>
let a = CommandLine.arguments
func attr(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
func str(_ e: AXUIElement, _ k: String) -> String { attr(e, k) as? String ?? "" }
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
func frame(_ e: AXUIElement) -> CGRect {
  var p = CGPoint.zero, s = CGSize.zero
  if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
  if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
  return CGRect(origin: p, size: s)
}
func texts(_ e: AXUIElement, _ depth: Int = 0) -> [String] {
  [str(e, "AXTitle"), str(e, "AXDescription"), str(e, "AXValue")].filter { !$0.isEmpty } + (depth < 3 ? kids(e).flatMap { texts($0, depth + 1) } : [])
}
var all: [(AXUIElement, Int)] = []
func walk(_ e: AXUIElement, _ d: Int) { guard d < 40, all.count < 5000 else { return }; all.append((e, d)); kids(e).forEach { walk($0, d + 1) } }
func click(_ p: CGPoint) {
  for (t, w) in [(CGEventType.mouseMoved, 0.2), (.leftMouseDown, 0.08), (.leftMouseUp, 0.1)] {
    CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); Thread.sleep(forTimeInterval: w)
  }
}
let info = CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
let running = NSWorkspace.shared.runningApplications.first { $0.executableURL?.lastPathComponent == a[2] || $0.localizedName == a[2] }
guard let pid = running?.processIdentifier ?? (info.first { $0[kCGWindowOwnerName as String] as? String == a[2] }?[kCGWindowOwnerPID as String] as? pid_t) else { print("NO PROCESS \(a[2]) trusted=\(AXIsProcessTrusted())"); exit(0) }
let app = AXUIElementCreateApplication(pid)
for w in attr(app, "AXWindows") as? [AXUIElement] ?? [] { walk(w, 0) }
if a[1] == "dump" {
  print("trusted=\(AXIsProcessTrusted()) elements=\(all.count)")
  for (e, d) in all { let t = [str(e, "AXTitle"), str(e, "AXDescription"), "\(attr(e, "AXValue") ?? "" as AnyObject)"].filter { !$0.isEmpty }; if !t.isEmpty { print(String(repeating: " ", count: min(d, 12)) + str(e, "AXRole"), t.joined(separator: " | ").prefix(160)) } }
  exit(0)
}
let want = a[3], press = a[1] == "press"
let roles: Set<String> = press ? ["AXButton", "AXCheckBox", "AXSwitch"] : ["AXStaticText"]
var hits = all.map(\.0).filter { roles.contains(str($0, "AXRole")) && texts($0).contains { $0 == want || (want.hasSuffix("*") && $0.hasPrefix(want.dropLast())) } }
if a[1] == "side" { hits.sort { frame($0).minX < frame($1).minX } }
// dialogs are walked last or first depending on the system: prefer the one asked for
if a.count > 4, a[4] == "last" { hits.reverse() }
guard let e = hits.first else { print("NOT FOUND \(want) (elements \(all.count), trusted \(AXIsProcessTrusted()))"); exit(0) }
let f = frame(e)
click(CGPoint(x: f.midX, y: f.midY))
print("clicked \(want) at \(Int(f.midX)),\(Int(f.midY)) enabled=\(attr(e, "AXEnabled") ?? "?" as AnyObject)")
