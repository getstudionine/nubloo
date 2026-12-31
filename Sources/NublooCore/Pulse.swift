import Accelerate
import Foundation

/// Hears music as twelve bands from bass to treble, and its beats. Fed by the sound the Mac plays; keeps none of it.
public final class PulseMeter {
    public static let bands = 12
    /// Each from 0 to 1. Loud and quiet songs fill the same range.
    public private(set) var levels = [Float](repeating: 0, count: PulseMeter.bands)
    /// 1 on a beat, then falling away.
    public private(set) var beat: Float = 0
    /// False while there is only silence.
    public private(set) var hears = false

    private static let size = 2048, hop = 1024
    private let rate: Double, setup = vDSP_create_fftsetup(11, FFTRadix(kFFTRadix2))!
    private var ring = [Float](), window = [Float](repeating: 0, count: PulseMeter.size), edges: [Int]
    private var peak: Float = 0.0001, usual: Float = 0, since = 1.0, lastBass: Float = 0

    public init(rate: Double) {
        self.rate = rate
        edges = (0...Self.bands).map { i in
            let hz = 40 * pow(12_000.0 / 40, Double(i) / Double(PulseMeter.bands))
            return max(1, Int((hz / rate * Double(PulseMeter.size)).rounded()))
        }
        for i in 1..<edges.count where edges[i] <= edges[i - 1] { edges[i] = edges[i - 1] + 1 }   // the low bands are narrow
        vDSP_hann_window(&window, vDSP_Length(Self.size), Int32(vDSP_HANN_NORM))
        ring.reserveCapacity(Self.size * 4)
    }
    deinit { vDSP_destroy_fftsetup(setup) }

    /// Mono samples, in any amount. True when the numbers changed.
    @discardableResult
    public func feed(_ samples: [Float]) -> Bool {
        ring.append(contentsOf: samples)
        var at = 0
        while ring.count - at >= Self.size { measure(Array(ring[at..<(at + Self.size)])); at += Self.hop }
        if at > 0 { ring.removeFirst(at) }
        return at > 0
    }

    private func measure(_ x: [Float]) {
        let n = Self.size, half = n / 2, seconds = Double(Self.hop) / rate
        var w = [Float](repeating: 0, count: n), re = [Float](repeating: 0, count: half), im = re, power = re
        vDSP_vmul(x, 1, window, 1, &w, 1, vDSP_Length(n))
        re.withUnsafeMutableBufferPointer { r in
            im.withUnsafeMutableBufferPointer { i in
                var s = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                w.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &s, 1, vDSP_Length(half)) }
                vDSP_fft_zrip(setup, &s, 1, 11, FFTDirection(FFT_FORWARD))
                s.imagp[0] = 0
                vDSP_zvmags(&s, 1, &power, 1, vDSP_Length(half))
            }
        }
        // Treble is quieter than bass in most music, so it counts for more.
        var now = [Float](repeating: 0, count: Self.bands)
        for b in 0..<Self.bands {
            let low = min(edges[b], half - 1), high = min(max(edges[b + 1], low + 1), half)
            var sum: Float = 0
            for k in low..<high { sum += power[k] }
            let level: Float = (sum / Float(high - low)).squareRoot() / Float(n)
            now[b] = level * (1 + Float(b) * 0.55)
        }
        let top = now.max() ?? 0
        hears = top > 0.00002
        peak = max(top, peak * Float(pow(0.86, seconds)), 0.0002)   // the loudest of the last few seconds
        for b in now.indices { now[b] = hears ? min(1, pow(now[b] / peak, 0.7)) : 0 }

        let bass = (now[0] + now[1] + now[2]) / 3, rise = bass - lastBass
        lastBass = bass; since += seconds
        beat *= Float(exp(-seconds * 5.5))
        if hears, rise > 0.10, rise > usual * 1.8, since > 0.22 { beat = 1; since = 0 }
        usual += (max(rise, 0) - usual) * Float(min(1, seconds * 1.5))

        // Up at once, down slowly, as the eye expects.
        let up = Float(1 - exp(-seconds * 34)), down = Float(1 - exp(-seconds * 6.5))
        for b in levels.indices { levels[b] += (now[b] - levels[b]) * (now[b] > levels[b] ? up : down) }
    }
}
