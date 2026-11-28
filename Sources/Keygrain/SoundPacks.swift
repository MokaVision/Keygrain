import AVFAudio
import Foundation

struct SoundPack: Identifiable, Hashable, Sendable {
    let folder: URL
    let title: String
    let author: String

    var id: String { "pack:" + folder.lastPathComponent }

    static var userLibrary: URL {
        URL.applicationSupportDirectory.appending(path: "Keygrain/Sound Packs", directoryHint: .isDirectory)
    }

    static func catalog(in library: URL) -> [Self] {
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: library, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )) ?? []
        return folders.compactMap { folder in
            guard let index = try? SoundPackIndex.read(from: folder) else { return nil }
            let title = switch folder.lastPathComponent {
            case "rainy75-pro": "Sound 4"
            case "wooting-60he-v2": "Sound 5"
            default: index.title
            }
            return Self(folder: folder, title: title, author: index.author)
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}

struct SoundPackIndex: Codable, Sendable {
    struct Clip: Codable, Hashable, Sendable {
        let offset: Int
        let length: Int
    }

    struct Strike: Codable, Sendable {
        let press: Clip
        let release: Clip?
    }

    let title: String
    let author: String
    let strikes: [String: Strike]
    let fallback: String

    static func read(from folder: URL) throws -> Self {
        try JSONDecoder().decode(Self.self, from: Data(contentsOf: folder.appending(path: "index.json")))
    }
}

struct LoadedSoundPack: Sendable {
    private let index: SoundPackIndex
    private let samples: [Int16]

    init(_ pack: SoundPack) throws {
        index = try SoundPackIndex.read(from: pack.folder)
        let file = pack.folder.appending(path: "samples.pcm")
        guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size.isMultiple(of: 2), size <= SoundPackImporter.maxSamples * 2 else {
            throw SoundPackError.invalidAudio
        }
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        samples = data.withUnsafeBytes { bytes in
            Array(bytes.bindMemory(to: Int16.self))
        }
    }

    func sample(for stroke: KeyStroke) -> ArraySlice<Int16>? {
        let key = PhysicalKey.webCodes[stroke.keyCode] ?? index.fallback
        guard let strike = index.strikes[key] ?? PhysicalKey.pcAliases[key].flatMap({ index.strikes[$0] }) ?? index.strikes[index.fallback],
              let clip = stroke.isRelease ? strike.release : strike.press,
              clip.offset >= 0, clip.length > 0, clip.offset <= samples.count,
              clip.length <= samples.count - clip.offset else { return nil }
        return samples[clip.offset..<(clip.offset + clip.length)]
    }
}

enum SoundPackError: LocalizedError {
    case invalidPack, invalidAudio, tooLarge, unsupportedVersion

    var errorDescription: String? {
        switch self {
        case .invalidPack: "Choose a Mechvibes keyboard pack with a valid config.json."
        case .invalidAudio: "The pack has missing audio or invalid clip timings."
        case .tooLarge: "The sound pack is too large."
        case .unsupportedVersion: "This format is newer than the Mechvibes formats Keygrain supports."
        }
    }
}

enum SoundPackImporter {
    static let maxSamples = 48_000 * 120
    private static let maxAudioBytes = 64 * 1024 * 1024

    private struct Recording {
        let samples: [Float]
        let rate: Double
    }

    private struct Segment: Hashable {
        let file: String
        let start: Double
        let end: Double?
    }

