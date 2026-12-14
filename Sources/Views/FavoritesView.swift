import SwiftUI

struct FavoritesView<Header: View>: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void
    @ViewBuilder let header: () -> Header

    @State private var items: [MediaItem] = []
    @State private var isLoading = true

    private let columns = [GridItem(.adaptive(minimum: 220, maximum: 240), spacing: 32)]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                header()

                Text("My List")
                    .font(.title2.bold())
                    .padding(.horizontal, 72)

                if isLoading && items.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView("Loading My List…")
                            .padding(.top, 100)
                        Spacer()
                    }
                } else if items.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "heart.slash")
                            .font(.system(size: 54))
                            .foregroundStyle(.secondary)
                        Text("Your Watchlist is Empty")
                            .font(.title3.bold())
                        Text("Open any movie or show and select \"+ My List\" to save it here.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 620)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 110)
                } else {
                    LazyVGrid(columns: columns, spacing: 38) {
                        ForEach(items) { item in
                            PosterCardButton(item: item, onSelect: onSelectItem)
                        }
                    }
                    .padding(.horizontal, 72)
                    .padding(.top, 8)
                }
            }
            .padding(.top, 40)
            .padding(.bottom, 80)
        }
        .task { await reload() }
        .onAppear { Task { await reload() } }
        .onChange(of: api.favoriteIds) { _, newIds in
            items.removeAll { !newIds.contains($0.id) }
        }
    }

    private func reload() async {
        isLoading = true
        items = (try? await api.fetchFavorites()) ?? []
        isLoading = false
    }
}
