//
//  SettingsComponents.swift
//  NitNotch
//
//  Building blocks shared by the settings pages: the glass page header, the
//  "More options" fold, and glass button styles.
//

import SwiftUI

/// A settings page: a header with the page's glass icon, then a grouped form.
struct SettingsPage<Content: View>: View {
    let title: String
    let symbol: String
    let subtitle: String
    let tint: Color
    @ViewBuilder var content: Content

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: symbol)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .nitGlass(in: Circle(), tint: tint, fallback: tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.title2.weight(.semibold))
                        Text(subtitle)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
            content
        }
        .formStyle(.grouped)
        .navigationTitle(title)
    }
}

/// Everyday settings stay in view; the rest unfold from here. Remembers whether
/// it was open, per page.
struct MoreOptions<Content: View>: View {
    @AppStorage private var expanded: Bool
    @ViewBuilder var content: Content

    init(_ page: String, @ViewBuilder content: () -> Content) {
        _expanded = AppStorage(wrappedValue: false, "settings.more.\(page)")
        self.content = content()
    }

    var body: some View {
        Section {
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                HStack {
                    Text(expanded ? "Fewer options" : "More options")
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        if expanded {
            content
        }
    }
}

func customBadge(text: String) -> some View {
    Text(text)
        .foregroundStyle(.secondary)
        .font(.footnote.bold())
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(Color(nsColor: .secondarySystemFill))
        .clipShape(.capsule)
}

extension View {
    /// Liquid Glass buttons on macOS 26 and later, bordered ones before.
    @ViewBuilder
    func nitGlassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else if prominent {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }
}