    static func install(from url: URL, in library: URL = SoundPack.userLibrary, id: String = UUID().uuidString) throws -> SoundPack {
        let source = try SoundPackSource(url)
        let data = try source.read("config.json", limit: 512 * 1024)
        guard let config = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = (config["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              (config["soundpack_type"] as? String)?.lowercased() != "mouse" else { throw SoundPackError.invalidPack }

        let version = (config["config_version"] as? String).flatMap(Int.init) ?? (config["config_version"] as? Int)
        guard (version ?? 2) <= 2 else { throw SoundPackError.unsupportedVersion }
        let author = String(((config["author"] ?? config["m_author"]) as? String ?? "").prefix(120))
        let definitions = try parse(config)
        guard !definitions.isEmpty, definitions.count <= 256 else { throw SoundPackError.invalidPack }

        let grouped = Dictionary(grouping: Set(definitions.values.flatMap { $0 }), by: \.file)
        var samples: [Int16] = []
        var clips: [Segment: SoundPackIndex.Clip] = [:]
        for (file, segments) in grouped.sorted(by: { $0.key < $1.key }) {
            let audio = try decode(file, from: source)
            for segment in segments.sorted(by: { ($0.start, $0.end ?? .infinity) < ($1.start, $1.end ?? .infinity) }) {
                let clip = try slice(audio, segment: segment)
                guard samples.count + clip.count <= maxSamples else { throw SoundPackError.tooLarge }
                clips[segment] = .init(offset: samples.count, length: clip.count)
                samples.append(contentsOf: clip)
            }
        }

        let strikes = definitions.compactMapValues { segments -> SoundPackIndex.Strike? in
            guard let press = segments.first.flatMap({ clips[$0] }) else { return nil }
            let release = segments.count == 2 ? clips[segments[1]] : nil
            return .init(press: press, release: release)
        }
        guard let fallback = ["Default", "KeyA", "KeyF", "Space"].first(where: { strikes[$0] != nil }) ?? strikes.keys.sorted().first
        else { throw SoundPackError.invalidPack }
        let title = String(name.prefix(120))
        let index = SoundPackIndex(title: title, author: author, strikes: strikes, fallback: fallback)
        let destination = library.appending(path: id, directoryHint: .isDirectory)
        let staging = library.appending(path: ".import-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        try JSONEncoder().encode(index).write(to: staging.appending(path: "index.json"))
        try samples.withUnsafeBytes { bytes in
            try Data(bytes).write(to: staging.appending(path: "samples.pcm"))
        }
        try FileManager.default.moveItem(at: staging, to: destination)
        return SoundPack(folder: destination, title: title, author: author)
    }

    private static func parse(_ config: [String: Any]) throws -> [String: [Segment]] {
        let mainFile = (config["audio_file"] ?? config["sound"]) as? String
        if let modern = (config["definitions"] ?? config["defs"]) as? [String: [String: Any]] {
            return try modern.reduce(into: [:]) { result, entry in
                let key = entry.key.caseInsensitiveCompare("default") == .orderedSame ? "Default" : entry.key
                guard key == "Default" || PhysicalKey.supportedCodes.contains(key) else { return }
                guard let file = entry.value["audio_file"] as? String ?? mainFile,
                      let timing = entry.value["timing"] as? [[Double]], (1...2).contains(timing.count),
                      timing.allSatisfy({ $0.count == 2 }) else { throw SoundPackError.invalidPack }
                result[key] = timing.map { Segment(file: file, start: $0[0], end: $0[1]) }
            }
        }
        guard let classic = config["defines"] as? [String: Any] else { throw SoundPackError.invalidPack }
        return try classic.reduce(into: [:]) { result, entry in
            let code = Int(entry.key).flatMap { PhysicalKey.legacyCodes[$0] }
            guard let key = entry.key.lowercased() == "default" ? "Default" : code else { return }
            if let times = entry.value as? [Double], times.count == 2, let mainFile {
                result[key] = [Segment(file: mainFile, start: times[0], end: times[0] + times[1])]
            } else if let file = entry.value as? String {
                result[key] = [Segment(file: file, start: 0, end: nil)]
            } else {
                throw SoundPackError.invalidPack
            }
        }
    }

    private static func decode(_ path: String, from source: SoundPackSource) throws -> Recording {
        let audio = try source.read(path, limit: maxAudioBytes)
        let ext = URL(filePath: path).pathExtension.lowercased()
        if ext == "ogg" {
            var rate: Int32 = 0
            var pcm: UnsafeMutablePointer<Float>?
            let frames = audio.withUnsafeBytes { bytes in
                kg_decode_vorbis(bytes.bindMemory(to: UInt8.self).baseAddress, Int32(audio.count), 24_000_000, &rate, &pcm)
            }
            guard frames > 0, let pcm else { throw SoundPackError.invalidAudio }
            defer { free(pcm) }
            return Recording(samples: Array(UnsafeBufferPointer(start: pcm, count: Int(frames))), rate: Double(rate))
        }

        guard ["wav", "mp3", "flac", "aif", "aiff", "caf", "m4a"].contains(ext) else { throw SoundPackError.invalidAudio }
        let temp = URL.temporaryDirectory.appending(path: "keygrain-\(UUID().uuidString).\(ext)")
        try audio.write(to: temp, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: temp) }
        let file = try AVAudioFile(forReading: temp, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        guard (8_000...192_000).contains(format.sampleRate), (1...8).contains(format.channelCount),
              file.length > 0, file.length <= min(24_000_000, Int64(format.sampleRate * 240)),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))
        else { throw SoundPackError.invalidAudio }
        try file.read(into: buffer)
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { throw SoundPackError.invalidAudio }
        let frames = Int(buffer.frameLength)
        if format.channelCount == 1 {
            return Recording(samples: Array(UnsafeBufferPointer(start: channels[0], count: frames)), rate: format.sampleRate)
        }
        let channelCount = Int(format.channelCount)
        var mono = Array(repeating: Float.zero, count: frames)
        for channel in 0..<channelCount {
            for frame in 0..<frames { mono[frame] += channels[channel][frame] / Float(channelCount) }
        }
        return Recording(samples: mono, rate: format.sampleRate)
    }

    private static func slice(_ recording: Recording, segment: Segment) throws -> [Int16] {
        let duration = Double(recording.samples.count) * 1_000 / recording.rate
        let end = segment.end ?? duration
        guard segment.start.isFinite, end.isFinite, segment.start >= 0,
              end > segment.start, end <= duration + 2, end - segment.start <= 2_000
        else { throw SoundPackError.invalidAudio }
        let lower = Int(segment.start * recording.rate / 1_000)
        let upper = min(recording.samples.count, Int(end * recording.rate / 1_000))
        guard lower < upper else { throw SoundPackError.invalidAudio }
        let frames = max(1, Int(Double(upper - lower) * 48_000 / recording.rate))
        let step = recording.rate / 48_000
        return (0..<frames).map { frame in
            let source = Double(lower) + Double(frame) * step
            let index = min(Int(source), upper - 1)
            let mix = Float(source - Double(index))
            let sample = recording.samples[index] * (1 - mix) + recording.samples[min(index + 1, upper - 1)] * mix
            let fade = min(1, Float(frame) / 24, Float(frames - 1 - frame) / 72)
            let clean = sample.isFinite ? min(0.8, max(-0.8, sample)) : 0
            return Int16((clean * fade * 32_767).rounded())
        }
    }
}

private struct SoundPackSource {
    private let url: URL
    private let archiveEntries: [String: String]?
    private let prefix: String

