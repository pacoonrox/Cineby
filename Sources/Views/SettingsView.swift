import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var api: CompanionAPI
    @State private var urlDraft = ""
    @State private var providers: [ProviderSummary] = []
    @State private var statusMessage = ""
    @State private var isSweeping = false

    var body: some View {
        Form {
            Section("Companion Server") {
                TextField("Server URL", text: $urlDraft)
                Button("Save Server URL") {
                    api.baseURLString = urlDraft
                    statusMessage = "Saved \(api.baseURLString)"
                    Task { await refreshProviders() }
                }
            }

            Section("Stream Mirrors") {
                if providers.isEmpty {
                    Text("No mirror status loaded yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(providers) { prov in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(prov.name).font(.headline)
                            Text("Active: \(prov.activeDomain ?? "Checking…")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("Healthy mirrors: \(prov.healthyDomains?.count ?? 0) / \(prov.domains.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Button(isSweeping ? "Sweeping Mirrors…" : "Sweep for New Mirrors") {
                    Task {
                        isSweeping = true
                        await api.scavengeMirrors()
                        await refreshProviders()
                        isSweeping = false
                        statusMessage = "Mirror sweep complete."
                    }
                }
                .disabled(isSweeping)
            }

            if !statusMessage.isEmpty {
                Section {
                    Text(statusMessage).foregroundStyle(.green)
                }
            }
        }
        .onAppear {
            urlDraft = api.baseURLString
            Task { await refreshProviders() }
        }
    }

    private func refreshProviders() async {
        providers = (try? await api.fetchProviders()) ?? []
    }
}
