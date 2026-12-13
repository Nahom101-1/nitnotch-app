//
//  RestingRecord.swift
//  NitNotch
//
//  The idle notch: nothing is playing, so a small record rests beside the camera and
//  breathes slowly, waiting for the next song.
//

import SwiftUI

struct RestingRecord: View {
    @ObservedObject private var runtime = NitRuntime.shared
    @State private var inhale = false

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Color(white: 0.1))
                ForEach(1..<4) { ring in
                    Circle()
                        .stroke(Color.white.opacity(0.07), lineWidth: 0.5)
                        .padding(side * 0.07 * CGFloat(ring))
                }
                Circle()
                    .fill(NitTheme.coral)
                    .frame(width: side * 0.34, height: side * 0.34)
                Circle()
                    .fill(.black)
                    .frame(width: side * 0.07, height: side * 0.07)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .opacity(inhale ? 0.9 : 0.45)
        .task(id: NitMotion.allowsAmbientMotion && !runtime.isDisplayAsleep) {
            guard NitMotion.allowsAmbientMotion, !runtime.isDisplayAsleep else {
                inhale = true
                return
            }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                inhale = true
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    RestingRecord()
        .frame(width: 20, height: 20)
        .padding()
        .background(.black)
}
