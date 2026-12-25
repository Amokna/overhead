#if canImport(AVFoundation)
import AVFoundation
import XCTest

final class MusicTests: XCTestCase {
    /// Exactly 8 bars at 92 beats per minute, so the beat carries over when it loops.
    func testApplesPlayerOpensTheLoop() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../Overhead/Resources/KittyPaws.flac")
        XCTAssertEqual(try AVAudioPlayer(contentsOf: file).duration, 32 * 60 / 92, accuracy: 0.01)
    }
}
#endif
