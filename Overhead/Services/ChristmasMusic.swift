import AVFoundation

/// Loops the Kitty Paws bells while the Christmas look is on. Nothing is loaded until then.
@MainActor
final class ChristmasMusic {
    private var player: AVAudioPlayer?

    /// Safe to call every second, which also brings the music back after a call or an alarm.
    func update(isWanted: Bool) {
        guard isWanted else {
            guard let player = player else { return }
            player.stop()
            self.player = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            return
        }
        if player == nil {
            guard let file = Bundle.main.url(forResource: "KittyPaws", withExtension: "flac"), let new = try? AVAudioPlayer(contentsOf: file) else { return }
            // Ambient: the silent switch mutes it, and it never stops anyone else's music.
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            new.numberOfLoops = -1
            new.volume = 0.5
            player = new
        }
        if player?.isPlaying == false { player?.play() }
    }
}
