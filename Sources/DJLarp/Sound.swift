import Foundation

let sampleRate = 48_000.0

/// Audio plus everything worth knowing about it before it hits a deck.
final class Sound {
    let name: String
    let left: [Float], right: [Float]
    private(set) var beat: Beat?       // changed on the main thread only
    let peaks: [Float]                 // whole track, 240 steps
    let detail: [Float]                // Sound.detailRate steps a second, for the close-up
    let trim: Float                    // evens out loud and quiet tracks
    let hits: [(start: Double, end: Double)]   // separate sounds on a beatless record
    let padNames: [String]             // what each pad plays, when it's a kit
    let cues: [Double]                 // where the pads start out
    static let detailRate = 150.0
    var seconds: Double { Double(left.count) / sampleRate }
    /// Short records without a beat play once and stop, like a sampler pad.
    let oneShot: Bool
    var parts: [Sound] = [], levels: [Float] = []      // what a kit was made from, so one pad can be swapped

    init(name: String, left: [Float], right: [Float]? = nil, beat known: Beat? = nil, padNames: [String] = [], cues chosen: [Double]? = nil, loud hot: Bool = false, hits given: [(start: Double, end: Double)]? = nil) {
        self.padNames = padNames
        let right = right ?? left
        self.name = name; self.left = left; self.right = right
        let beat = known ?? (given == nil ? BeatFinder.find(left) : nil)      // a kit is not a song, however rhythmic
        self.beat = beat
        oneShot = beat == nil && Double(left.count) < 20 * sampleRate
        let step = Int(sampleRate / Sound.detailRate)
        var detail: [Float] = [], power: [Float] = []
        for from in stride(from: 0, to: left.count, by: step) {
            var m: Float = 0, p: Float = 0
            let to = min(from + step, left.count)
            for i in from..<to { m = max(m, abs(left[i]), abs(right[i])); p += left[i] * left[i] }
            detail.append(m); power.append((p / Float(to - from)).squareRoot())
        }
        self.detail = detail
        let n = detail.count
        peaks = (0..<240).map { b in detail[min(n - 1, b * n / 240)..<min(n, max(b * n / 240 + 1, (b + 1) * n / 240))].max() ?? 0 }
        let loud = power.sorted()[min(n - 1, n * 9 / 10)]
        trim = loud > 0.0001 ? min(3, max(hot ? 0.85 : 0.3, 0.26 / loud)) : 1       // some records are supposed to be too loud

        var hits: [(start: Double, end: Double)] = []
        if let given { hits = given } else if beat == nil, left.count < Int(20 * sampleRate) {
            let floor = (detail.max() ?? 0) * 0.05
            var start: Int?, quiet = 0
            for i in 0...n {
                if i < n, detail[i] > floor { if start == nil { start = i }; quiet = 0; continue }
                quiet += 1
                if let s = start, quiet > 12 || i == n {        // 80 ms of silence ends a sound
                    let e = i - quiet + 1
                    if e - s > 5 { hits.append((Double(s) / Sound.detailRate, min(Double(left.count) / sampleRate, Double(e + 2) / Sound.detailRate))) }
                    start = nil
                }
            }
        }
        self.hits = hits
        if let chosen { cues = chosen } else if let beat {
            // Four spots spread over the track, each on a phrase.
            let beats = max(4, Int(((Double(left.count) / sampleRate - beat.offset) * beat.bpm / 60 + 0.01).rounded(.down)))
            let phrase = beats >= 128 ? 32 : beats >= 64 ? 16 : beats >= 16 ? 4 : 1
            cues = (0..<4).map { beat.offset + Double($0 * beats / 4 / phrase * phrase) * 60 / beat.bpm }
        } else {
            cues = self.hits.isEmpty ? [0] : hits.prefix(4).map(\.start)
        }
    }

    /// For the times the beat finder gets it wrong.
    func fixBeat(shift: Double = 0, scale: Double = 1) {
        guard var b = beat else { return }
        b.offset = (b.offset + shift * 60 / b.bpm).truncatingRemainder(dividingBy: 120 / b.bpm / scale)
        b.bpm *= scale; beat = b
    }

    /// The spoken or played hit that starts at this moment ends here.
    func end(ofHitAt t: Double) -> Double? { hits.first { abs($0.start - t) < 0.02 }?.end }
}
