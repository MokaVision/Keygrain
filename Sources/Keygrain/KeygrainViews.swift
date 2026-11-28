import SwiftUI
import UniformTypeIdentifiers

private let ink = Color(red: 0.075, green: 0.082, blue: 0.085)
private let surface = Color(red: 0.115, green: 0.126, blue: 0.129)
private let line = Color.white.opacity(0.105)
private let paper = Color(red: 0.94, green: 0.95, blue: 0.91)
private let quiet = Color(red: 0.66, green: 0.69, blue: 0.67)
private let lime = Color(red: 0.83, green: 0.94, blue: 0.61)

struct TuningView: View {
    @ObservedObject var model: KeygrainModel
    let openPractice: () -> Void
    @State private var showingImporter = false

    static let windowSize = CGSize(width: 820, height: 620)

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                HStack(spacing: 11) {
                    KeygrainMark()
                    Text("Keygrain")
                        .font(.system(size: 27, weight: .semibold))
                        .tracking(-0.9)
                }
                Spacer()
                Button(action: openPractice) {
                    Label("Typing Test", systemImage: "timer")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(lime, in: Capsule())
                }
                .buttonStyle(PressFeedback())
                Toggle("Typing sounds", isOn: $model.enabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(line))
            }

            stage

            profileRow

            controls

            StatusLine(model: model)
        }
        .padding(.horizontal, 30)
        .padding(.top, 34)
        .padding(.bottom, 22)
        .frame(width: Self.windowSize.width, height: Self.windowSize.height, alignment: .top)
        .foregroundStyle(paper)
        .tint(lime)
        .background(ink)
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.zip, .folder]) { result in
            if case let .success(url) = result { model.importSoundPack(from: url) }
        }
        .alert("Sound pack", isPresented: Binding(
            get: { model.packError != nil },
            set: { if !$0 { model.packError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.packError ?? "")
        }
    }

    private var profileRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Sound profiles").font(.system(size: 13, weight: .semibold))
                Spacer()
                Picker("Sound packs", selection: Binding(
                    get: { model.selectionID },
                    set: { model.selectSound($0) }
                )) {
                    if model.selectedPack == nil { Text("Sound packs").tag("") }
                    ForEach(model.soundPacks) { pack in Text(pack.title).tag(pack.id) }
                }
                .labelsHidden()
                .frame(width: 215)

                Button(model.importing ? "Importing…" : "Import pack…") { showingImporter = true }
                    .disabled(model.importing)
            }

            HStack(spacing: 10) {
                ForEach(model.soundPacks.prefix(5)) { pack in
                    ProfileCard(
                        title: pack.title,
                        description: pack.author,
                        selected: model.selectionID == pack.id,
                        choose: { model.selectSound(pack.id) },
                        preview: { model.preview(.left, pack: pack) }
                    )
                }
            }
        }
    }

    private var stage: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("CURRENT PROFILE")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .tracking(1.9)
                    .foregroundStyle(lime)
                Text(model.selectionTitle)
                    .font(.system(size: 51, weight: .regular, design: .serif))
                    .tracking(-1.8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.top, 1)
                    .accessibilityAddTraits(.isHeader)
                Text(model.selectionDescription)
                    .font(.system(size: 13))
                    .foregroundStyle(quiet)
                    .lineLimit(1)
                    .padding(.top, 1)

                Button {
                    model.preview()
                } label: {
                    Label("Preview sound", systemImage: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(lime, in: Capsule())
                }
                .buttonStyle(PressFeedback())
                .padding(.top, 14)
            }
            .frame(width: 284, alignment: .leading)
            .padding(.leading, 23)

            VStack(spacing: 15) {
                HStack(spacing: 11) {
                    key("K", width: 62, zone: .left)
                    key("space", width: 129, zone: .center)
                    key("↵", width: 62, zone: .right)
                }
                Text("Type here or click a key")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(quiet)
            }
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .center) {
                RadialGradient(colors: [lime.opacity(0.14), .clear], center: .center, startRadius: 10, endRadius: 185)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: 164)
        .background {
            LinearGradient(
                colors: [Color(red: 0.15, green: 0.18, blue: 0.13), Color(red: 0.09, green: 0.12, blue: 0.10)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .overlay {
                Canvas { context, size in
                    var dots = Path()
                    for x in stride(from: 6.0, to: size.width, by: 9) {
                        for y in stride(from: 6.0, to: size.height, by: 9) {
                            dots.addEllipse(in: CGRect(x: x, y: y, width: 1, height: 1))
                        }
                    }
                    context.fill(dots, with: .color(paper.opacity(0.065)))
                }
                .accessibilityHidden(true)
            }
        }
        .clipShape(.rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(lime.opacity(0.18)))
    }

    private func key(_ label: String, width: CGFloat, zone: KeyZone) -> some View {
        Button {
            model.preview(zone)
        } label: {
            Keycap(label: label, width: width, featured: zone == .center, pressed: model.pressedZone == zone)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(zone == .right ? "Preview Return key" : "Preview \(label) key")
    }

    private var controls: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                VolumeControl(volume: $model.volume)
                Divider()
                option("Start at login", isOn: Binding(
                    get: { model.startAtLogin },
                    set: { model.setStartAtLogin($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 12, weight: .medium))

                if model.loginStatus == .requiresApproval {
                    Button("Approve in System Settings", action: model.openLoginItems)
                        .buttonStyle(PressFeedback())
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(lime)
                } else if let error = model.loginError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(quiet)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(17)

            Rectangle().fill(line).frame(width: 1).padding(.vertical, 13)

            VStack(spacing: 5) {
                option("Key release sounds", isOn: $model.playRelease)
                option("Stereo positioning", isOn: $model.stereo)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 12, weight: .medium))
            .frame(width: 238)
            .padding(.horizontal, 16)
        }
        .frame(height: 132)
        .background(surface, in: .rect(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(line))
    }

    private func option(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MenuView: View {
    @ObservedObject var model: KeygrainModel
    let openSettings: () -> Void
    let openPractice: () -> Void
    let quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 8) {
                KeygrainMark().scaleEffect(0.8).frame(width: 29, height: 29)
                Text("Keygrain").font(.system(size: 17, weight: .semibold))
                Spacer()
                Toggle("Typing sounds", isOn: $model.enabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }

            VolumeControl(volume: $model.volume)
            Divider()

            HStack(spacing: 8) {
                Picker("Sound profile", selection: Binding(
                    get: { model.selectionID },
                    set: { model.selectSound($0) }
                )) {
                    if model.selectedPack == nil { Text("Sound packs").tag("") }
                    ForEach(model.soundPacks) { pack in Text(pack.title).tag(pack.id) }
                }
                .labelsHidden()
                .accessibilityLabel("Sound profile")

                Button {
                    model.preview()
                } label: {
                    Image(systemName: "play.fill")
                }
                .help("Preview sound")
                .accessibilityLabel("Preview sound")
            }

            Divider()
            StatusLine(model: model, compact: true)

            HStack {
                Button("Open mixer", action: openSettings)
                    .keyboardShortcut(",", modifiers: .command)
                Button("Typing Test", action: openPractice)
                Spacer()
                Button("Quit", action: quit)
                    .keyboardShortcut("q", modifiers: .command)
            }
        }
        .padding(16)
        .frame(width: 302)
        .foregroundStyle(paper)
        .tint(lime)
        .background(ink)
        .preferredColorScheme(.dark)
    }
}

private struct StatusLine: View {
    @ObservedObject var model: KeygrainModel
    var compact = false

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(model.systemWide && !model.outputUnavailable ? lime : quiet)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(status)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(quiet)
            Spacer(minLength: 10)
            if model.enabled && !model.systemWide {
                Button(action: model.requestSystemWide) {
                    HStack(spacing: 4) {
                        Text(compact ? "Enable…" : "Enable everywhere")
                        Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .bold))
                    }
                    .foregroundStyle(lime)
                    .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(PressFeedback())
                .help("Allow Keygrain in Input Monitoring to hear typing sounds in other apps")
            }
        }
        .frame(minHeight: 17)
        .help(model.enabled && !model.systemWide ? "Open System Settings → Privacy & Security → Input Monitoring. Turn on Keygrain and reopen it if macOS asks." : "")
    }

    private var status: String {
        if model.outputUnavailable { return "Audio output unavailable" }
        if !model.enabled { return "Typing sounds paused" }
        if model.systemWide { return "Sounds enabled in all apps" }
        return compact ? "Keygrain only" : "Typing sounds play in Keygrain only"
    }
}

