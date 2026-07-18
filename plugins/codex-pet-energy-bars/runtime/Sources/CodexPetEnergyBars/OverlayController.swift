import AppKit
import Foundation

final class OverlayController: NSObject, NSApplicationDelegate {
    static let dataRefreshInterval: TimeInterval = 60
    private static let staleSnapshotInterval: TimeInterval = 120
    static let petTrackingFramesPerSecond: Double = 60
    private let stateReader = CodexStateReader()
    private let petWindowTracker = CodexPetWindowTracker()
    private let appearancePreference = CodexAppearancePreference()
    private let tokenUsageReader = DailyTokenUsageReader()
    private let energyPackManager = EnergyPackManager()
    private var quotaClient: CodexAppServerClient?
    private var panel: NSPanel!
    private var overlayView: EnergyOverlayView!
    private var dataTimer: Timer?
    private var positionTimer: Timer?
    private var appearanceTimer: Timer?
    private var lastSnapshot: QuotaSnapshot?
    private var isRefreshingQuota = false
    private var isRefreshingDailyTokens = false
    private let mockSnapshot: QuotaSnapshot?

    override init() {
        let arguments = CommandLine.arguments
        if let weekIndex = arguments.firstIndex(of: "--mock-week-used"),
           arguments.indices.contains(weekIndex + 1),
           let weekUsed = Double(arguments[weekIndex + 1]) {
            mockSnapshot = QuotaSnapshot(
                weekly: QuotaWindow(usedPercent: weekUsed, windowDurationMins: 10080, resetsAt: nil),
                fetchedAt: Date()
            )
        } else {
            mockSnapshot = nil
        }
        if mockSnapshot == nil {
            quotaClient = try? CodexAppServerClient()
        }
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hidesOnDeactivate = false

        overlayView = EnergyOverlayView(frame: .zero)
        overlayView.colorConfiguration = EnergyColorConfiguration.load()
        panel.contentView = overlayView
        if let mockSnapshot {
            lastSnapshot = mockSnapshot
            overlayView.snapshot = mockSnapshot
            overlayView.dailyTokens = 1_230_000
        } else {
            refreshData()
        }
        refreshPosition()

        let trackingTimer = Timer(
            timeInterval: 1.0 / Self.petTrackingFramesPerSecond,
            repeats: true
        ) { [weak self] _ in
            self?.refreshPosition()
        }
        RunLoop.main.add(trackingTimer, forMode: .common)
        positionTimer = trackingTimer
        let refreshTimer = Timer(timeInterval: Self.dataRefreshInterval, repeats: true) { [weak self] _ in
            self?.refreshData()
        }
        RunLoop.main.add(refreshTimer, forMode: .common)
        dataTimer = refreshTimer

        refreshAppearancePreference()
        let appearanceTimer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            self?.refreshAppearancePreference()
        }
        RunLoop.main.add(appearanceTimer, forMode: .common)
        self.appearanceTimer = appearanceTimer
    }

    func applicationWillTerminate(_ notification: Notification) {
        dataTimer?.invalidate()
        positionTimer?.invalidate()
        appearanceTimer?.invalidate()
    }

    private func refreshAppearancePreference() {
        DispatchQueue.global(qos: .utility).async { [appearancePreference] in
            _ = try? appearancePreference.ensureShadowlessPet()
        }
    }

    private func refreshPosition() {
        let windows = petWindowTracker.snapshots()
        guard
            let state = try? stateReader.read(windows: windows),
            state.isOpen,
            let anchor = state.anchor
        else {
            if panel.isVisible {
                panel.orderOut(nil)
            }
            return
        }
        let frame = OverlayGeometry.panelFrame(for: anchor)
        let petSize = NSSize(width: anchor.width, height: anchor.height)
        if overlayView.petSize != petSize {
            overlayView.petSize = petSize
        }
        if overlayView.frame.size != frame.size {
            overlayView.frame = NSRect(origin: .zero, size: frame.size)
        }
        if panel.frame != frame {
            panel.setFrame(frame, display: false)
        }
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    /// Keep both visible values on one cadence, but refresh them independently
    /// so a rate-limit network/authentication failure can never freeze Today.
    private func refreshData() {
        refreshDailyTokens()
        refreshQuota()
    }

    private func refreshDailyTokens() {
        guard mockSnapshot == nil, !isRefreshingDailyTokens else { return }
        isRefreshingDailyTokens = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let result = Result<Int64, Error> {
                try self.tokenUsageReader.read()
            }
            DispatchQueue.main.async {
                self.isRefreshingDailyTokens = false
                switch result {
                case .success(let dailyTokens):
                    self.overlayView.dailyTokens = dailyTokens
                case .failure(let error):
                    fputs("codex-pet-energy-bars: Could not refresh Today tokens: \(error.localizedDescription)\n", stderr)
                }
            }
        }
    }

    private func refreshQuota() {
        guard mockSnapshot == nil, !isRefreshingQuota else { return }
        isRefreshingQuota = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let quotaResult = Result<QuotaSnapshot, Error> {
                guard let quotaClient = self.quotaClient else {
                    throw QuotaError.launchFailed("could not initialize Codex quota client")
                }
                return try quotaClient.fetchRateLimits()
            }

            DispatchQueue.main.async {
                self.isRefreshingQuota = false
                switch quotaResult {
                case .success(let snapshot):
                    self.lastSnapshot = snapshot
                    self.overlayView.snapshot = snapshot
                    self.energyPackManager.apply(level: snapshot.energyLevel)
                case .failure(let error):
                    fputs("codex-pet-energy-bars: \(error.localizedDescription)\n", stderr)
                    if let snapshot = self.lastSnapshot,
                       !snapshot.isFresh(maxAge: Self.staleSnapshotInterval) {
                        self.lastSnapshot = nil
                        self.overlayView.snapshot = nil
                    }
                }
            }
        }
    }
}
