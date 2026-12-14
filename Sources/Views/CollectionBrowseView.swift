import SwiftUI

struct CollectionBrowseView: View {
    @EnvironmentObject private var api: CompanionAPI
    let target: CollectionBrowseTarget
    let onSelectItem: (MediaItem) -> Void
    let onDismiss: () -> Void

    @State private var items: [MediaItem] = []
    @State private var isLoading = true

    private let columns = [GridItem(.adaptive(minimum: 220, maximum: 240), spacing: 32)]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 30) {
                HStack(spacing: 22) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(target.kind == "network" ? "NETWORK" : "STUDIO")
                            .font(.caption.weight(.bold))
                            .tracking(2.0)
                            .foregroundStyle(Color(red: 1.0, green: 0.25, blue: 0.30))
                        Text(target.name)
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                    }
                    Spacer()
                    Button("Back", action: onDismiss)
                        .buttonStyle(.bordered)
                }
                .padding(.horizontal, 72)

                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView("Loading \(target.name)…")
                            .padding(.top, 100)
                        Spacer()
                    }
                } else if items.isEmpty {
                    Text("No titles found for \(target.name).")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 100)
                } else {
                    LazyVGrid(columns: columns, spacing: 38) {
                        ForEach(items) { item in
                            PosterCardButton(item: item, onSelect: onSelectItem)
                        }
                    }
                    .padding(.horizontal, 72)
                }
            }
            .padding(.top, 48)
            .padding(.bottom, 80)
        }
        .background(Color(red: 0.04, green: 0.045, blue: 0.065).ignoresSafeArea())
        .onExitCommand(perform: onDismiss)
        .task {
            isLoading = true
            items = (try? await api.fetchDiscoverItems(kind: target.kind, type: target.type, name: target.name)) ?? []
            isLoading = false
        }
    }
}
