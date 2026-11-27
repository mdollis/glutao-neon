import AVFoundation

/// Sintetizador minúsculo, em tempo real (todos os sons são gerados — nenhum sample).
final class Synth {
    enum Wave { case square, triangle, sine, noise }

    private struct Voice {
        var f0: Double, f1: Double, dur: Double, vol: Double, wave: Wave
        var delay: Double, t: Double = 0, phase: Double = 0
    }

    enum Loop { case none, alarm, frightened, eyes }

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode!
    private let lock = NSLock()
    private var voices: [Voice] = []
    private var loop: Loop = .none
    private var loopPhase = 0.0, loopT = 0.0
    private var sampleRate = 48000.0
    private var rng = SystemRandomNumberGenerator()
    var muted = false

    init() {
        let fmt = engine.outputNode.inputFormat(forBus: 0)
        sampleRate = fmt.sampleRate > 0 ? fmt.sampleRate : 48000
        let mono = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        source = AVAudioSourceNode(format: mono) { [unowned self] _, _, frames, abl in
            let buf = UnsafeMutableAudioBufferListPointer(abl)
            let out = buf[0].mData!.assumingMemoryBound(to: Float.self)
            self.render(out, Int(frames))
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: mono)
        engine.mainMixerNode.outputVolume = 0.55
        try? engine.start()
    }

    private func sample(_ w: Wave, _ p: Double) -> Double {
        switch w {
        case .square: return p < 0.5 ? 1 : -1
        case .triangle: return p < 0.5 ? 4 * p - 1 : 3 - 4 * p
        case .sine: return sin(2 * .pi * p)
        case .noise: return Double.random(in: -1...1, using: &rng)
        }
    }

    private func render(_ out: UnsafeMutablePointer<Float>, _ n: Int) {
        lock.lock(); defer { lock.unlock() }
        let dt = 1.0 / sampleRate
        for i in 0..<n {
            var s = 0.0
            if !muted {
                for k in voices.indices {
                    if voices[k].delay > 0 { voices[k].delay -= dt; continue }
                    let v = voices[k]
                    let u = min(1, v.t / v.dur)
                    let f = v.f0 * pow(v.f1 / v.f0, u)
                    let env = min(1, v.t / 0.004) * (1 - u) * (1 - u * 0.3)
                    s += sample(v.wave, v.phase) * v.vol * env
                    voices[k].phase = (v.phase + f * dt).truncatingRemainder(dividingBy: 1)
                    voices[k].t += dt
                }
                switch loop {
                case .none: break
                case .alarm:        // pulso grave contínuo enquanto a rodada corre
                    let f = 110 + 55 * (0.5 + 0.5 * sin(loopT * 2 * .pi * 2.2))
                    s += sample(.triangle, loopPhase) * 0.10
                    loopPhase = (loopPhase + f * dt).truncatingRemainder(dividingBy: 1)
                case .frightened:   // trinado descendente rápido
                    let f = 700 - 400 * (loopT * 7).truncatingRemainder(dividingBy: 1)
                    s += sample(.square, loopPhase) * 0.05
                    loopPhase = (loopPhase + f * dt).truncatingRemainder(dividingBy: 1)
                case .eyes:
                    let f = 900 + 500 * (loopT * 12).truncatingRemainder(dividingBy: 1)
                    s += sample(.square, loopPhase) * 0.04
                    loopPhase = (loopPhase + f * dt).truncatingRemainder(dividingBy: 1)
                }
                loopT += dt
            }
            out[i] = Float(max(-1, min(1, s)))
        }
        voices.removeAll { $0.delay <= 0 && $0.t >= $0.dur }
    }

    func tone(_ f0: Double, _ f1: Double? = nil, dur: Double, vol: Double = 0.25,
              wave: Wave = .square, delay: Double = 0) {
        lock.lock()
        if voices.count < 24 {
            voices.append(Voice(f0: f0, f1: f1 ?? f0, dur: dur, vol: vol, wave: wave, delay: delay))
        }
        lock.unlock()
    }

    func setLoop(_ l: Loop) {
        lock.lock(); if loop != l { loop = l; loopT = 0 }; lock.unlock()
    }

    // MARK: efeitos do jogo (originais)
    private var dotFlip = false
    func dot() {
        dotFlip.toggle()
        tone(dotFlip ? 520 : 390, dotFlip ? 780 : 300, dur: 0.06, vol: 0.16, wave: .triangle)
    }
    func power() { tone(160, 640, dur: 0.25, vol: 0.25, wave: .square) }
    func eatEnemy() {
        tone(200, 1600, dur: 0.35, vol: 0.22, wave: .square)
        tone(400, 3200, dur: 0.35, vol: 0.08, wave: .triangle)
    }
    func bonus() {
        for (i, f) in [784.0, 988, 1175, 1568].enumerated() { tone(f, dur: 0.09, vol: 0.18, wave: .triangle, delay: Double(i) * 0.06) }
    }
    func extraLife() {
        for (i, f) in [1047.0, 1319, 1568, 2093].enumerated() { tone(f, dur: 0.12, vol: 0.15, wave: .square, delay: Double(i) * 0.08) }
    }
    func death() {
        tone(900, 60, dur: 1.4, vol: 0.28, wave: .square)
        tone(450, 30, dur: 1.4, vol: 0.12, wave: .triangle)
        tone(1, dur: 0.5, vol: 0.12, wave: .noise, delay: 1.1)
    }
    func start() {
        let melody: [(Double, Double)] = [(392, 0.12), (523, 0.12), (659, 0.12), (784, 0.24),
                                          (659, 0.12), (784, 0.12), (1047, 0.36),
                                          (880, 0.12), (784, 0.12), (659, 0.12), (523, 0.4)]
        var t = 0.0
        for (f, d) in melody {
            tone(f, dur: d * 0.95, vol: 0.16, wave: .square, delay: t)
            tone(f / 2, dur: d * 0.95, vol: 0.12, wave: .triangle, delay: t)
            t += d
        }
    }
    func clear() {
        var t = 0.0
        for f in [523.0, 659, 784, 1047, 784, 1047, 1319, 1568] {
            tone(f, dur: 0.1, vol: 0.16, wave: .triangle, delay: t); t += 0.09
        }
    }
    func click() { tone(1200, 900, dur: 0.04, vol: 0.12, wave: .square) }
}
