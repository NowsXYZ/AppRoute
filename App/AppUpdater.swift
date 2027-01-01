import AppKit
import IOKit.pwr_mgt
import Sparkle
import SwiftUI

/// 自动升级(Sparkle):后台检查并下载,在没人用电脑时重启换上;退出应用时也会换上。
/// 重启会让接管中断几秒、断开现有连接,所以不在有人使用时自己重启。
@MainActor @Observable
final class AppUpdater: NSObject, SPUUpdaterDelegate {
    static let shared = AppUpdater()

    /// 已下载好、等重启的版本号。
    private(set) var readyVersion: String?
    private(set) var isAutomatic = true
    /// 开发构建不升级,否则会被线上版本换掉。
    #if DEBUG
    let isAvailable = false
    #else
    let isAvailable = true
    #endif

    @ObservationIgnored private var install: (() -> Void)?
    @ObservationIgnored private var idleWatch: Task<Void, Never>?
    @ObservationIgnored private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil
    )

    func start() {
        guard isAvailable else { return }
        controller.startUpdater()
        isAutomatic = controller.updater.automaticallyDownloadsUpdates
    }

    func setAutomatic(_ isOn: Bool) {
        controller.updater.automaticallyDownloadsUpdates = isOn
        isAutomatic = isOn
    }

    /// 已经下载好就直接重启换上,否则去检查。
    func checkOrInstall() {
        guard isAvailable else { return }
        if let install { install() } else { controller.checkForUpdates(nil) }
    }

    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        install = immediateInstallHandler
        readyVersion = item.displayVersionString
        idleWatch?.cancel()
        idleWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self, !Task.isCancelled else { return }
                if self.isAutomatic, Self.canRestart(idleSeconds: Self.idleSeconds, isScreenInUse: Self.isScreenInUse) { self.install?() }
            }
        }
        return true
    }

    /// 键盘鼠标 10 分钟没动,也没有视频或会议让屏幕保持常亮。
    static func canRestart(idleSeconds: TimeInterval, isScreenInUse: Bool) -> Bool {
        idleSeconds >= 600 && !isScreenInUse
    }

    private static var idleSeconds: TimeInterval {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    /// 读不到时当作正在使用。
    private static var isScreenInUse: Bool {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let levels = status?.takeRetainedValue() as? [String: Int] else { return true }
        return (levels["PreventUserIdleDisplaySleep"] ?? 0) > 0
    }
}

/// 「检查更新…」;下载好之后变成「重启并升级」。
struct UpdateButton: View {
    private let updater = AppUpdater.shared

    var body: some View {
        Button { updater.checkOrInstall() } label: {
            if let version = updater.readyVersion { Text("重启并升级到 \(version)") } else { Text("检查更新…") }
        }
        .disabled(!updater.isAvailable)
    }
}
