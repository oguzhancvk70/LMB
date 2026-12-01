import Foundation
import LMBCore

public enum SafeReset {
    public static func run(backends: [ChargeBackend], assertion: SleepAssertion?) async {
        Log.info("SafeReset başladı")
        let order: [BackendID] = [.adapterCutoff, .legacySMC, .led, .native]
        for id in order { for b in backends where b.id == id { await b.resetToSafeDefaults() } }
        assertion?.set(false, reason: "")
        Log.info("SafeReset bitti")
    }

    public static func standalone() async {
        let native = NativeLimitBackend(dryRun: false)
        native.originalLimit.value = ConfigStore().load().runtime.originalNativeLimit
        await run(backends: [AdapterCutoffBackend(), LegacySMCBackend(), LEDController(), native], assertion: nil)
    }
}
