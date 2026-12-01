import AppKit
import SwiftUI

// --render-tabs <klasör>: her Ayarlar sekmesini ekran dışı PNG'ye çizer (kalıcı uyarı doğrulaması)
@MainActor
enum RenderCheck {
    static func runIfRequested() {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--render-tabs"), i + 1 < a.count else { return }
        let dir = a[i + 1]
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        Task { @MainActor in
            await AppModel.shared.refresh()
            for t in 0..<8 {
                let host = NSHostingView(rootView: SettingsRoot(tab: t).environment(AppModel.shared))
                let win = NSWindow(contentRect: NSRect(x: -4000, y: 0, width: 640, height: 640), styleMask: [.titled], backing: .buffered, defer: false)
                win.contentView = host
                win.setFrame(NSRect(x: -4000, y: 0, width: 640, height: host.fittingSize.height + 28), display: true)
                win.orderFrontRegardless()
                try? await Task.sleep(for: .milliseconds(900))
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/tab\(t).png"))
                }
                win.orderOut(nil)
            }
            exit(0)
        }
    }
}
