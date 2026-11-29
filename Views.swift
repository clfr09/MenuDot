import SwiftUI
import ServiceManagement

// MARK: - Shelf

/// Lays chips out left to right and wraps to the next line; no sideways scrolling.
/// Its height always follows its rows, so a shelf box grows with the icons it holds.
struct Flow: Layout {
    var spacing: CGFloat = 4
    /// Width of a shelf's icon area in the 260 pt panel, for when SwiftUI asks for an ideal
    /// size (nil or infinite width). Measuring at another width than the one the icons are
    /// placed at gives a box with the wrong number of rows.
    static let fallbackWidth: CGFloat = 232
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? Self.fallbackWidth
        return CGSize(width: w, height: arrange(width: w, subviews).size.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, p) in arrange(width: bounds.width, subviews).points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }
    private func arrange(width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var pts: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            pts.append(CGPoint(x: x, y: y))
            x += s.width + spacing; rowH = max(rowH, s.height); maxX = max(maxX, x - spacing)
        }
        return (pts, CGSize(width: maxX, height: y + rowH))
    }
}

struct Chip: View {
    let id: String
    @EnvironmentObject var model: Model
    var body: some View {
        Image(nsImage: Model.icon(id)).resizable().frame(width: 20, height: 20)
            .padding(3)
            .contentShape(Rectangle())
            .draggable(id)
            .help(Model.name(id))
            .contextMenu {
                ForEach(Tier.allCases, id: \.self) { t in
                    Button("Move to \(t.title)") { model.move(id, to: t) }
                }
            }
    }
}

struct Shelf: View {
    let tier: Tier
    @EnvironmentObject var model: Model
    @State private var targeted = false
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(tier.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            Flow {
                ForEach(model.apps(on: tier), id: \.self) { Chip(id: $0) }
            }
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .topLeading)
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.black.opacity(0.3)))
            .overlay(RoundedRectangle(cornerRadius: 7)
                .stroke(targeted ? Color.accentColor : Color.white.opacity(0.08), lineWidth: targeted ? 2 : 1))
            .dropDestination(for: String.self) { ids, _ in
                for id in ids { model.move(id, to: tier) }
                return true
            } isTargeted: { targeted = $0 }
        }
    }
}

struct ShelfView: View {
    @EnvironmentObject var model: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Tier.allCases, id: \.self) { Shelf(tier: $0) }
            HStack {
                Toggle("Open at login", isOn: Binding(
                    get: { SMAppService.mainApp.status == .enabled },
                    set: { on in try? (on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()) }))
                    .toggleStyle(.checkbox)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .font(.system(size: 11)).controlSize(.small)
        }
        .padding(10)
        .frame(width: 260)
    }
}
