import SwiftUI

struct FolderSearchBar: View {
    @ObservedObject var session: MenuSession
    let focus: FocusState<Bool>.Binding
    let finish: () -> Void
    let close: () -> Void
    let escape: () -> Void

    private var filter: Binding<FolderFilter> {
        Binding(get: { session.filter }, set: { session.apply($0) })
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search file names", text: filter.query)
                    .textFieldStyle(.roundedBorder)
                    .focused(focus)
                    .onSubmit(finish)
                    .onExitCommand(perform: escape)
                    .accessibilityIdentifier("desktop.search.field")
                if !session.filter.query.isEmpty {
                    Button {
                        filter.query.wrappedValue = ""
                        focus.wrappedValue = true
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear Search")
                    .accessibilityIdentifier("desktop.search.clear")
                }
                Button("Done", action: close)
                    .font(.callout)
                    .accessibilityIdentifier("desktop.search.done")
            }
            .buttonStyle(.borderless)
            HStack(spacing: 8) {
                Picker("Kind", selection: filter.kind) {
                    ForEach(FolderFilter.Kind.allCases, id: \.rawValue) { kind in
                        Text(kind.title)
                            .tag(kind)
                            .accessibilityIdentifier("desktop.filter.\(kind.rawValue)")
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                Toggle("Today", isOn: filter.modifiedToday)
                    .toggleStyle(.checkbox)
                    .fixedSize()
                    .help("Modified today")
                    .accessibilityIdentifier("desktop.filter.today")
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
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
