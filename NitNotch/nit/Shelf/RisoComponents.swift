//
//  RisoComponents.swift
//  NitNotch
//
//  The notch as a little print shop: two-colour overprint, paper stock,
//  perforations. Tactile instead of glassy.
//

import SwiftUI

/// Two ink plates, slightly misregistered on purpose.
struct RisoTitle: View {
    let text: String
    var size: CGFloat = 46

    var body: some View {
        ZStack {
            Text(text)
                .foregroundStyle(NitTheme.risoBlue)
                .offset(x: 2.5, y: 1.5)
            Text(text)
                .foregroundStyle(NitTheme.risoPink)
                .blendMode(.screen)
        }
        .font(NitTheme.riso(size))
        .compositingGroup()
    }
}

/// A hand-drawn underline.
struct RisoSquiggle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + 1))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.midY - 1),
            control1: CGPoint(x: rect.width * 0.3, y: rect.minY - 1),
            control2: CGPoint(x: rect.width * 0.65, y: rect.maxY + 2)
        )
        return path
    }
}

/// Paper ticket outline: rounded card with a notch bitten out of each side at the perforation.
struct TicketShape: Shape {
    /// Perforation line, measured from the top.
    var perforationY: CGFloat = 18.5
    var notchRadius: CGFloat = 4
    var cornerRadius: CGFloat = 5

    func path(in rect: CGRect) -> Path {
        let card = Path(roundedRect: rect, cornerRadius: cornerRadius)
        let y = rect.minY + perforationY
        var notches = Path()
        notches.addEllipse(in: CGRect(x: rect.minX - notchRadius, y: y - notchRadius, width: notchRadius * 2, height: notchRadius * 2))
        notches.addEllipse(in: CGRect(x: rect.maxX - notchRadius, y: y - notchRadius, width: notchRadius * 2, height: notchRadius * 2))
        return card.subtracting(notches)
    }
}

/// Files become riso-printed ticket stubs: tear one off to drag it out.
struct TicketStubView: View {
    let number: Int
    let displayName: String
    let typeLabel: String
    let detail: String
    let thumbnail: NSImage?
    let isSelected: Bool
    let isDropTarget: Bool

    private var inkColor: Color { number.isMultiple(of: 2) ? NitTheme.risoBlue : NitTheme.risoPink }
    private var labelColor: Color { number.isMultiple(of: 2) ? NitTheme.risoPink : NitTheme.risoBlue }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(String(format: "No. %03d", number))
                Spacer()
                Text("Shelf").foregroundStyle(labelColor)
            }
            .font(NitTheme.mono(7.5, medium: true))
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundStyle(NitTheme.ink.opacity(0.7))
            .frame(height: 18)

            perforation
                .padding(.bottom, 8)

            ZStack(alignment: .leading) {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())
                        .grayscale(1)
                        .colorMultiply(inkColor)
                        .offset(x: 34, y: 2)
                } else {
                    Circle()
                        .fill(inkColor)
                        .frame(width: 44, height: 44)
                        .offset(x: 34, y: 2)
                }
                Text(typeLabel)
                    .font(NitTheme.riso(typeLabel.count > 3 ? 20 : 26))
                    .foregroundStyle(labelColor)
                    .blendMode(.multiply)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .frame(height: 48, alignment: .leading)
            .compositingGroup()

            Spacer(minLength: 4)

            Text(displayName)
                .font(NitTheme.mono(8.5, medium: true))
                .foregroundStyle(NitTheme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(detail)
                .font(NitTheme.mono(7.5))
                .foregroundStyle(NitTheme.ink.opacity(0.55))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.bottom, 9)
        .frame(width: 104, height: 142)
        .background(TicketShape().fill(NitTheme.paper))
        .overlay {
            TicketShape()
                .stroke(outline, lineWidth: isSelected || isDropTarget ? 2 : 0)
        }
        .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
    }

    private var outline: Color {
        isDropTarget ? NitTheme.risoPink : NitTheme.risoBlue
    }

    private var perforation: some View {
        Line()
            .stroke(NitTheme.ink.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [2, 2.5]))
            .frame(height: 1)
            .padding(.horizontal, -3)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

@MainActor
enum TicketInfo {
    /// Big label printed on the ticket: the file extension, or URL / TXT.
    static func typeLabel(for item: ShelfItem) -> String {
        switch item.kind {
        case .link: return "URL"
        case .text: return "TXT"
        case .file:
            let ext = (item.displayName as NSString).pathExtension.uppercased()
            return ext.isEmpty ? "FILE" : String(ext.prefix(4))
        }
    }

    /// File size, read through the item's security-scoped bookmark.
    static func detail(for item: ShelfItem) async -> String {
        switch item.kind {
        case .link(let url): return url.host ?? "link"
        case .text(let string): return "\(string.count) chars"
        case .file:
            guard let url = item.fileURL else { return "" }
            return await Task.detached(priority: .utility) {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
                if values?.isDirectory == true { return "folder" }
                guard let size = values?.fileSize else { return "" }
                return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
            }.value
        }
    }
}
