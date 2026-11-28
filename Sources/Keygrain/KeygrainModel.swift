import AppKit
import ServiceManagement
import SwiftUI

enum KeyZone: Hashable {
    case left, center, right

    init(position: Float) {
        if position < -0.32 {
            self = .left
        } else if position > 0.32 {
            self = .right
        } else {
            self = .center
        }
    }

    var stroke: KeyStroke {
        switch self {
        case .left: KeyStroke(position: -0.7, isRelease: false, keyCode: 40)
        case .center: KeyStroke(position: 0, isRelease: false, keyCode: 49)
        case .right: KeyStroke(position: 0.7, isRelease: false, keyCode: 36)
        }
    }
}

@MainActor
final class KeygrainModel: ObservableObject {
    static let maximumVolume = 2.5

    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "enabled")
            refreshInput()
            if enabled {
                audio.warmUp()
            } else {
                previewRelease?.cancel()
                audio.silence()
            }
        }
    }
    @Published var volume: Double {
        didSet { defaults.set(volume, forKey: "volume") }
    }
    @Published var playRelease: Bool {
        didSet { defaults.set(playRelease, forKey: "playRelease") }
    }
    @Published var stereo: Bool {
        didSet { defaults.set(stereo, forKey: "stereo") }
    }
    @Published private(set) var systemWide = false
    @Published private(set) var pressedZone: KeyZone?
    @Published private(set) var outputUnavailable = false
    @Published private(set) var loginStatus = SMAppService.Status.notRegistered
    @Published private(set) var loginError: String?
    @Published private(set) var soundPacks: [SoundPack]
    @Published private(set) var selectedPack: SoundPack?
    @Published private(set) var importing = false
    @Published var packError: String?

    var startAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }
    var selectionID: String { selectedPack?.id ?? "" }
    var selectionTitle: String { selectedPack?.title ?? "No sound pack" }
    var selectionDescription: String { selectedPack?.author ?? "Import a sound pack to start" }

    var isTuningWindowFocused: () -> Bool = { false }
    var onStatusChange: () -> Void = {}

    private let defaults: UserDefaults
    private let audio = TypingAudio()
    private let loginItem = SMAppService.mainApp
    private var packAudio: LoadedSoundPack?
    private var highlightRelease: Task<Void, Never>?
    private var previewRelease: Task<Void, Never>?
    private lazy var keyboard = KeyboardMonitor(
        onStroke: { [weak self] in self?.handleStroke($0) },
        onTapStopped: { [weak self] in self?.syncStatus() }
    )

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            "enabled": true, "volume": 0.65, "playRelease": true, "stereo": true
        ])
        enabled = defaults.bool(forKey: "enabled")
        volume = min(Self.maximumVolume, max(0, defaults.double(forKey: "volume")))
        playRelease = defaults.bool(forKey: "playRelease")
        stereo = defaults.bool(forKey: "stereo")

        let bundled = Bundle.main.resourceURL.map { SoundPack.catalog(in: $0.appending(path: "SoundPacks")) } ?? []
        let bundledIDs = Set(bundled.map(\.id))
        soundPacks = bundled + SoundPack.catalog(in: SoundPack.userLibrary).filter { !bundledIDs.contains($0.id) }
        let previousID = defaults.string(forKey: "soundPack")
        let savedID = previousID == "pack:creamy-by-davxno" ? "pack:ink-black" : previousID
        let saved = soundPacks.first { $0.id == savedID }
        for pack in [saved].compactMap({ $0 }) + soundPacks {
            guard let loaded = try? LoadedSoundPack(pack) else { continue }
            selectedPack = pack
            packAudio = loaded
            break
        }
    }

    func start() {
        audio.watchOutputChanges()
        refreshInput()
        refreshLoginItem()
        if enabled { audio.warmUp() }
    }

    func stop() {
        keyboard.refresh(enabled: false)
        audio.stopWatchingOutputChanges()
        audio.silence()
    }

    func refreshInput() {
        keyboard.refresh(enabled: enabled)
        syncStatus()
    }

    func refreshLoginItem() {
        let status = loginItem.status
        if status != loginStatus { loginStatus = status }
    }

    func setStartAtLogin(_ requested: Bool) {
        loginError = nil
        refreshLoginItem()
        guard requested != startAtLogin else { return }
        do {
            if requested {
                try loginItem.register()
            } else {
                try loginItem.unregister()
            }
        } catch {
            refreshLoginItem()
            if requested != startAtLogin {
                loginError = requested ? "Couldn’t enable Start at login." : "Couldn’t disable Start at login."
            }
        }
        refreshLoginItem()
    }

    func openLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func selectSound(_ id: String) {
        guard let pack = soundPacks.first(where: { $0.id == id }) else { return }
        do {
            let loaded = try LoadedSoundPack(pack)
            previewRelease?.cancel()
            packAudio = loaded
            selectedPack = pack
            defaults.set(pack.id, forKey: "soundPack")
        } catch {
            packError = "Couldn’t load \(pack.title)."
        }
    }

    func importSoundPack(from url: URL) {
        guard !importing else { return }
        importing = true
        Task {
            defer { importing = false }
            do {
                let pack = try await Task.detached(priority: .userInitiated) {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    return try SoundPackImporter.install(from: url)
                }.value
                soundPacks.append(pack)
                selectSound(pack.id)
            } catch {
                packError = (error as? SoundPackError)?.errorDescription ?? "Couldn’t import this sound pack."
            }
        }
    }

    func requestSystemWide() {
        if !enabled { enabled = true }
        if CGPreflightListenEventAccess() || CGRequestListenEventAccess() {
            refreshInput()
            if systemWide { return }
        }

        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func preview(_ zone: KeyZone = .center) {
        guard let packAudio else { return }
        playPreview(zone, pack: packAudio)
    }

    func preview(_ zone: KeyZone, pack: SoundPack) {
        do {
            let sound = try (selectedPack == pack ? packAudio : nil) ?? LoadedSoundPack(pack)
            playPreview(zone, pack: sound)
        } catch {
            packError = "Couldn’t load \(pack.title)."
        }
    }

    private func playPreview(_ zone: KeyZone, pack: LoadedSoundPack) {
        previewRelease?.cancel()
        let stroke = zone.stroke
        light(zone)
        play(stroke, pack: pack)

        guard playRelease else { return }
        previewRelease = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, let self, self.playRelease else { return }
            self.play(stroke.release, pack: pack)
        }
    }

    private func syncStatus() {
        if systemWide != keyboard.isSystemWide { systemWide = keyboard.isSystemWide }
        onStatusChange()
    }

    private func handleStroke(_ stroke: KeyStroke) {
        guard enabled, let packAudio, !stroke.isRelease || playRelease else { return }
        if !stroke.isRelease, isTuningWindowFocused() { light(KeyZone(position: stroke.position)) }
        play(stroke, pack: packAudio)
    }

    private func play(_ stroke: KeyStroke, pack: LoadedSoundPack) {
        let played = audio.play(stroke, pack: pack, volume: volume, stereo: stereo)
        let failed = !played
        if failed != outputUnavailable { outputUnavailable = failed }
    }

    private func light(_ zone: KeyZone) {
        highlightRelease?.cancel()
        pressedZone = zone
        highlightRelease = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(110))
            guard !Task.isCancelled else { return }
            self?.pressedZone = nil
        }
    }
}
