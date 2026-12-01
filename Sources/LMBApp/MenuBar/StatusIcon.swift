import AppKit
import LMBCore
import SwiftUI

struct StatusIcon: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(nsImage: render())
            .task {
                if !model.onboardingDone {
                    try? await Task.sleep(for: .milliseconds(600))
                    openWindow(id: "onboarding")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
    }

    var fg: Color { menuBarIsDark ? .white : .black }

    var menuBarIsDark: Bool {
        let a = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return scheme == .dark || a == .darkAqua || NSStatusBar.system.isDarkMenuBar
    }

    @MainActor
    func render() -> NSImage {
        let s = model.status
        let pct = s?.snapshot?.percent ?? 0
        let view = HStack(spacing: 3) {
            ZStack(alignment: .topTrailing) {
                BatteryGlyph(percent: pct, charging: s?.snapshot?.isCharging ?? false, cutout: menuBarIsDark ? .black : .white)
                    .frame(width: 24, height: 12)
                Circle()
                    .fill(Display.modeColor(s))
                    .frame(width: 6, height: 6)
                    .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 0.5))
                    .offset(x: 3, y: -3)
                if s?.verifier == .limitNotEnforced || !model.connected {
                    Text("!").font(.system(size: 9, weight: .black)).foregroundStyle(.red).offset(x: -8, y: -1)
                }
            }
            if model.showPercent, s != nil {
                Text("\(pct)%").font(.system(size: 11, weight: .medium)).monospacedDigit()
            }
        }
        .foregroundStyle(fg)
        .environment(\.colorScheme, scheme)
        .padding(.vertical, 2)
        let r = ImageRenderer(content: view)
        r.scale = NSScreen.main?.backingScaleFactor ?? 2
        let img = r.nsImage ?? NSImage(systemSymbolName: "battery.75percent", accessibilityDescription: "LMB")!
        img.isTemplate = false
        return img
    }
}

struct BatteryGlyph: View {
    let percent: Int
    let charging: Bool
    let cutout: Color

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 3, h = g.size.height
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).stroke(lineWidth: 1).frame(width: w, height: h)
                RoundedRectangle(cornerRadius: 1.5)
                    .frame(width: max(1, (w - 4) * CGFloat(min(max(percent, 0), 100)) / 100), height: h - 4)
                    .padding(.leading, 2)
                Rectangle().frame(width: 2, height: h / 2.5).offset(x: w + 0.5)
                if charging {
                    Image(systemName: "bolt.fill").font(.system(size: 7)).frame(width: w)
                        .foregroundStyle(cutout)
                }
            }
        }
    }
}

extension NSStatusBar {
    var isDarkMenuBar: Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }
}
