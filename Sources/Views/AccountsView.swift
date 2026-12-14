import SwiftUI

enum AvatarPalette {
    static let options: [(id: String, label: String, colors: [Color])] = [
        ("blue", "Ocean", [Color(red: 0.16, green: 0.50, blue: 0.92), Color(red: 0.08, green: 0.24, blue: 0.56)]),
        ("emerald", "Emerald", [Color(red: 0.12, green: 0.70, blue: 0.46), Color(red: 0.06, green: 0.34, blue: 0.24)]),
        ("amber", "Amber", [Color(red: 0.92, green: 0.58, blue: 0.16), Color(red: 0.54, green: 0.26, blue: 0.08)]),
        ("teal", "Teal", [Color(red: 0.10, green: 0.66, blue: 0.78), Color(red: 0.06, green: 0.30, blue: 0.42)]),
        ("crimson", "Ruby", [Color(red: 0.78, green: 0.18, blue: 0.24), Color(red: 0.38, green: 0.08, blue: 0.12)]),
        ("slate", "Silver", [Color(red: 0.42, green: 0.48, blue: 0.58), Color(red: 0.18, green: 0.22, blue: 0.28)]),
    ]

    static func gradient(for id: String?) -> [Color] {
        options.first(where: { $0.id == id })?.colors ?? options[0].colors
    }
}

/// Shown on app launch ONLY when 2 or more accounts exist.
struct ProfilePickerOverlay: View {
    @EnvironmentObject private var api: CompanionAPI
    let onPicked: (UserProfile) -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.045, blue: 0.075),
                    Color(red: 0.02, green: 0.022, blue: 0.036),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 48) {
                VStack(spacing: 12) {
                    Text("Who's Watching?")
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Each account keeps its own Continue Watching, Watch History, and My List.")
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.68))
                }

                HStack(spacing: 46) {
                    ForEach(api.profiles) { profile in
                        Button {
                            Task {
                                await api.selectProfile(profile.id)
                                onPicked(profile)
                            }
                        } label: {
                            VStack(spacing: 18) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            LinearGradient(
                                                colors: AvatarPalette.gradient(for: profile.avatar_color),
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: 190, height: 190)

                                    Text(profile.initials)
                                        .font(.system(size: 64, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                }

                                Text(profile.name)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(.white)
                            }
                            .padding(18)
                        }
                        .buttonStyle(InfuseFocusStyle(cornerRadius: 28, scale: 1.08))
                    }
                }
            }
        }
    }
}

