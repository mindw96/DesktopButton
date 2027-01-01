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

    private var quickKinds: [FolderFilter.Kind] {
        let standard: [FolderFilter.Kind] = [.all, .images, .pdf, .folders]
        return standard.contains(session.filter.kind) ? standard : [.all, .images, .pdf, session.filter.kind]
    }

    private var options: some View {
        Menu {
            Toggle("Include Subfolders", isOn: filter.includeSubfolders)
                .accessibilityIdentifier("desktop.filter.subfolders")
            Divider()
            Picker("Kind", selection: filter.kind) {
                ForEach(FolderFilter.Kind.allCases, id: \.rawValue) { kind in
                    Text(kind.title).tag(kind)
                        .accessibilityIdentifier("desktop.filter.\(kind.rawValue)")
                }
            }.pickerStyle(.inline)
            Divider()
            Picker("Date", selection: filter.date) {
                ForEach(FolderFilter.DateRange.allCases, id: \.rawValue) { date in
                    Text(date.title).tag(date)
                        .accessibilityIdentifier("desktop.filter.\(date.rawValue)")
                }
            }.pickerStyle(.inline)
        } label: {
            Image(systemName: session.filter.includeSubfolders ? "folder.fill.badge.gearshape" : "line.3.horizontal.decrease.circle")
                .foregroundStyle(session.filter.includeSubfolders ? Color.accentColor : Color.primary)
                .frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Search Options")
        .accessibilityLabel("Search Options")
        .accessibilityIdentifier("desktop.search.options")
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
                    .help("Search by name, ext:pdf or tag:Work")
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
                options
                Button("Done", action: close)
                    .font(.callout)
                    .accessibilityIdentifier("desktop.search.done")
            }
            .buttonStyle(.borderless)
            HStack(spacing: 8) {
                Picker("Kind", selection: filter.kind) {
                    ForEach(quickKinds, id: \.rawValue) { kind in
                        Text(kind.title)
                            .tag(kind)
                            .accessibilityIdentifier("desktop.filter.\(kind.rawValue)")
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                if session.filter.date == .any || session.filter.modifiedToday {
                    Toggle("Today", isOn: filter.modifiedToday)
                        .toggleStyle(.checkbox)
                        .fixedSize()
                        .help("Modified today")
                        .accessibilityIdentifier("desktop.filter.today")
                } else {
                    Button { filter.date.wrappedValue = .any } label: {
                        Label(session.filter.date.title, systemImage: "xmark.circle")
                            .lineLimit(1)
                    }
                    .help(session.filter.date.title)
                    .accessibilityIdentifier("desktop.filter.clearDate")
                }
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
        case .documents: return String(localized: "Documents")
        case .videos: return String(localized: "Videos")
        case .archives: return String(localized: "Archives")
        }
    }
}

extension FolderFilter.DateRange {
    var title: String {
        switch self {
        case .any: return String(localized: "Any Date")
        case .today: return String(localized: "Today")
        case .week: return String(localized: "Last 7 Days")
        case .month: return String(localized: "Last 30 Days")
        case .recentlyAdded: return String(localized: "Added in Last 7 Days")
        }
    }
}
