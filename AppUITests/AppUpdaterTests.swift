import Testing
@testable import approute

@MainActor @Suite("Updater") struct AppUpdaterTests {
    @Test("restarts for an update only when nobody is using the Mac") func idle() {
        #expect(AppUpdater.canRestart(idleSeconds: 600, isScreenInUse: false))
        #expect(!AppUpdater.canRestart(idleSeconds: 599, isScreenInUse: false))
        #expect(!AppUpdater.canRestart(idleSeconds: 3600, isScreenInUse: true))
    }

    @Test("development builds never update themselves") func development() {
        #expect(!AppUpdater.shared.isAvailable)
    }
}
