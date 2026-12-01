import Foundation
import LMBCore
import LMBDaemonKit

let dryRun = CommandLine.arguments.contains("--dry-run")
setvbuf(stdout, nil, _IOLBF, 0)
guard getuid() == 0 else {
    FileHandle.standardError.write("lmbd root olarak çalışmalı (sudo lmbd --dry-run)\n".data(using: .utf8)!)
    exit(1)
}
Log.enableFile(dryRun ? "/Library/Logs/LMB/lmbd.dryrun.log" : LMB.logPath)
Log.echo = dryRun || CommandLine.arguments.contains("--verbose")

let daemon = Daemon(dryRun: dryRun)
let events = PowerEvents()
events.onWillSleep = { await daemon.tick(.willSleep) }
events.onDidWake = { await daemon.tick(.didWake) }
events.onPowerSourceChange = { Task { await daemon.tick(.tick) } }

let server = SocketServer(allowedUID: { ConfigStore.ownerUID() ?? ProcessInfo.processInfo.environment["SUDO_UID"].flatMap { uid_t($0) } }, handler: { await daemon.handle($0) })

var sources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    s.setEventHandler { @Sendable in
        Task.detached {
            await daemon.shutdown()
            server.stop()
            exit(0)
        }
    }
    s.resume()
    sources.append(s)
}

Task {
    await daemon.start()
    do { try server.start() } catch { Log.error("socket başlatılamadı: \(error)"); exit(2) }
    events.start()
    Task { while true { try? await Task.sleep(for: .seconds(5)); await daemon.refreshLED() } }
    while true {
        try? await Task.sleep(for: .seconds(30))
        await daemon.tick(.tick)
    }
}
CFRunLoopRun()
