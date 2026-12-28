import AVFAudio
import Foundation

/// Plays silence while the room has voice.
///
/// iOS suspends an app in the background as soon as its audio stops, and LiveKit's audio
/// stops whenever nobody has a microphone open. Without this, a quiet minute with the phone
/// locked would cost the player the seat. It ends with voice.
///
/// Not safe for threads: `AudioSessionController` uses it on its own queue.
final class SilentOutput {
    private var engine: AVAudioEngine?

    func start() throws {
        let engine = engine ?? makeEngine()
        self.engine = engine
        if !engine.isRunning { try engine.start() }
    }

    func stop() {
        engine?.stop()
        engine = nil
    }

    private func makeEngine() -> AVAudioEngine {
        let engine = AVAudioEngine()
        let source = AVAudioSourceNode { isSilence, _, _, output in
            for buffer in UnsafeMutableAudioBufferListPointer(output) {
                guard let data = buffer.mData else { continue }
                memset(data, 0, Int(buffer.mDataByteSize))
            }
            isSilence.pointee = true
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: nil)
        return engine
    }
}
