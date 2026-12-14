import Foundation
import SwiftUI

@main
struct ExportWebNotchMotion {
    static func main() throws {
        let source = try String(contentsOfFile: "NitNotch/nit/Theme/NitMotion.swift", encoding: .utf8)
        print("/* Generated from NitMotion.swift by scripts/export-web-notch-motion.swift. */")
        print("@supports (transition-timing-function: linear(0, 1)) {\n  :root {")

        for name in ["open", "close", "morph", "quick"] {
            let pattern = #/static var (\w+): Animation \{ resolve\(\.spring\(response: ([\d.]+), dampingFraction: ([\d.]+)\)\) \}/#
            guard let match = source.matches(of: pattern).first(where: { $0.1 == name }),
                  let response = Double(match.2), let damping = Double(match.3) else {
                fatalError("Cannot find NitMotion.\(name) in native source.")
            }
            let spring = Spring(response: response, dampingRatio: damping)
            let duration = ceil(spring.settlingDuration(target: 1.0, epsilon: 0.0005) * 1000) / 1000
            let count = Int(ceil(duration * 240))
            let interval = duration / Double(count)
            let samples = (0...count).map { spring.value(target: 1.0, time: Double($0) * interval) }
            for i in 0..<count {
                let exact = spring.value(target: 1.0, time: (Double(i) + 0.5) * interval)
                let midpoint = (samples[i] + samples[i + 1]) / 2
                precondition(abs(exact - midpoint) < 0.0015)
            }
            let curve = samples.dropLast().map { String(format: "%.5f", $0) }.joined(separator: ", ")
            print("    --native-\(name)-time: \(Int((1000 * duration).rounded()))ms;")
            print("    --native-\(name)-spring: linear(\(curve), 1);")
        }

        for name in ["text", "controls", "decoration"] {
            let pattern = #/case \.(\w+): ([\d.]+)/#
            guard let match = source.matches(of: pattern).first(where: { $0.1 == name }),
                  let value = Double(match.2) else {
                fatalError("Cannot find NotchRevealStep.\(name) in native source.")
            }
            print("    --native-\(name)-delay: \(Int((1000 * value).rounded()))ms;")
        }
        print("  }\n}")
    }
}
