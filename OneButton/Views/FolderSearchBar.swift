import SwiftUI

struct FolderSearchBar: View {
    @ObservedObject var session: MenuSession
    let focus: FocusState<Bool>.Binding
    let finish: () -> Void
    let close: () -> Void
    let escape: () -> Void

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search file names", text: Binding(
                    get: { session.filter.query },
                    set: { query in change { $0.query = query } }
                ))
                .textFieldStyle(.plain)
                .focused(focus)
                .onSubmit(finish)
                .onExitCommand(perform: escape)
                .accessibilityIdentifier("desktop.search.field")
                if !session.filter.query.isEmpty {
                    Button { change { $0.query = "" } } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear Search")
                    .accessibilityIdentifier("desktop.search.clear")
                }
                Button("Done", action: close)
                    .font(.callout)
                    .accessibilityIdentifier("desktop.search.done")
            }
            .padding(.horizontal, 4)
            HStack(spacing: 4) {
                ForEach(FolderFilter.Kind.allCases, id: \.rawValue) { kind in
                    chip(kind.title, active: session.filter.kind == kind, id: kind.rawValue) {
                        change { $0.kind = kind }
                    }
                }
                Spacer(minLength: 0)
                chip(String(localized: "Today"), active: session.filter.modifiedToday, id: "today") {
                    change { $0.modifiedToday.toggle() }
                }
                .help("Modified today")
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func change(_ mutation: (inout FolderFilter) -> Void) {
        var value = session.filter
        mutation(&value)
        session.apply(value)
    }

    private func chip(_ label: String, active: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .foregroundStyle(active ? Color.accentColor : Color.primary)
                .background(active ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.09),
                            in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("desktop.filter.\(id)")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

extension FolderFilter.Kind {
    var title: String {
        switch self {
        case .all: return String(localized: "All")
        case .images: return String(localized: "Images")
        case .pdf: return "PDF"
        case .folders: return String(localized: "Folders")
        }
    }
}