private struct VolumeControl: View {
    @Binding var volume: Double

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text("Volume").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(volume.formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(lime)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 9) {
                Image(systemName: "speaker.fill")
                Slider(value: $volume, in: 0...KeygrainModel.maximumVolume, step: 0.01) { Text("Volume") }
                    .labelsHidden()
                Image(systemName: "speaker.wave.2.fill")
            }
            .font(.system(size: 10))
            .foregroundStyle(quiet)
        }
    }
}

private struct ProfileCard: View {
    let title: String
    let description: String
    let selected: Bool
    let choose: () -> Void
    let preview: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: choose) {
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: "waveform")
                        .foregroundStyle(lime)
                        .frame(width: 29, height: 27)
                        .background(lime.opacity(0.10), in: .rect(cornerRadius: 7))
                        .accessibilityHidden(true)
                    HStack(spacing: 3) {
                        Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(lime)
                                .accessibilityHidden(true)
                        }
                    }
                    Text(description).font(.system(size: 11)).foregroundStyle(quiet).lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 79, alignment: .leading)
                .background(selected ? lime.opacity(0.07) : surface, in: .rect(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? lime.opacity(0.55) : line))
                .contentShape(.rect(cornerRadius: 10))
            }
            .buttonStyle(PressFeedback())
            .accessibilityAddTraits(selected ? .isSelected : [])

            Button(action: preview) {
                Image(systemName: "play.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(paper)
                    .frame(width: 26, height: 26)
                    .background(.white.opacity(0.085), in: Circle())
            }
            .buttonStyle(PressFeedback())
            .accessibilityLabel("Preview \(title)")
            .help("Preview \(title)")
            .padding(.top, 9)
            .padding(.trailing, 9)
        }
    }

}

