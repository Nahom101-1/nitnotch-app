#!/bin/bash
set -euo pipefail

source_file=NitNotch/nit/Theme/NotchMaterial.swift
{
  cat <<'SWIFT'
import AppKit
import SwiftUI

enum NotchMaterial { case solid, smoked, glass, clear }
struct GlassLook {
    var darkening: Double
    var clearGlass: Bool
SWIFT
  sed -n '/^    static func look(/,/^    }/p' "$source_file"
  printf '}\n\nenum NotchGlass {\n'
  sed -n '/^    static func fade(/,/^    }/p' "$source_file"
  cat <<'SWIFT'
}

let look = GlassLook.look(.clear, strength: 1)!
let material = NotchGlass.fade(look, solidUntil: 65.0 / 214.0)
let stops = material.map { stop in
    let alpha = NSColor(stop.color).alphaComponent
    return String(format: "rgb(0 0 0 / %.4f) %.3f%%", alpha, stop.location * 100)
}
print("/* Generated from NotchMaterial.swift for the installed Clear profile. */")
print(".demo { --native-glass-shade: linear-gradient(180deg, \(stops.joined(separator: ", "))); }")
SWIFT
} | swift -