/// Top-header "Accounts" tab for switching, creating, renaming, or deleting accounts + autoplay toggle.
struct AccountsView: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSwitchProfile: () -> Void
    var onDismiss: (() -> Void)? = nil

    @State private var showCreateSheet = false
    @State private var renameTarget: UserProfile?
    @State private var renameText = ""

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 44) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Accounts")
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                        Text("Switch accounts or add another person to keep watch history and My List separate.")
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    Spacer()
                    if let onDismiss {
                        Button("Back", action: onDismiss)
                            .buttonStyle(VividPillButtonStyle(isSelected: false))
                    }
                }
                .padding(.horizontal, 72)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 36) {
                        ForEach(api.profiles) { profile in
                            let isActive = (profile.id == api.activeProfileId)
                            Button {
                                Task {
                                    await api.selectProfile(profile.id)
                                    onSwitchProfile()
                                }
                            } label: {
                                VStack(spacing: 16) {
                                    ZStack(alignment: .topTrailing) {
                                        Circle()
                                            .fill(
                                                LinearGradient(
                                                    colors: AvatarPalette.gradient(for: profile.avatar_color),
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .frame(width: 168, height: 168)
                                            .overlay(
                                                Text(profile.initials)
                                                    .font(.system(size: 56, weight: .bold, design: .rounded))
                                                    .foregroundStyle(.white)
                                            )

                                        if isActive {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 30))
                                                .foregroundStyle(.white)
                                                .shadow(color: .black.opacity(0.6), radius: 6)
                                                .padding(4)
                                        }
                                    }

                                    Text(profile.name)
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(.white)

                                    Text(isActive ? "Active" : "Switch")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white.opacity(isActive ? 0.9 : 0.55))
                                }
                                .frame(width: 220, height: 268)
                                .background(Color.white.opacity(isActive ? 0.14 : 0.06))
                            }
                            .buttonStyle(InfuseFocusStyle(cornerRadius: 24, scale: 1.06))
                            .contextMenu {
                                Button {
                                    renameTarget = profile
                                    renameText = profile.name
                                } label: {
                                    Label("Rename Account", systemImage: "pencil")
                                }

                                if api.profiles.count > 1 {
                                    Button(role: .destructive) {
                                        Task { await api.deleteProfile(id: profile.id) }
                                    } label: {
                                        Label("Delete Account", systemImage: "trash")
                                    }
                                }
                            }
                        }

                        // Create New Account tile
                        Button {
                            showCreateSheet = true
                        } label: {
                            VStack(spacing: 16) {
                                ZStack {
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                                        .frame(width: 168, height: 168)
                                    Image(systemName: "plus")
                                        .font(.system(size: 52, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.9))
                                }

                                Text("Add Account")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)

                                Text("New Profile")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                            .frame(width: 220, height: 268)
                            .background(Color.white.opacity(0.06))
                        }
                        .buttonStyle(InfuseFocusStyle(cornerRadius: 24, scale: 1.06))
                    }
                    .padding(.horizontal, 72)
                    .padding(.vertical, 20)
                }
                .focusSection()

                // Playback Preferences
                VStack(alignment: .leading, spacing: 18) {
                    Text("Playback Preferences")
                        .font(.title3.weight(.bold))

                    HStack(spacing: 24) {
                        Button {
                            api.autoplayEnabled.toggle()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: api.autoplayEnabled ? "checkmark.circle.fill" : "circle")
                                Text("Auto-Play Next Episode: \(api.autoplayEnabled ? "On" : "Off")")
                            }
                        }
                        .buttonStyle(VividPillButtonStyle(isSelected: api.autoplayEnabled))

                        Text("Pauses after 5 episodes or 3 hours to check if you're still watching.")
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.62))
                    }
                }
                .focusSection()
                .padding(.horizontal, 72)
            }
            .padding(.top, 40)
            .padding(.bottom, 80)
        }
        .background(Color(red: 0.04, green: 0.045, blue: 0.075).ignoresSafeArea())
        .onExitCommand { onDismiss?() }
        .task { _ = await api.fetchProfiles() }
        .sheet(isPresented: $showCreateSheet) {
            CreateAccountSheet { name, color in
                Task {
                    if let created = await api.createProfile(name: name, avatarColor: color) {
                        await api.selectProfile(created.id)
                        onSwitchProfile()
                    }
                }
            }
        }
        .sheet(item: $renameTarget) { target in
            RenameAccountSheet(initialName: target.name) { newName in
                Task { await api.renameProfile(id: target.id, name: newName) }
            }
        }
    }
}

private struct CreateAccountSheet: View {
    let onCreate: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var selectedColor = "blue"

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                TextField("Account Name (e.g. Mom, Dave)", text: $name)
                    .frame(maxWidth: 620)

                HStack(spacing: 20) {
                    ForEach(AvatarPalette.options, id: \.id) { opt in
                        Button {
                            selectedColor = opt.id
                        } label: {
                            VStack(spacing: 8) {
                                Circle()
                                    .fill(LinearGradient(colors: opt.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 72, height: 72)
                                    .overlay(
                                        Circle().strokeBorder(Color.white, lineWidth: selectedColor == opt.id ? 3 : 0)
                                    )
                                Text(opt.label)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 20) {
                    Button("Create Account") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        onCreate(trimmed, selectedColor)
                        dismiss()
                    }
                    .buttonStyle(VividPillButtonStyle(isSelected: true))
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("Cancel") { dismiss() }
                        .buttonStyle(VividPillButtonStyle(isSelected: false))
                }
            }
            .padding(48)
            .navigationTitle("Add Account")
        }
    }
}

private struct RenameAccountSheet: View {
    let initialName: String
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name: String

    init(initialName: String, onSave: @escaping (String) -> Void) {
        self.initialName = initialName
        self.onSave = onSave
        _name = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                TextField("Account Name", text: $name)
                    .frame(maxWidth: 600)

                HStack(spacing: 20) {
                    Button("Save") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        onSave(trimmed)
                        dismiss()
                    }
                    .buttonStyle(VividPillButtonStyle(isSelected: true))

                    Button("Cancel") { dismiss() }
                        .buttonStyle(VividPillButtonStyle(isSelected: false))
                }
            }
            .padding(48)
            .navigationTitle("Rename Account")
        }
    }
}
