import AVFoundation
import XCTest

@testable import speaktype

final class CapturedPCMTests: XCTestCase {
    private func buffer(
        rate: Double, channels: UInt32 = 1, frames: Int, _ value: (_ channel: Int, _ frame: Int) -> Float
    ) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: channels,
            interleaved: false)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
        buffer.frameLength = AVAudioFrameCount(frames)
        for channel in 0..<Int(channels) {
            for frame in 0..<frames {
                buffer.floatChannelData![channel][frame] = value(channel, frame)
            }
        }
        return buffer
    }

    func testStartsEmpty() {
        let pcm = CapturedPCM()
        XCTAssertEqual(pcm.sampleCount, 0)
        XCTAssertEqual(pcm.duration, 0)
        XCTAssertTrue(pcm.samples().isEmpty)
    }

    /// A typical microphone: 48 kHz delivered in ~1024-frame buffers.
    func testResamples48kHzToExactlyOneThirdOnceFinished() {
        let pcm = CapturedPCM()
        var fed = 0
        while fed < 96_000 {
            let count = min(1024, 96_000 - fed)
            let base = fed
            pcm.append(
                buffer(rate: 48_000, frames: count) { _, frame in
                    0.5 * sinf(Float(base + frame) * 2 * .pi * 440 / 48_000)
                })
            fed += count
        }
        XCTAssertEqual(
            Double(pcm.sampleCount), 32_000, accuracy: 64,
            "a live reader lags only by the resampler's short tail")

        pcm.finish()

        XCTAssertEqual(pcm.sampleCount, 32_000)
        XCTAssertEqual(pcm.duration, 2.0, accuracy: 0.0001)
        let samples = pcm.samples()
        let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
        XCTAssertEqual(rms, 0.5 / Float(2).squareRoot(), accuracy: 0.005, "the tone's level survives")
    }

    /// 44.1 kHz makes the resampler hold back tens of milliseconds; without
    /// `finish()` the end of the last word would be dropped.
    func testFinishReleasesTheResamplerTail() {
        let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16, sampleRate: 44_100, channels: 1, interleaved: true)!
        let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)!
        input.frameLength = 44_100
        for frame in 0..<44_100 { input.int16ChannelData![0][frame] = 16_384 }

        let pcm = CapturedPCM()
        pcm.append(input)
        XCTAssertLessThan(pcm.sampleCount, 16_000)

        pcm.finish()
        pcm.finish()  // idempotent

        XCTAssertEqual(pcm.sampleCount, 16_000)
        XCTAssertEqual(pcm.samples()[8_000], 0.5, accuracy: 0.001, "Int16 half scale is 0.5")
    }

    func test16kHzMonoPassesThroughUnchanged() {
        let pcm = CapturedPCM()
        pcm.append(buffer(rate: 16_000, frames: 1_600) { _, frame in Float(frame) / 1_600 })
        pcm.append(buffer(rate: 16_000, frames: 1_600) { _, frame in Float(frame) / 1_600 })

        let samples = pcm.samples()
        XCTAssertEqual(samples.count, 3_200)
        XCTAssertEqual(samples[800], 0.5, accuracy: 0.000_01)
        XCTAssertEqual(samples[2_400], 0.5, accuracy: 0.000_01)
    }

    /// AVAudioConverter's own stereo → mono keeps only the left channel; a
    /// voice on the right channel of an interface must not vanish.
    func testStereoIsAveragedNotTruncatedToTheFirstChannel() {
        let pcm = CapturedPCM()
        pcm.append(buffer(rate: 16_000, channels: 2, frames: 1_600) { channel, _ in channel == 0 ? 0 : 0.8 })

        XCTAssertEqual(pcm.sampleCount, 1_600)
        XCTAssertEqual(pcm.samples()[800], 0.4, accuracy: 0.000_01)
    }

    func testFormatChangeMidRecordingKeepsAllAudio() {
        let pcm = CapturedPCM()
        pcm.append(buffer(rate: 48_000, frames: 48_000) { _, _ in 0.1 })
        pcm.append(buffer(rate: 44_100, channels: 2, frames: 44_100) { _, _ in 0.1 })
        pcm.finish()

        XCTAssertEqual(pcm.sampleCount, 32_000, "one second from each format")
    }

    func testAppendAfterFinishStartsAFreshResampler() {
        let pcm = CapturedPCM()
        pcm.append(buffer(rate: 48_000, frames: 48_000) { _, _ in 0.1 })
        pcm.finish()
        pcm.append(buffer(rate: 48_000, frames: 48_000) { _, _ in 0.1 })
        pcm.finish()

        XCTAssertEqual(pcm.sampleCount, 32_000)
    }

    func testIncrementalReadsReturnOnlyNewSamples() {
        let pcm = CapturedPCM()
        pcm.append(buffer(rate: 16_000, frames: 3_200) { _, frame in Float(frame) })

        XCTAssertEqual(pcm.samples(from: 3_000).count, 200)
        XCTAssertEqual(pcm.samples(from: 3_000).first, 3_000)
        XCTAssertTrue(pcm.samples(from: 3_200).isEmpty)
        XCTAssertTrue(pcm.samples(from: 99_999).isEmpty)
        XCTAssertEqual(pcm.samples(from: -5).count, 3_200)
    }

    func testFinishOnEmptyCaptureDoesNothing() {
        let pcm = CapturedPCM()
        pcm.finish()
        XCTAssertEqual(pcm.sampleCount, 0)
    }

    func testSampleBufferInputIsConverted() throws {
        let source = buffer(rate: 48_000, frames: 4_800) { _, _ in 0.25 }
        var description: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: source.format.streamDescription, layoutSize: 0, layout: nil,
            magicCookieSize: 0, magicCookie: nil, extensions: nil,
            formatDescriptionOut: &description)
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 48_000), presentationTimeStamp: .zero,
            decodeTimeStamp: .invalid)
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreate(
            allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil,
            refcon: nil, formatDescription: description, sampleCount: 4_800,
            sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 0,
            sampleSizeArray: nil, sampleBufferOut: &sampleBuffer)
        CMSampleBufferSetDataBufferFromAudioBufferList(
            try XCTUnwrap(sampleBuffer), blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil, flags: 0, bufferList: source.audioBufferList)

        let pcm = CapturedPCM()
        pcm.append(try XCTUnwrap(sampleBuffer))
        pcm.finish()

        XCTAssertEqual(pcm.sampleCount, 1_600)
        XCTAssertEqual(pcm.samples()[800], 0.25, accuracy: 0.001)
    }

    /// The seam's promise: one thread appends while another reads.
    func testReadingWhileAppendingIsSafeAndMonotonic() {
        let pcm = CapturedPCM()
        let chunk = buffer(rate: 16_000, frames: 160) { _, _ in 0.25 }
        let group = DispatchGroup()
        DispatchQueue.global().async(group: group) {
            for _ in 0..<500 { pcm.append(chunk) }
        }
        var wentBackwards = false
        DispatchQueue.global().async(group: group) {
            var last = 0
            for _ in 0..<5_000 {
                let count = pcm.sampleCount
                if count < last { wentBackwards = true }
                last = count
                _ = pcm.samples(from: max(0, count - 10))
            }
        }
        group.wait()

        XCTAssertFalse(wentBackwards)
        XCTAssertEqual(pcm.sampleCount, 80_000)
    }
}
