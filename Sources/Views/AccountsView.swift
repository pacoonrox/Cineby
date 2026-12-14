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

    /// Classic Netflix-style stylized icon avatars (zero Disney!)
    static let classicIcons: [(id: String, name: String, emoji: String, color: String)] = [
        ("emoji:😎", "Classic Shades", "😎", "blue"),
        ("emoji:🤖", "Bot", "🤖", "teal"),
        ("emoji:🥷", "Ninja", "🥷", "slate"),
        ("emoji:🐼", "Panda", "🐼", "emerald"),
        ("emoji:🦊", "Fox", "🦊", "amber"),
        ("emoji:🐱", "Cat", "🐱", "crimson"),
        ("emoji:👽", "Alien", "👽", "emerald"),
        ("emoji:🚀", "Rocket", "🚀", "blue"),
        ("emoji:🔥", "Flame", "🔥", "amber"),
        ("emoji:🍿", "Popcorn", "🍿", "crimson"),
        ("emoji:👑", "Crown", "👑", "amber"),
        ("emoji:⚡", "Bolt", "⚡", "teal"),
    ]

    static func gradient(for id: String?) -> [Color] {
        options.first(where: { $0.id == id })?.colors ?? options[0].colors
    }
}

/// Renders a user's profile avatar (Netflix/Prime/HBO/Apple TV+ portrait, classic emoji icon, or sleek person icon).
struct ProfileAvatarView: View {
    let avatarUrl: String?
    let avatarColor: String?
    let fallbackInitials: String?
    let size: CGFloat
    var usePersonGlyphWhenEmpty: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: AvatarPalette.gradient(for: avatarColor),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let urlStr = avatarUrl, urlStr.hasPrefix("http"), let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image {
                        img.resizable().aspectRatio(contentMode: .fill)
                    } else {
                        fallbackContent
                    }
                }
                .clipShape(Circle())
            } else if let urlStr = avatarUrl, urlStr.hasPrefix("emoji:") {
                Text(String(urlStr.dropFirst(6)))
                    .font(.system(size: size * 0.52))
            } else {
                fallbackContent
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    @ViewBuilder
    private var fallbackContent: some View {
        if usePersonGlyphWhenEmpty {
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(.white)
        } else if let initials = fallbackInitials, !initials.isEmpty {
            Text(initials)
                .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(.white)
        }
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
                                ProfileAvatarView(
                                    avatarUrl: profile.avatar_url,
                                    avatarColor: profile.avatar_color,
                                    fallbackInitials: profile.initials,
                                    size: 190
                                )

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

/// Accounts management screen (opened from the top-left circular Account Switcher on Home).
struct AccountsView: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSwitchProfile: () -> Void
    var onDismiss: (() -> Void)? = nil

    @State private var showCreateSheet = false
    @State private var editTarget: UserProfile?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 44) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Accounts")
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                        Text("Switch accounts, customize your avatar (Netflix, Prime, HBO, Apple TV+), or add another person.")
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
                                        ProfileAvatarView(
                                            avatarUrl: profile.avatar_url,
                                            avatarColor: profile.avatar_color,
                                            fallbackInitials: profile.initials,
                                            size: 168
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

                                    Text(isActive ? "Active · Hold to Edit" : "Switch · Hold to Edit")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white.opacity(isActive ? 0.9 : 0.55))
                                }
                                .frame(width: 228, height: 274)
                                .background(Color.white.opacity(isActive ? 0.14 : 0.06))
                            }
                            .buttonStyle(InfuseFocusStyle(cornerRadius: 24, scale: 1.06))
                            .contextMenu {
                                Button {
                                    editTarget = profile
                                } label: {
                                    Label("Edit Name & Avatar", systemImage: "person.crop.circle")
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
                            .frame(width: 228, height: 274)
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
            AccountEditorSheet(
                title: "Create Account",
                initialName: "",
                initialColor: "blue",
                initialAvatarUrl: ""
            ) { name, color, url in
                Task {
                    if let created = await api.createProfile(name: name, avatarColor: color, avatarUrl: url) {
                        await api.selectProfile(created.id)
                        onSwitchProfile()
                    }
                }
            }
        }
        .sheet(item: $editTarget) { target in
            AccountEditorSheet(
                title: "Edit Account",
                initialName: target.name,
                initialColor: target.avatar_color ?? "blue",
                initialAvatarUrl: target.avatar_url ?? ""
            ) { name, color, url in
                Task {
                    await api.updateProfile(id: target.id, name: name, avatarColor: color, avatarUrl: url)
                }
            }
        }
    }
}

