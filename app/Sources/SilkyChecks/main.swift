import Foundation
import SilkyCore

var failures = 0
func check(_ name: String, _ condition: Bool) {
    if !condition { failures += 1; print("  FAIL  \(name)") }
}

// The text a MacBook Air prints: "lowpowermode" contains "powermode".
let air = PowerProfiles("Battery Power:\n lowpowermode         1\n sleep                1\nAC Power:\n Sleep On Power Button 1\n lowpowermode         0\n sleep                0\n")
check("air battery", air.mode(for: .battery, highPower: false) == .battery)
check("air awake on adapter is performance", air.mode(for: .ac, highPower: false) == .performance)
let pro = PowerProfiles("Battery Power:\n powermode            0\n sleep                1\nAC Power:\n powermode            2\n sleep                0 (sleep prevented by sharingd)\n")
check("pro adapter", pro.mode(for: .ac, highPower: true) == .performance)
check("pro battery", pro.mode(for: .battery, highPower: true) == .balanced)
let mini = PowerProfiles("AC Power:\n powermode 0\n sleep 0\n")
check("no battery profile", mini.mode(for: .battery, highPower: true) == nil)
check("automatic with High Power available is balanced", mini.mode(for: .ac, highPower: true) == .balanced)
check("empty text", PowerProfiles("").mode(for: .ac, highPower: true) == nil)

let caps = Capabilities("has_battery\t1\nhigh_power\t0\ngpu_limit\tunsupported\npermissions\toutdated\nclaude_days\tdefault\n")
check("capabilities", caps.hasBattery && !caps.highPower && !caps.gpuLimitAdjustable && caps.permissions == .outdated)
check("Claude default is 30 days", caps.claudeHistoryDays == 30)
check("no Claude", Capabilities("claude_days\tabsent").claudeHistoryDays == nil)
check("garbage capabilities", Capabilities("???\n\t\n").permissions == .off)

let items = CleanItem.parse("/a b/c\t2048\t1\tcaches\tT\tN\t\n/x\t10\t1\tprojects\tX\tN\tXcode\nbroken\n/y\tNaN\t1\tcaches\tT\tN\t\n")
check("rows parsed", items.count == 2)
check("spaces and size", items.first?.path == "/a b/c" && items.first?.bytes == 2_097_152)
check("a blocked item is never recommended", items.last?.recommended == false && items.last?.blocker == "Xcode")
let summary = CleanSummary("removed\t1024\t/a\t\nskipped\t0\t/b/Data\tQuit Xcode first\nfailed\t1\t/c\tIn use\n")
check("summary", summary.removed == 1 && summary.freedBytes == 1025 * 1024 && summary.problems.first == "Data: Quit Xcode first")
let trash = CleanSummary("trashed\t2048\t/a\t\nremoved\t1\t/b\t\n")
check("trashed files are not counted as freed", trash.trashed == 1 && trash.trashedBytes == 2_097_152 && trash.freedBytes == 1024 && trash.problems.isEmpty)
let personal = CleanItem.parse("/d/x.dmg\t5\t0\tfiles\tx.dmg\tN\t\n/d\t0\t0\tblocked\tDownloads\tN\t\n")
check("old files and blocked folders", personal.map(\.group) == [.files, .blocked])
check("spotlight", SpotlightFolder.parse("/a\tindexed\n/b\texcluded\n/c\tempty\n").map(\.isIndexed) == [true, false])

let apps = AppMemory.group([
    ("/Applications/Chrome.app/Contents/MacOS/Chrome", 100),
    ("/Applications/Chrome.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper", 300),
    ("/usr/local/bin/node", 200)
])
check("helpers count towards their app", apps.first?.name == "Chrome" && apps.first?.bytes == 400 && apps.first?.processes == 2)
check("background program", apps.last?.name == "node" && apps.last?.appPath == nil)

// Live readings on the Mac that runs the tests.
let now = Readings.current()
check("memory reading", now.memoryUsed > 0 && now.memoryUsed <= now.memoryTotal)
check("disk reading", now.diskFree > 0 && now.diskFree <= now.diskTotal)
check("battery reading", !now.hasBattery || (0...100).contains(now.batteryPercent))
check("app memory reading", !AppMemory.current().isEmpty)

// Large output on both pipes used to be able to hang the app.
let big = await Command.run("/bin/sh", ["-c", "yes | head -c 300000 >&2; yes | head -c 300000"])
check("large output", big.output.utf8.count == 300_000 && big.errorOutput.utf8.count == 300_000)
let echoed = await Command.run("/bin/cat", [], input: "héllo")
check("input", echoed.output == "héllo")
let missing = await Command.run("/no/such/program", [])
check("missing program", !missing.succeeded)

if CommandLine.arguments.contains("--print") { print(now); AppMemory.current().forEach { print($0.name, $0.bytes / 1_048_576, "MB") } }
print(failures == 0 ? "Swift checks passed" : "\(failures) Swift checks failed")
exit(failures == 0 ? 0 : 1)
