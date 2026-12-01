import Foundation
import LMBCore
import LMBDaemonKit

let args = Array(CommandLine.arguments.dropFirst())
let client = SocketClient()

func printJSON(_ v: JSONValue?) {
    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
    if let v, let d = try? e.encode(v) { print(String(decoding: d, as: UTF8.self)) }
}

func call(_ c: Command, _ a: JSONValue? = nil) {
    do { printJSON(try client.send(c, a)) }
    catch { FileHandle.standardError.write("hata: \(error)\n".data(using: .utf8)!); exit(1) }
}

func localProbe() async {
    guard getuid() == 0 else { print("yerel probe için sudo gerekli"); exit(1) }
    for b: ChargeBackend in [NativeLimitBackend(dryRun: false), LegacySMCBackend(), AdapterCutoffBackend(), LEDController()] {
        print("\(b.id.rawValue): \(await b.probe().label)")
    }
}

let usage = """
kullanım: lmbctl <komut>
  status                       daemon durumu (JSON)
  probe [--local]              backend'leri yeniden test et (--local: daemon'suz, sudo)
  reset [--force]              güvenli varsayılana dön (--force: daemon'suz, sudo)
  limit <20-100>               şarj limitini ayarla
  led auto|green|off           MagSafe LED modu
  topup | topup-cancel
  discharge | discharge-stop
  calibrate | calibrate-cancel
  logs [satır]
  version
  debug force-verify-fail
  smc-dump [--all] | smc-test KEY HEX [--hold sn] | native | native-test
"""

switch args.first {
case "status": call(.status)
case "version": call(.version)
case "probe":
    if args.contains("--local") { await localProbe() } else { call(.probe) }
case "reset":
    if args.contains("--force") {
        guard getuid() == 0 else { print("reset --force için sudo gerekli"); exit(1) }
        if (try? client.send(.safeReset)) != nil { print("daemon üzerinden sıfırlandı") }
        else { await SafeReset.standalone(); print("yerel SafeReset uygulandı") }
    } else { call(.safeReset) }
case "limit":
    guard let v = args[safe: 1].flatMap(Int.init) else { print(usage); exit(1) }
    do {
        guard var s = try client.send(.getSettings)?.to(Settings.self) else { exit(1) }
        s.chargeLimit = v; s.limitEnabled = true
        call(.setSettings, try JSONValue.from(s))
    } catch { print("hata: \(error)"); exit(1) }
case "led":
    let map: [String: LEDMode] = ["auto": .auto, "green": .greenAtLimit, "off": .off]
    guard let m = args[safe: 1].flatMap({ map[$0] }) else { print("lmbctl led auto|green|off"); exit(1) }
    do {
        guard var s = try client.send(.getSettings)?.to(Settings.self) else { exit(1) }
        s.ledMode = m
        call(.setSettings, try JSONValue.from(s))
    } catch { print("hata: \(error)"); exit(1) }
case "topup": call(.startTopUp)
case "topup-cancel": call(.cancelTopUp)
case "discharge": call(.startDischarge)
case "discharge-stop": call(.stopDischarge)
case "calibrate": call(.startCalibration)
case "calibrate-cancel": call(.cancelCalibration)
case "logs":
    if let d = try? client.send(.logs, .object(["lines": .number(Double(args[safe: 1].flatMap(Int.init) ?? 200))])),
       case .array(let lines) = d { lines.compactMap(\.string).forEach { print($0) } }
case "debug" where args[safe: 1] == "force-verify-fail": call(.debugForceVerifyFail)
case "smc-dump": await Diag.smcDump(all: args.contains("--all"))
case "smc-test" where args.count >= 3:
    let hold = args.firstIndex(of: "--hold").flatMap { Double(args[safe: $0 + 1] ?? "") } ?? 5
    await Diag.smcTest(key: args[1], hex: args[2], hold: hold)
case "led-test": await Diag.ledTest()
case "native": Diag.native()
case "native-test": Diag.nativeTest()
default: print(usage)
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
