#if canImport(LiveKit)
import AVFAudio
import Foundation
import LiveKit

/// Measures the own microphone on the device. Nothing of it is sent anywhere.
///
/// LiveKit delivers the processed sound in pieces of 10 ms, one after another on a queue
/// outside the audio thread. Only a sum is kept.
final class MicrophoneMeter: NSObject, AudioRenderer, @unchecked Sendable {
    private static let reportSeconds = 0.08

    private let report: @MainActor (Double) -> Void
    private var energy = 0.0
    private var frames = 0

    init(report: @escaping @MainActor (Double) -> Void) { self.report = report }

    func render(pcmBuffer: AVAudioPCMBuffer) {
        guard let samples = pcmBuffer.int16ChannelData?[0] else { return }
        for index in 0..<Int(pcmBuffer.frameLength) {
            let sample = Double(samples[index]) / 32_768
            energy += sample * sample
        }
        frames += Int(pcmBuffer.frameLength)
        guard Double(frames) >= pcmBuffer.format.sampleRate * Self.reportSeconds else { return }
        let rms = (energy / Double(frames)).squareRoot()
        energy = 0
        frames = 0
        DispatchQueue.main.async { [self] in MainActor.assumeIsolated { report(rms) } }
    }
}
#endif