    init(_ url: URL) throws {
        self.url = url.resolvingSymlinksInPath()
        let info = try self.url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey])
        if info.isDirectory == true {
            archiveEntries = nil
            prefix = ""
            return
        }
        guard info.isRegularFile == true, url.pathExtension.lowercased() == "zip" else { throw SoundPackError.invalidPack }
        guard (info.fileSize ?? .max) <= 64 * 1024 * 1024 else { throw SoundPackError.tooLarge }
        let listing = try Self.runTar(["-tf", self.url.path], limit: 256 * 1024)
        guard let text = String(data: listing, encoding: .utf8) else { throw SoundPackError.invalidPack }
        var entries: [String: String] = [:]
        for line in text.split(separator: "\n") where !line.hasSuffix("/") {
            let original = String(line)
            let name = try Self.safeName(original)
            guard entries.updateValue(original, forKey: name) == nil, entries.count <= 4096 else {
                throw SoundPackError.invalidPack
            }
        }
        if entries["config.json"] != nil {
            prefix = ""
        } else {
            let candidates = entries.keys.filter { $0.hasSuffix("/config.json") && !$0.hasPrefix("__MACOSX/") }
            guard candidates.count == 1, let config = candidates.first else { throw SoundPackError.invalidPack }
            prefix = String(config.dropLast("config.json".count))
        }
        archiveEntries = entries
    }

    func read(_ name: String, limit: Int) throws -> Data {
        let name = try Self.safeName(name)
        if let archiveEntries {
            guard let entry = archiveEntries[prefix + name] else { throw SoundPackError.invalidPack }
            return try Self.runTar(["-xOf", url.path, "--", entry], limit: limit)
        }
        let file = url.appending(path: name).resolvingSymlinksInPath()
        guard file.path.hasPrefix(url.path + "/") else { throw SoundPackError.invalidPack }
        let info = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard info.isRegularFile == true else { throw SoundPackError.invalidPack }
        guard let size = info.fileSize, size <= limit else { throw SoundPackError.tooLarge }
        return try Data(contentsOf: file, options: .mappedIfSafe)
    }

    private static func safeName(_ path: String) throws -> String {
        let name = path.hasPrefix("./") ? String(path.dropFirst(2)) : path
        guard !name.hasPrefix("/"), !name.contains("\\"), !name.contains(":"),
              name.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." })
        else { throw SoundPackError.invalidPack }
        return name
    }

    private static func runTar(_ arguments: [String], limit: Int) throws -> Data {
        let task = Process()
        let output = Pipe()
        task.executableURL = URL(filePath: "/usr/bin/tar")
        task.arguments = arguments
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        try task.run()
        let handle = output.fileHandleForReading
        var result = Data()
        while let chunk = try handle.read(upToCount: 64 * 1024), !chunk.isEmpty {
            guard result.count + chunk.count <= limit else {
                task.terminate()
                task.waitUntilExit()
                throw SoundPackError.tooLarge
            }
            result.append(chunk)
        }
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw SoundPackError.invalidPack }
        return result
    }
}
