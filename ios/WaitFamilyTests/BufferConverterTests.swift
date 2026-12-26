import AVFoundation
import Testing
@testable import WaitFamily

struct BufferConverterTests {
    private let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!

    /// A tenth of a second of a steady level, about what the microphone sends at a time.
    private func audio(_ rate: Double, channels: AVAudioChannelCount) throws -> AVAudioPCMBuffer {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate / 10)))
        buffer.frameLength = buffer.frameCapacity
        for channel in 0..<Int(channels) {
            buffer.floatChannelData?[channel].update(repeating: 0.5, count: Int(buffer.frameLength))
        }
        return buffer
    }

    /// The microphone can change its format as it starts.
    @Test func followsTheFormatThatArrives() throws {
        let announced = try audio(44100, channels: 1)
        let converter = try #require(BufferConverter(from: announced.format, to: target))
        for buffer in [announced, try audio(48000, channels: 2), try audio(24000, channels: 1), announced] {
            let converted = try (0..<10).map { _ in try #require(converter.convert(buffer)) }
            // The converter holds back a little of each format's audio.
            #expect((15000...16200).contains(converted.map { Int($0.frameLength) }.reduce(0, +)))
            #expect(converted.allSatisfy { $0.format == target })
            #expect(try #require(converted.last?.int16ChannelData)[0][800] > 10000)
        }
    }
}
