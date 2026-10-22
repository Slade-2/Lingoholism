import Combine
import Foundation

/// Observable presentation of the shared playback clock. No independent player/timer.
@MainActor public final class PlaybackControlState: ObservableObject {
    @Published public private(set) var position=0.0
    @Published public private(set) var rateText="1x"
    public var rateAccessibilityLabel: String { "播放速度 "+rateText }
    private let coordinator: PlaybackCoordinator
    private var observations: Set<AnyCancellable>=[]
    public init(coordinator: PlaybackCoordinator) {
        self.coordinator=coordinator
        coordinator.clock.$position.sink { [weak self] in self?.position=$0 }.store(in:&observations)
        coordinator.$rate.sink { [weak self] in self?.rateText=String(format:"%.2gx",$0) }.store(in:&observations)
    }
    // Every slider value commits to the existing coordinator. A missing/cancelled
    // editing-end callback cannot leave presentation latched to a stale drag target.
    public func setPosition(_ value: Double) { coordinator.seek(value) }
    public func editingChanged(_ editing: Bool) { if !editing { coordinator.flush() } }
}