private struct KeygrainMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(lime)
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(ink, lineWidth: 1.4)
                .frame(width: 20, height: 18)
            HStack(alignment: .center, spacing: 2) {
                ForEach([4.0, 8, 6], id: \.self) { height in
                    Capsule().fill(ink).frame(width: 1.4, height: height)
                }
            }
        }
        .frame(width: 35, height: 35)
        .accessibilityHidden(true)
    }
}

private struct Keycap: View {
    let label: String
    let width: CGFloat
    let featured: Bool
    let pressed: Bool

    private var base: Color {
        featured ? Color(red: 0.34, green: 0.44, blue: 0.20) : Color(red: 0.13, green: 0.19, blue: 0.15)
    }

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 13)
                .fill(base)
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.18)))
                .frame(height: 62)
                .offset(y: 6)
                .shadow(color: .black.opacity(0.43), radius: 9, x: 0, y: 9)

            RoundedRectangle(cornerRadius: 11)
                .fill(LinearGradient(
                    colors: featured ? [lime, Color(red: 0.65, green: 0.79, blue: 0.42)] :
                        [Color(red: 0.31, green: 0.39, blue: 0.30), Color(red: 0.22, green: 0.29, blue: 0.22)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(pressed ? 0.65 : 0.24)))
                .overlay(alignment: .bottomLeading) {
                    Text(label)
                        .font(.system(size: featured ? 10 : 15, weight: .semibold, design: .monospaced))
                        .foregroundStyle(featured ? ink : paper)
                        .padding(10)
                }
                .frame(width: width - 6, height: 58)
                .offset(y: pressed ? 7 : 1)
        }
        .frame(width: width, height: 69)
        .animation(.easeOut(duration: 0.09), value: pressed)
    }
}

private struct PressFeedback: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}
