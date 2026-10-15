import Foundation

/// Watch → iPhone로 보내는 오디오 청크 (16kHz, mono, Int16 LE).
///
/// 바이너리 레이아웃 (TRD 4.2):
/// | 0  | 4 | magic "LCA1"            |
/// | 4  | 4 | seq (UInt32 LE)         |
/// | 8  | 8 | captureTime (Double LE) |
/// | 16 | 4 | sampleCount (UInt32 LE) |
/// | 20 | … | PCM Int16 LE            |
public struct AudioChunk: Equatable, Sendable {
    public static let sampleRate: Double = 16_000
    public static let magic: [UInt8] = Array("LCA1".utf8)
    public static let headerSize = 20

    public var seq: UInt32
    /// Watch 단조 시계 기준 캡처 시각(초). 지연 계측용으로 iPhone이 그대로 되돌려 보낸다.
    public var captureTime: Double
    public var samples: [Int16]

    public init(seq: UInt32, captureTime: Double, samples: [Int16]) {
        self.seq = seq
        self.captureTime = captureTime
        self.samples = samples
    }

    public var duration: Double { Double(samples.count) / Self.sampleRate }

    public func encoded() -> Data {
        var data = Data(capacity: Self.headerSize + samples.count * 2)
        data.append(contentsOf: Self.magic)
        data.appendLE(seq)
        data.appendLE(captureTime.bitPattern)
        data.appendLE(UInt32(samples.count))
        samples.withUnsafeBufferPointer { buffer in
            for sample in buffer { data.appendLE(UInt16(bitPattern: sample)) }
        }
        return data
    }

    public static func decode(_ data: Data) -> AudioChunk? {
        let bytes = [UInt8](data)
        guard bytes.count >= headerSize, Array(bytes[0..<4]) == magic else { return nil }
        let seq = UInt32(readLE(bytes, at: 4, count: 4))
        let time = Double(bitPattern: readLE(bytes, at: 8, count: 8))
        let count = Int(readLE(bytes, at: 16, count: 4))
        guard bytes.count == headerSize + count * 2 else { return nil }
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            samples[i] = Int16(bitPattern: UInt16(readLE(bytes, at: headerSize + i * 2, count: 2)))
        }
        return AudioChunk(seq: seq, captureTime: time, samples: samples)
    }

    private static func readLE(_ bytes: [UInt8], at offset: Int, count: Int) -> UInt64 {
        var value: UInt64 = 0
        for i in 0..<count { value |= UInt64(bytes[offset + i]) << (8 * UInt64(i)) }
        return value
    }
}

extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
