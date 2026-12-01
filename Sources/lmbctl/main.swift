import Foundation
import LMBDaemonKit

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "smc-dump":
    await Diag.smcDump(all: args.contains("--all"))
case "smc-test" where args.count >= 3:
    let hold = args.firstIndex(of: "--hold").flatMap { Double(args[safe: $0 + 1] ?? "") } ?? 5
    await Diag.smcTest(key: args[1], hex: args[2], hold: hold)
case "native":
    Diag.native()
case "native-test":
    Diag.nativeTest()
default:
    print("kullanım: lmbctl smc-dump [--all] | smc-test KEY HEX [--hold sn] | native | native-test")
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
