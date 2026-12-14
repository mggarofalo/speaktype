import AVFoundation
import CoreMedia
import os

/// One recording's audio as 16 kHz mono Float PCM (range -1...1) — the format
/// whisper.cpp consumes — built up while the recording is still running.
///
/// This is the seam for anything that wants live audio: the capture queue
/// appends, and any thread may read what has been captured so far. Stopping a
/// recording hands `samples()` straight to the engine instead of finalizing a
/// WAV file and decoding it again.
///
/// A live reader sees everything except the last few tens of milliseconds the
/// resampler is still holding; `finish()` releases those when recording stops.
///
/// Reads are safe from any thread at any time. `append` and `finish` must come
/// from one thread at a time (the capture queue), because the resampler
/// carries state from one buffer to the next.
nonisolated final class CapturedPCM: @unchecked Sendable {
    static let sampleRate: Double = 16000

    private let storage = OSAllocatedUnfairLock(initialState: [Float]())

    // Append-side state; see the threading note above.
    private var converter: AVAudioConverter?
    private var sourceFormat: AVAudioFormat?
    /// 16 kHz Float32 with the source's channel count; mixed to mono afterwards.
    private var resampledFormat: AVAudioFormat?

    // MARK: - Reading (any thread)

    var sampleCount: Int { storage.withLock { $0.count } }

    var duration: TimeInterval { Double(sampleCount) / Self.sampleRate }

    /// Everything captured so far.
    func samples() -> [Float] { storage.withLock { $0 } }

    /// The samples captured since index `start`, for readers that consume the
    /// recording incrementally. Empty when nothing new has arrived.
    func samples(from start: Int) -> [Float] {
        storage.withLock { start < $0.count ? Array($0[max(0, start)...]) : [] }
    }

    // MARK: - Appending (capture queue)

    /// Appends one capture buffer, resampling and downmixing as needed.
    func append(_ sampleBuffer: CMSampleBuffer) {
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let frames = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        guard frames > 0,
            let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)
        else { return }
        input.frameLength = frames
        guard
            CMSampleBufferCopyPCMDataIntoAudioBufferList(
                sampleBuffer, at: 0, frameCount: Int32(frames),
                into: input.mutableAudioBufferList) == noErr
        else { return }
        append(input)
    }

    func append(_ input: AVAudioPCMBuffer) {
        guard input.frameLength > 0 else { return }
        if sourceFormat != input.format {
            // First buffer, or the device format changed mid-recording. The
            // resampler's state is format-specific, so drain the old one and
            // start afresh.
            finish()
            sourceFormat = input.format
            resampledFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate,
                channels: input.format.channelCount, interleaved: false)
            converter = resampledFormat.flatMap { AVAudioConverter(from: input.format, to: $0) }
        }

        // One input buffer per call. `.noDataNow` (rather than end-of-stream)
        // keeps the resampler's filter state alive across calls, so buffer
        // boundaries stay click-free.
        var consumed = false
        convert(expectedFrames: input.frameLength, sourceRate: input.format.sampleRate) { status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return input
        }
    }

    /// Drains the audio the resampler is still holding back (tens of
    /// milliseconds for rates like 44.1 kHz). Call once when the recording
    /// stops, after the last `append`, or the end of the last word is lost.
    func finish() {
        guard let sourceFormat, converter != nil else { return }
        convert(expectedFrames: 0, sourceRate: sourceFormat.sampleRate) { status in
            status.pointee = .endOfStream
            return nil
        }
        // A converter that has seen end-of-stream is spent.
        converter = nil
        self.sourceFormat = nil
    }

    /// Runs the converter once and stores its output, mixed down to mono.
    private func convert(
        expectedFrames: AVAudioFrameCount, sourceRate: Double,
        input: (UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer?
    ) {
        guard let converter, let resampledFormat else { return }
        let ratio = Self.sampleRate / sourceRate
        // Headroom covers whatever the resampler was holding from earlier calls.
        let capacity = AVAudioFrameCount(Double(expectedFrames) * ratio) + 4096
        guard let output = AVAudioPCMBuffer(pcmFormat: resampledFormat, frameCapacity: capacity)
        else { return }

        var error: NSError?
        withoutActuallyEscaping(input) { input in
            _ = converter.convert(to: output, error: &error) { _, status in input(status) }
        }
        let frames = Int(output.frameLength)
        guard error == nil, frames > 0, let channels = output.floatChannelData else { return }

        // AVAudioConverter's own channel reduction keeps the first channel and
        // drops the rest; average instead so no input channel is lost.
        let channelCount = Int(resampledFormat.channelCount)
        var mono = [Float](UnsafeBufferPointer(start: channels[0], count: frames))
        if channelCount > 1 {
            for channel in 1..<channelCount {
                let source = channels[channel]
                for frame in 0..<frames { mono[frame] += source[frame] }
            }
            let scale = 1 / Float(channelCount)
            for frame in 0..<frames { mono[frame] *= scale }
        }
        let converted = mono
        storage.withLock { $0.append(contentsOf: converted) }
    }
}
