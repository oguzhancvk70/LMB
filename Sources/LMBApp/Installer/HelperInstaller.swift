import AppKit
import Foundation
import LMBCore
import ServiceManagement

enum HelperInstaller {
    static var resources: String { Bundle.main.resourcePath ?? "" }

    static func quoted(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    @MainActor
    static func runAdmin(_ command: String) -> String? {
        let src = "do shell script \"\(command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\" with administrator privileges"
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let err { return (err[NSAppleScript.errorMessage] as? String) ?? "\(err)" }
        return nil
    }

    @MainActor
    static func install(cliLink: Bool) -> String? {
        let script = resources + "/install-helper.sh"
        guard FileManager.default.fileExists(atPath: script) else { return "install-helper.sh bulunamadı (uygulama paketinden çalıştır)" }
        return runAdmin("\(quoted(script)) \(getuid())\(cliLink ? " --cli" : "")")
    }

    static var isInstalled: Bool { FileManager.default.fileExists(atPath: LMB.daemonPlistPath) }

    @MainActor
    static func uninstallAll(purge: Bool) -> String? {
        let script = resources + "/uninstall-helper.sh"
        if let e = runAdmin("\(quoted(script))\(purge ? " --purge" : "")") { return e }
        LoginItem.set(false)
        return nil
    }
}

enum LoginItem {
    static let agentLabel = "com.oguzhancevik.lmb.login"
    static var agentPath: String { NSHomeDirectory() + "/Library/LaunchAgents/\(agentLabel).plist" }

    static var enabled: Bool {
        SMAppService.mainApp.status == .enabled || FileManager.default.fileExists(atPath: agentPath)
    }

    static func set(_ on: Bool) {
        if on {
            do { try SMAppService.mainApp.register(); return } catch {}
            let plist: [String: Any] = ["Label": agentLabel, "ProgramArguments": ["/usr/bin/open", "-a", Bundle.main.bundlePath], "RunAtLoad": true]
            try? FileManager.default.createDirectory(atPath: (agentPath as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            (plist as NSDictionary).write(toFile: agentPath, atomically: true)
        } else {
            try? SMAppService.mainApp.unregister()
            try? FileManager.default.removeItem(atPath: agentPath)
        }
    }
}
