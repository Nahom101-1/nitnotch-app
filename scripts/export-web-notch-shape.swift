import SwiftUI

@main
struct ExportWebNotchShape {
    struct Command {
        let name: String
        let points: [CGPoint]
    }

    static let names = ["--shape-left", "--shape-right", "--shape-bottom", "--shoulder", "--round"]
    static let baseline: [CGFloat] = [10, 580, 214, 19, 24]

    static func nativeCommands(_ values: [CGFloat]) -> [Command] {
        let rect = CGRect(x: values[0], y: 0, width: values[1] - values[0], height: values[2])
        let path = NotchShape(topCornerRadius: values[3], bottomCornerRadius: values[4]).path(in: rect)
        var commands: [Command] = []
        path.forEach { element in
            switch element {
            case let .move(to: point): commands.append(Command(name: "from", points: [point]))
            case let .line(to: point): commands.append(Command(name: "line to", points: [point]))
            case let .curve(to: end, control1: first, control2: second):
                commands.append(Command(name: "curve to", points: [end, first, second]))
            case .closeSubpath: commands.append(Command(name: "close", points: []))
            case .quadCurve: preconditionFailure("Add an exporter for quadratic segments.")
            }
        }
        return commands
    }

    // The attached native outline is affine in its bounds and radii.
    // Perturb each input to recover the coefficients directly from the SwiftUI path.
    static func main() {
        let base = nativeCommands(baseline)
        let samples = names.indices.map { index in
            var inputs = baseline
            inputs[index] += 1
            return nativeCommands(inputs)
        }
        let probes: [[CGFloat]] = [[0, 406, 148, 13, 17], [113, 293, 29, 4, 10], [104, 302, 56, 4, 10]]
        let checks = probes.map(nativeCommands)

        func point(_ command: Int, _ index: Int) -> String {
            let keys: [KeyPath<CGPoint, CGFloat>] = [\.x, \.y]
            return keys.map { axis in
                let original = base[command].points[index][keyPath: axis]
                let weights = samples.map { $0[command].points[index][keyPath: axis] - original }
                    .map { ($0 * 10_000).rounded() / 10_000 }
                let constant = original - zip(weights, baseline).reduce(0) { $0 + $1.0 * $1.1 }
                precondition(abs(constant) < 0.001, "Native path is no longer homogeneous.")
                for (values, expected) in zip(probes, checks) {
                    let projected = zip(weights, values).reduce(0) { $0 + $1.0 * $1.1 }
                    precondition(abs(projected - expected[command].points[index][keyPath: axis]) < 0.001,
                                 "CSS projection differs from the native path.")
                }
                let terms = zip(weights, names).filter { $0.0 != 0 }.map { weight, name in
                    weight == 1 ? "var(\(name))" : "\(weight) * var(\(name))"
                }
                if terms.isEmpty { return "0" }
                if terms.count == 1, let first = terms.first, !first.contains("*") { return first }
                return "calc(" + terms.joined(separator: " + ").replacingOccurrences(of: " + -", with: " - ") + ")"
            }.joined(separator: " ")
        }

        let commands = base.enumerated().map { index, command in
            if command.points.isEmpty { return command.name }
            let first = "\(command.name) \(point(index, 0))"
            guard command.name == "curve to" else { return first }
            return "\(first) with \(point(index, 1)) / \(point(index, 2))"
        }
        print("""
        /* Generated from components/Notch/NotchShape.swift by scripts/export-web-notch-shape.swift. */
        @supports (clip-path: shape(from 0 0, line to 100% 100%, close)) {
          .demo .demo-player, .demo[data-open="false"] .demo-player, .camera::after, .showcase-player, .display-hardware {
            clip-path: shape(
              \(commands.joined(separator: ",\n      "))
            );
          }
        }
        """)
    }
}
