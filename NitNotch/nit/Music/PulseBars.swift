//
//  PulseBars.swift
//  NitNotch
//
//  Five strokes that pulse while music plays. The beat is simulated: no
//  audio-analysis source is available for other apps' playback. The levels are worked
//  out once and played by Core Animation as a long loop, so pulsing costs NitNotch no
//  work per frame (a 12 fps SwiftUI timeline re-laid-out the window every frame).
//

import SwiftUI

struct PulseBars: View {
    let isPlaying: Bool
    var colors: [Color] = [NitTheme.ember, NitTheme.coral, NitTheme.orchid]
    var barCount: Int = 5

    var body: some View {
        PulseBarsLayer(pulsing: isPlaying && NitMotion.allowsAmbientMotion,
                       colors: colors.map { NSColor($0).cgColor }, barCount: barCount)
    }

    /// Level of bar `i` at time `t`, 0…1: a shared beat plus incommensurate sines per bar.
    nonisolated static func level(bar i: Int, time t: Double) -> Double {
        let x = Double(i)
        let beat = pow(max(0, sin(t * NitTheme.auraBeatsPerMinute / 60 * .pi)), 4)
        let wobble = 0.5 + 0.5 * sin(t * (5.3 + x * 1.7) + x * 2.1) * cos(t * (2.9 + x * 0.8))
        return 0.25 + 0.5 * wobble + 0.25 * beat
    }

    /// Resting height while paused.
    static let restingLevel: Double = 0.22
    /// Length of the loop; long enough that the repeat isn't noticeable.
    static let loopSeconds: Double = 8
}

private struct PulseBarsLayer: NSViewRepresentable {
    let pulsing: Bool
    let colors: [CGColor]
    let barCount: Int

    func makeNSView(context: Context) -> BarsView { BarsView(barCount: barCount) }

    func updateNSView(_ view: BarsView, context: Context) {
        view.colors = colors
        view.pulsing = pulsing
    }
}

private final class BarsView: NSView {
    private let gradient = CAGradientLayer()
    private let mask = CALayer()
    private let bars: [CALayer]

    var colors: [CGColor] = [] {
        didSet {
            guard colors != oldValue else { return }
            gradient.colors = colors.count == 1 ? colors + colors : colors
        }
    }

    var pulsing = false { didSet { if pulsing != oldValue { updatePulse() } } }

    init(barCount: Int) {
        bars = (0..<barCount).map { _ in CALayer() }
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        gradient.mask = mask
        for bar in bars {
            bar.backgroundColor = .white
            bar.transform = CATransform3DMakeScale(1, PulseBars.restingLevel, 1)
            mask.addSublayer(bar)
        }
        layer?.addSublayer(gradient)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        mask.frame = bounds
        let count = CGFloat(bars.count)
        let spacing = bounds.width * 0.12
        let width = (bounds.width - spacing * (count - 1)) / count
        for (i, bar) in bars.enumerated() {
            // Centred vertically, so scaling y grows the bar both ways like the original capsule
            bar.bounds = CGRect(x: 0, y: 0, width: width, height: bounds.height)
            bar.position = CGPoint(x: CGFloat(i) * (width + spacing) + width / 2, y: bounds.midY)
            bar.cornerRadius = width / 2
        }
        CATransaction.commit()
    }

    private func updatePulse() {
        for (i, bar) in bars.enumerated() {
            let current = (bar.presentation()?.value(forKeyPath: "transform.scale.y") as? CGFloat) ?? PulseBars.restingLevel
            bar.removeAllAnimations()
            if pulsing {
                // 12 levels a second over the loop, which Core Animation smooths between
                let steps = Int(PulseBars.loopSeconds * 12)
                let values = (0...steps).map { PulseBars.level(bar: i, time: Double($0) / 12) }
                let pulse = CAKeyframeAnimation(keyPath: "transform.scale.y")
                pulse.values = values
                pulse.duration = PulseBars.loopSeconds
                pulse.repeatCount = .infinity
                bar.add(pulse, forKey: "pulse")
            } else {
                let settle = CABasicAnimation(keyPath: "transform.scale.y")
                settle.fromValue = current
                settle.toValue = PulseBars.restingLevel
                settle.duration = 0.3
                settle.timingFunction = CAMediaTimingFunction(name: .easeOut)
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                bar.transform = CATransform3DMakeScale(1, PulseBars.restingLevel, 1)
                CATransaction.commit()
                bar.add(settle, forKey: "settle")
            }
        }
    }
}
