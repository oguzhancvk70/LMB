import Foundation
import IOKit
import IOKit.pwr_mgt
import IOKit.ps

public final class PowerEvents: @unchecked Sendable {
    public var onWillSleep: (@Sendable () async -> Void)?
    public var onDidWake: (@Sendable () async -> Void)?
    public var onPowerSourceChange: (@Sendable () -> Void)?
    private var rootPort: io_connect_t = 0
    private var notifyPort: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private var psSource: CFRunLoopSource?

    public init() {}

    public func start() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        rootPort = IORegisterForSystemPower(ctx, &notifyPort, { refcon, _, type, arg in
            guard let refcon else { return }
            let me = Unmanaged<PowerEvents>.fromOpaque(refcon).takeUnretainedValue()
            me.handle(type: type, arg: arg)
        }, &notifier)
        if let p = notifyPort {
            CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(p).takeUnretainedValue(), .defaultMode)
        }
        psSource = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<PowerEvents>.fromOpaque(ctx).takeUnretainedValue().onPowerSourceChange?()
        }, ctx)?.takeRetainedValue()
        if let s = psSource { CFRunLoopAddSource(CFRunLoopGetMain(), s, .defaultMode) }
    }

    private func runBlocking(_ f: (@Sendable () async -> Void)?) {
        guard let f else { return }
        let sem = DispatchSemaphore(value: 0)
        Task.detached { await f(); sem.signal() }
        _ = sem.wait(timeout: .now() + 8)
    }

    private func handle(type: UInt32, arg: UnsafeMutableRawPointer?) {
        let notificationID = Int(bitPattern: arg)
        switch type {
        case 0xE000_0270:
            IOAllowPowerChange(rootPort, notificationID)
        case 0xE000_0280:
            runBlocking(onWillSleep)
            IOAllowPowerChange(rootPort, notificationID)
        case 0xE000_0300:
            let f = onDidWake
            Task.detached { await f?() }
        default:
            break
        }
    }
}

public final class SleepAssertion: @unchecked Sendable {
    private var id: IOPMAssertionID = 0
    private let lock = NSLock()
    public init() {}

    public var held: Bool { lock.withLock { id != 0 } }

    public func set(_ on: Bool, reason: String) {
        lock.withLock {
            if on && id == 0 {
                IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString,
                                            IOPMAssertionLevel(kIOPMAssertionLevelOn), reason as CFString, &id)
            } else if !on && id != 0 {
                IOPMAssertionRelease(id)
                id = 0
            }
        }
    }
}
