import SwiftUI

struct CollectionBrowseView: View {
    @EnvironmentObject private var api: CompanionAPI
    let target: CollectionBrowseTarget
    let onSelectItem: (MediaItem) -> Void
    let onDismiss: () -> Void

    @State private var items: [MediaItem] = []
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var currentSkip = 0
    @State private var hasMore = true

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
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                            PosterCardButton(item: item, onSelect: onSelectItem)
                                .onAppear {
                                    if idx >= items.count - 4 {
                                        Task { await loadMore() }
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 72)

                    if isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView("Loading more…")
                                .padding(.vertical, 28)
                            Spacer()
                        }
                    }
                }
            }
            .padding(.top, 48)
            .padding(.bottom, 80)
        }
        .background(Color(red: 0.04, green: 0.045, blue: 0.065).ignoresSafeArea())
        .onExitCommand(perform: onDismiss)
        .task {
            isLoading = true
            currentSkip = 0
            hasMore = true
            let fetched = (try? await api.fetchDiscoverItems(kind: target.kind, type: target.type, name: target.name, skip: 0)) ?? []
            items = fetched
            hasMore = fetched.count >= 15
            isLoading = false
        }
    }

    private func loadMore() async {
        guard !isLoading, !isLoadingMore, hasMore else { return }
        isLoadingMore = true
        let nextSkip = currentSkip + 20
        let fetched = (try? await api.fetchDiscoverItems(kind: target.kind, type: target.type, name: target.name, skip: nextSkip)) ?? []
        let existingIds = Set(items.map(\.id))
        let fresh = fetched.filter { !existingIds.contains($0.id) }
        if fresh.isEmpty {
            hasMore = false
        } else {
            items.append(contentsOf: fresh)
            currentSkip = nextSkip
            hasMore = fetched.count >= 15
        }
        isLoadingMore = false
    }
}
