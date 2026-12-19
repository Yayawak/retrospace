import AppKit

/// Tiny 8-bit "NES pulse" blips synthesized in memory at first use: no audio files, no AVFoundation.
/// Each sound is ~5 KB of 8-bit mono PCM played through NSSound (non-blocking).
enum Chiptune {
    enum Kind { case open, close, select, alert }

    private static var cache: [Kind: NSSound] = [:]

    static func play(_ kind: Kind, volume: Double) {
        let s = cache[kind] ?? make(kind)
        cache[kind] = s
        if s.isPlaying { s.stop() }
        s.volume = Float(min(max(volume, 0), 1))
        s.play()
    }

    private static func make(_ kind: Kind) -> NSSound {
        let C5 = 523.25, E5 = 659.25, G5 = 783.99, B5 = 987.77, C6 = 1046.50, E6 = 1318.51
        let notes: [(freq: Double, ms: Double)]
        switch kind {
        case .open:   notes = [(C5, 35), (E5, 35), (G5, 35), (C6, 70)]   // rising arpeggio
        case .close:  notes = [(G5, 35), (E5, 35), (C5, 80)]             // falling
        case .select: notes = [(B5, 45), (E6, 120)]                      // "coin" confirm
        case .alert:  notes = [(880, 80), (0, 45), (880, 80), (0, 45), (660, 160)] // warning beeps
        }
        return NSSound(data: wav(notes)) ?? NSSound()
    }

    /// 25% duty square wave, light decay per note, short fade at the end to avoid clicks.
    private static func wav(_ notes: [(freq: Double, ms: Double)], rate: Int = 22050) -> Data {
        var pcm: [UInt8] = []
        for n in notes {
            let count = Int(Double(rate) * n.ms / 1000)
            if n.freq <= 0 { pcm.append(contentsOf: repeatElement(128, count: count)); continue }  // rest
            let period = Double(rate) / n.freq
            for i in 0..<count {
                let env = 1.0 - 0.5 * Double(i) / Double(count)
                let high = Double(i).truncatingRemainder(dividingBy: period) < period * 0.25
                let amp = 90.0 * env
                pcm.append(UInt8(clamping: Int(128 + (high ? amp : -amp))))
            }
        }
        let fade = min(220, pcm.count)
        for k in 0..<fade {
            let idx = pcm.count - fade + k
            let f = 1.0 - Double(k) / Double(fade)
            pcm[idx] = UInt8(clamping: Int(128 + (Double(pcm[idx]) - 128) * f))
        }

        var d = Data()
        func u32(_ v: Int) { var x = UInt32(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { var x = UInt16(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + pcm.count); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(rate); u32(rate); u16(1); u16(8)
        d.append(contentsOf: Array("data".utf8)); u32(pcm.count); d.append(contentsOf: pcm)
        return d
    }
}
