//
//  HelloAnimation.swift
//  NitNotch
//
//  The first launch: a record drops out of the notch, turns once and the name
//  settles beside it, then the notch closes.
//

import SwiftUI

struct HelloAnimation: View {
    var onFinish: () -> Void

    @State private var dropped = false
    @State private var turned = false
    @State private var named = false

    var body: some View {
        HStack(spacing: NitTheme.Space.m) {
            HelloRecord()
                .frame(width: 52, height: 52)
                .rotationEffect(.degrees(turned ? 360 : 0))
                .offset(y: dropped ? 0 : -70)
            Text("NitNotch")
                .font(NitTheme.titleSerif(24))
                .foregroundStyle(NitTheme.moon)
                .opacity(named ? 1 : 0)
                .offset(x: named ? 0 : -8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            // Let the notch finish opening first
            try? await Task.sleep(for: .seconds(0.5))
            withAnimation(NitMotion.open) { dropped = true }
            if NitMotion.allowsAmbientMotion {
                withAnimation(.easeOut(duration: 1.6)) { turned = true }
            }
            try? await Task.sleep(for: .seconds(0.4))
            withAnimation(NitMotion.morph) { named = true }
            try? await Task.sleep(for: .seconds(1.8))
            onFinish()
        }
        .accessibilityLabel("NitNotch")
    }
}

/// The record from the app icon: grooves, a sheen and the coral-to-orchid label.
private struct HelloRecord: View {
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Color(white: 0.07))
                ForEach(0..<5) { ring in
                    Circle()
                        .stroke(Color.white.opacity(ring.isMultiple(of: 2) ? 0.08 : 0.04), lineWidth: 0.6)
                        .padding(side * (0.05 + 0.055 * CGFloat(ring)))
                }
                Circle()
                    .fill(LinearGradient(colors: [NitTheme.ember, NitTheme.coral, NitTheme.orchid],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: side * 0.38, height: side * 0.38)
                Circle().fill(.black).frame(width: side * 0.06, height: side * 0.06)
            }
            .frame(width: side, height: side)
        }
    }
}

#Preview {
    HelloAnimation {}
        .frame(width: 220, height: 80)
        .background(.black)
}
