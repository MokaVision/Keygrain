import AVFAudio
import CoreAudio
import Foundation

struct KeyStroke {
    let position: Float
    let isRelease: Bool
    let keyCode: UInt16

    var release: Self { Self(position: position, isRelease: true, keyCode: keyCode) }
}

@MainActor
final class TypingAudio {
    private let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
    private var engine: AVAudioEngine?
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var retryAfter = TimeInterval.zero
    private var outputListener: AudioObjectPropertyListenerBlock?

    private static let systemAudioObject = AudioObjectID(kAudioObjectSystemObject)
    private static let outputProperty = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )

    func watchOutputChanges() {
        guard outputListener == nil else { return }
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            // Core Audio dispatches this listener on the main queue.
            MainActor.assumeIsolated {
                self?.releaseOutput()
            }
        }
        var property = Self.outputProperty
        if AudioObjectAddPropertyListenerBlock(Self.systemAudioObject, &property, .main, listener) == noErr {
            outputListener = listener
        }
    }

    func stopWatchingOutputChanges() {
        guard let outputListener else { return }
        var property = Self.outputProperty
        AudioObjectRemovePropertyListenerBlock(Self.systemAudioObject, &property, .main, outputListener)
        self.outputListener = nil
    }

    @discardableResult
    func warmUp() -> Bool {
        if engine?.isRunning == true { return true }
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= retryAfter else { return false }
        retryAfter = now + 0.5
        guard let engine = engine ?? makeEngine() else { return false }
        do {
            try engine.start()
            retryAfter = 0
            return true
        } catch {
            return false
        }
    }

    private func makeEngine() -> AVAudioEngine? {
        var property = Self.outputProperty
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(Self.systemAudioObject, &property, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown else { return nil }

        let engine = AVAudioEngine()
        let output = engine.outputNode.outputFormat(forBus: 0)
        guard output.sampleRate > 0, output.channelCount > 0 else { return nil }

        let mixer = engine.mainMixerNode
        players = (0..<12).map { _ in
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: mixer, format: format)
            return player
        }
        self.engine = engine
        return engine
    }

    @discardableResult
    func play(_ stroke: KeyStroke, pack: LoadedSoundPack, volume: Double, stereo: Bool) -> Bool {
        guard volume > 0, let sample = pack.sample(for: stroke) else { return true }
        guard warmUp() else { return false }
        return render(sample, stroke: stroke, volume: volume, stereo: stereo)
    }

    private func render(
        _ sample: ArraySlice<Int16>, stroke: KeyStroke, volume: Double, stereo: Bool
    ) -> Bool {
        let frames = AVAudioFrameCount(sample.count)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channels = buffer.floatChannelData else { return false }
        buffer.frameLength = frames

        let pan = stereo ? stroke.position * 0.62 : 0
        let leftGain = Float(volume) * sqrt((1 - pan) / 2)
        let rightGain = Float(volume) * sqrt((1 + pan) / 2)
        let left = channels[0]
        let right = channels[1]
        for (frame, element) in sample.enumerated() {
            let value = Float(element) / 32_768
            left[frame] = value * leftGain
            right[frame] = value * rightGain
        }

        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
        return true
    }

    func silence() {
        for player in players { player.stop() }
        engine?.pause()
    }

    private func releaseOutput() {
        // Recreate the graph on the next stroke to attach to the new default device,
        // even if the new device uses the same sample rate and channel count.
        engine?.stop()
        players = []
        engine = nil
        nextPlayer = 0
        retryAfter = 0
    }
}
