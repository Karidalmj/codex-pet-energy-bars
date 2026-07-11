import AppKit
import Foundation

final class OverlayController: NSObject, NSApplicationDelegate {
    private static let quotaRefreshInterval: TimeInterval = 60
    private static let staleSnapshotInterval: TimeInterval = 120
    static let petTrackingFramesPerSecond: Double = 60
    private let stateReader = CodexStateReader()
    private let tokenUsageReader = DailyTokenUsageReader()
    private let energyPackManager = EnergyPackManager()
    private var quotaClient: CodexAppServerClient?
    private var panel: NSPanel!
    private var overlayView: EnergyOverlayView!
    private var quotaTimer: Timer?
    private var positionTimer: Timer?
    private var lastSnapshot: QuotaSnapshot?
    private var isRefreshingQuota = false
    private let mockSnapshot: QuotaSnapshot?

    override init() {
        let arguments = CommandLine.arguments
        if let fiveIndex = arguments.firstIndex(of: "--mock-5h-used"),
           arguments.indices.contains(fiveIndex + 1),
           let fiveUsed = Double(arguments[fiveIndex + 1]) {
            let weekUsed: Double
            if let weekIndex = arguments.firstIndex(of: "--mock-week-used"),
               arguments.indices.contains(weekIndex + 1) {
                weekUsed = Double(arguments[weekIndex + 1]) ?? 40
            } else {
                weekUsed = 40
            }
            mockSnapshot = QuotaSnapshot(
                fiveHour: QuotaWindow(usedPercent: fiveUsed, windowDurationMins: 300, resetsAt: nil),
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
            refreshQuota()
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
        quotaTimer = Timer.scheduledTimer(withTimeInterval: Self.quotaRefreshInterval, repeats: true) { [weak self] _ in
            self?.refreshQuota()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        quotaTimer?.invalidate()
        positionTimer?.invalidate()
    }

    private func refreshPosition() {
        guard let state = try? stateReader.read(), state.isOpen, let anchor = state.anchor else {
            panel.orderOut(nil)
            return
        }
        let frame = OverlayGeometry.panelFrame(for: anchor)
        overlayView.petSize = NSSize(width: anchor.width, height: anchor.height)
        overlayView.frame = NSRect(origin: .zero, size: frame.size)
        panel.setFrame(frame, display: false)
        panel.orderFrontRegardless()
    }

    private func refreshQuota() {
        guard mockSnapshot == nil, !isRefreshingQuota else { return }
        isRefreshingQuota = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let dailyTokens = try? self.tokenUsageReader.read()
            let quotaResult = Result<QuotaSnapshot, Error> {
                guard let quotaClient = self.quotaClient else {
                    throw QuotaError.launchFailed("could not initialize Codex quota client")
                }
                return try quotaClient.fetchRateLimits()
            }

            DispatchQueue.main.async {
                self.isRefreshingQuota = false
                if let dailyTokens {
                    self.overlayView.dailyTokens = dailyTokens
                }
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
