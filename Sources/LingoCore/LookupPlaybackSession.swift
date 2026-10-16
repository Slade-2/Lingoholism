/// A lookup owns a temporary pause, never the user's later playback choices.
public struct LookupPlaybackSession {
    private var pending: (mediaID: String?,wasPlaying: Bool,revision: Int)?
    public init() {}
    /// Replacing a word transfers the same pause without an audible play/pause pulse.
    public mutating func begin(enabled: Bool,mediaID: String?,playing: Bool,manualRevision: Int) -> Bool {
        guard enabled else { pending=nil;return false }
        if pending?.mediaID != mediaID || pending?.revision != manualRevision {
            pending=(mediaID,playing,manualRevision)
        }
        return playing
    }
    public mutating func end(mediaID: String?,manualRevision: Int,withinPlayer: Bool) -> Bool {
        defer { pending=nil }
        guard let pending else { return false }
        return withinPlayer && pending.mediaID == mediaID && pending.wasPlaying && pending.revision == manualRevision
    }
}
