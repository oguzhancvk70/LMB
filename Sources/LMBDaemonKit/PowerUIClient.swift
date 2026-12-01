import Foundation
import LMBCore

public final class PowerUIClient: @unchecked Sendable {
    public static let shared = PowerUIClient()
    private let client: NSObject?
    private let lock = NSLock()

    private typealias InitF = @convention(c) (AnyObject, Selector, NSString) -> AnyObject
    private typealias BoolF = @convention(c) (AnyObject, Selector) -> Bool
    private typealias U8E = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> UInt8
    private typealias QE = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> UInt64
    private typealias OE = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> AnyObject?
    private typealias SetF = @convention(c) (AnyObject, Selector, UInt8, UnsafeMutablePointer<NSError?>?) -> Bool
    private typealias BE = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> Bool

    public enum Failure: Error, CustomStringConvertible {
        case unavailable, refused(String), outOfRange(Int)
        public var description: String {
            switch self {
            case .unavailable: return "PowerUISmartChargeClient bulunamadı"
            case .refused(let s): return "PowerUI reddetti: \(s)"
            case .outOfRange(let v): return "\(v) geçersiz (80–100)"
            }
        }
    }

    private init() {
        _ = dlopen("/System/Library/PrivateFrameworks/PowerUI.framework/Versions/A/PowerUI", RTLD_NOW)
        guard let cls = NSClassFromString("PowerUISmartChargeClient") as? NSObject.Type else { client = nil; return }
        let sel = NSSelectorFromString("initWithClientName:")
        let raw = cls.perform(NSSelectorFromString("alloc")).takeUnretainedValue()
        guard raw.responds(to: sel) else { client = nil; return }
        client = unsafeBitCast(raw.method(for: sel), to: InitF.self)(raw, sel, "com.oguzhancevik.lmb" as NSString) as? NSObject
    }

    private func fn<T>(_ name: String, _ type: T.Type) -> (NSObject, Selector, T)? {
        guard let c = client else { return nil }
        let s = NSSelectorFromString(name)
        guard c.responds(to: s) else { return nil }
        return (c, s, unsafeBitCast(c.method(for: s), to: type))
    }

    public var isAvailable: Bool { client != nil }

    public var isSupported: Bool {
        lock.withLock { guard let (c, s, f) = fn("isMCLSupported", BoolF.self) else { return false }; return f(c, s) }
    }

    public func isEnabled() -> Bool? {
        lock.withLock {
            guard let (c, s, f) = fn("isMCLCurrentlyEnabled:", QE.self) else { return nil }
            var e: NSError?
            let r = f(c, s, &e)
            return e == nil ? r != 0 : nil
        }
    }

    // 0 kapalı, 1 açık, 3 geçici kapalı ("Şimdi Tam Şarj Et")
    public func state() -> UInt64? {
        lock.withLock {
            guard let (c, s, f) = fn("isMCLCurrentlyEnabled:", QE.self) else { return nil }
            var e: NSError?
            let r = f(c, s, &e)
            return e == nil ? r : nil
        }
    }

    public func temporarilyDisable() -> Bool {
        lock.withLock {
            guard let (c, s, f) = fn("temporarilyDisableMCL:", BE.self) else { return false }
            var e: NSError?
            return f(c, s, &e)
        }
    }

    public func enable() -> Bool {
        lock.withLock {
            guard let (c, s, f) = fn("enableMCL:", BE.self) else { return false }
            var e: NSError?
            return f(c, s, &e)
        }
    }

    public func limit() throws -> Int {
        try lock.withLock {
            guard let (c, s, f) = fn("getMCLLimitWithError:", U8E.self) else { throw Failure.unavailable }
            var e: NSError?
            let v = f(c, s, &e)
            if let e { throw Failure.refused(e.localizedDescription) }
            return Int(v)
        }
    }

    public func availableLimits() -> [Int] {
        lock.withLock {
            guard let (c, s, f) = fn("availableChargeLimitsWithError:", OE.self) else { return [] }
            var e: NSError?
            return (f(c, s, &e) as? [NSNumber])?.map(\.intValue) ?? []
        }
    }

    public func setLimit(_ v: Int) throws {
        guard (80...100).contains(v) else { throw Failure.outOfRange(v) }
        try lock.withLock {
            guard let (c, s, f) = fn("setMCLLimit:error:", SetF.self) else { throw Failure.unavailable }
            var e: NSError?
            if !f(c, s, UInt8(v), &e) { throw Failure.refused(e?.localizedDescription ?? "false") }
        }
    }
}