/// Full Netflix/Prime/HBO/Apple TV+ & Classic Avatar Picker + Account Name editor.
private struct AccountEditorSheet: View {
    @EnvironmentObject private var api: CompanionAPI
    let title: String
    let onSave: (String, String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var selectedColor: String
    @State private var selectedAvatarUrl: String
    @State private var avatarGroups: [AvatarGroup] = []
    @State private var isLoadingAvatars = true

    init(
        title: String,
        initialName: String,
        initialColor: String,
        initialAvatarUrl: String,
        onSave: @escaping (String, String, String) -> Void
    ) {
        self.title = title
        self.onSave = onSave
        _name = State(initialValue: initialName)
        _selectedColor = State(initialValue: initialColor)
        _selectedAvatarUrl = State(initialValue: initialAvatarUrl)
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 36) {
                    // Live preview + Name input + Save/Cancel
                    HStack(spacing: 32) {
                        ProfileAvatarView(
                            avatarUrl: selectedAvatarUrl,
                            avatarColor: selectedColor,
                            fallbackInitials: String(name.prefix(2)).uppercased(),
                            size: 132
                        )

                        VStack(alignment: .leading, spacing: 18) {
                            TextField("Account Name (e.g. Dave, Mom)", text: $name)
                                .frame(maxWidth: 560)

                            HStack(spacing: 16) {
                                Button("Save Account") {
                                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    onSave(trimmed, selectedColor, selectedAvatarUrl)
                                    dismiss()
                                }
                                .buttonStyle(VividPillButtonStyle(isSelected: true))
                                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                                Button("Cancel") { dismiss() }
                                    .buttonStyle(VividPillButtonStyle(isSelected: false))
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 60)

                    // Classic Vivid / Netflix-style Icons
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Classic Icons")
                            .font(.title3.weight(.bold))
                            .padding(.horizontal, 60)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 22) {
                                ForEach(AvatarPalette.classicIcons, id: \.id) { icon in
                                    let isPicked = (selectedAvatarUrl == icon.id)
                                    Button {
                                        selectedAvatarUrl = icon.id
                                        selectedColor = icon.color
                                    } label: {
                                        VStack(spacing: 8) {
                                            ProfileAvatarView(
                                                avatarUrl: icon.id,
                                                avatarColor: icon.color,
                                                fallbackInitials: nil,
                                                size: 118
                                            )
                                            .overlay(
                                                Circle().strokeBorder(Color.white, lineWidth: isPicked ? 4 : 0)
                                            )
                                            Text(icon.name)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(.white.opacity(0.85))
                                                .lineLimit(1)
                                        }
                                        .padding(8)
                                    }
                                    .buttonStyle(InfuseFocusStyle(cornerRadius: 20, scale: 1.08))
                                }
                            }
                            .padding(.horizontal, 60)
                            .padding(.vertical, 10)
                        }
                        .focusSection()
                    }

                    // Streaming Service Avatars (Netflix, Prime Video, HBO & Apple TV+ — zero Disney!)
                    if isLoadingAvatars && avatarGroups.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Loading Netflix, Prime, HBO & Apple TV+ avatars…")
                                .padding(.vertical, 30)
                            Spacer()
                        }
                    } else {
                        ForEach(avatarGroups) { group in
                            VStack(alignment: .leading, spacing: 14) {
                                Text(group.category)
                                    .font(.title3.weight(.bold))
                                    .padding(.horizontal, 60)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    LazyHStack(spacing: 22) {
                                        ForEach(group.items) { av in
                                            let isPicked = (selectedAvatarUrl == av.url)
                                            Button {
                                                selectedAvatarUrl = av.url
                                            } label: {
                                                VStack(spacing: 8) {
                                                    ProfileAvatarView(
                                                        avatarUrl: av.url,
                                                        avatarColor: selectedColor,
                                                        fallbackInitials: nil,
                                                        size: 124
                                                    )
                                                    .overlay(
                                                        Circle().strokeBorder(Color.white, lineWidth: isPicked ? 4 : 0)
                                                    )
                                                    Text(av.name)
                                                        .font(.caption2.weight(.semibold))
                                                        .foregroundStyle(.white.opacity(0.85))
                                                        .lineLimit(1)
                                                        .frame(width: 124)
                                                }
                                                .padding(8)
                                            }
                                            .buttonStyle(InfuseFocusStyle(cornerRadius: 20, scale: 1.08))
                                        }
                                    }
                                    .padding(.horizontal, 60)
                                    .padding(.vertical, 10)
                                }
                                .focusSection()
                            }
                        }
                    }
                }
                .padding(.top, 28)
                .padding(.bottom, 60)
            }
            .navigationTitle(title)
            .task {
                isLoadingAvatars = true
                avatarGroups = await api.fetchAvatarCatalog()
                isLoadingAvatars = false
            }
        }
    }
}
