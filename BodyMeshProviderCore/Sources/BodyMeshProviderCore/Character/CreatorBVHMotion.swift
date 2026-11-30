import Foundation
import simd

public struct CreatorBVHError: LocalizedError, Sendable {
    public let errorDescription: String?
    public init(_ message: String) { errorDescription = message }
}

/// The body animation written by Creator's Motion Clip Session exporter.
public struct CreatorBVHMotion: Sendable {
    public let frameCount: Int
    public let frameInterval: Double
    /// Creator's last sample is held for one interval.
    public var duration: Double { Double(frameCount) * frameInterval }
    public var frameRate: Double { 1 / frameInterval }

    struct Joint: Sendable {
        let offset: SIMD3<Float>
        let name: String
        let parent: Int?
        let position: Int?
        let rotation: Int
    }

    let joints: [Joint]
    private let samples: [Float]
    private let stride: Int
    public private(set) var layout: [CreatorBVHJoint] = []
    private let trackingJoint: Int

    public static func open(_ url: URL) throws -> CreatorBVHMotion {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard url.isFileURL else { throw CreatorBVHError("Choose a local Creator BVH file.") }
        let file = url.resolvingSymlinksInPath()
        let info = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard info.isRegularFile == true, let size = info.fileSize, (1...maximumBytes).contains(size) else {
            throw CreatorBVHError("Choose a nonempty Creator BVH of 64 MiB or less.")
        }
        return try CreatorBVHMotion(data: Data(contentsOf: file, options: .mappedIfSafe))
    }

    private static let maximumBytes = 64 * 1024 * 1024

    public init(data: Data) throws {
        guard data.count <= Self.maximumBytes, let text = String(data: data, encoding: .utf8) else {
            throw CreatorBVHError("The BVH exceeds the size limit or contains invalid text.")
        }
        var reader = BVHReader(text: text[...])
        try reader.expect("HIERARCHY")
        try reader.expect("ROOT")
        try reader.readJoint(parent: nil)
        try reader.expect("MOTION")
        try reader.expect("Frames:")
        guard let count = Int(try reader.token()), (1...240_000).contains(count) else {
            throw reader.invalid("invalid frame count")
        }
        try reader.expect("Frame")
        try reader.expect("Time:")
        guard let interval = Double(try reader.token()), interval > 0, interval.isFinite,
              Float(1 / interval).isFinite, Float(1 / interval) > 0, (interval * Double(count)).isFinite else {
            throw reader.invalid("invalid frame time")
        }
        let sampleCount = count * reader.channelCount
        guard sampleCount <= data.count / 2 + 1 else { throw reader.invalid("incomplete motion samples") }
        var samples = [Float]()
        samples.reserveCapacity(sampleCount)
        for _ in 0..<count {
            try Task.checkCancellation()
            reader.text = reader.text.drop(while: \.isWhitespace)
            let line = reader.text.prefix(while: { !$0.isNewline })
            reader.text = reader.text[line.endIndex...]
            let fields = line.split(maxSplits: reader.channelCount, whereSeparator: \.isWhitespace)
            guard fields.count == reader.channelCount else { throw reader.invalid("incorrect number of channels in a frame") }
            for field in fields {
                guard let value = Float(field), value.isFinite else { throw reader.invalid("invalid motion sample") }
                samples.append(value)
            }
        }
        guard reader.text.allSatisfy(\.isWhitespace) else { throw reader.invalid("extra motion samples") }
        self.joints = reader.joints
        self.stride = reader.channelCount
        self.samples = samples
        self.frameInterval = interval
        self.frameCount = count
        trackingJoint = reader.joints.firstIndex { $0.name == "pelvis" } ?? 0
        self.layout = try measureMotion()
    }

    // The source records global rest axes. Track each joint over the whole take
    // both in stage space and relative to the pelvis for a steady follow shot.
    private func measureMotion() throws -> [CreatorBVHJoint] {
        var layout = joints.map { CreatorBVHJoint(name: $0.name, parent: $0.parent,
                                                 hasPosition: $0.position != nil, offset: $0.offset) }
        var heads = Array(repeating: SIMD3<Float>.zero, count: joints.count)
        var turns = Array(repeating: simd_quatf(), count: joints.count)
        for frame in 0..<frameCount {
            for (index, joint) in joints.enumerated() {
                let local = joint.offset + position(joint.position, frame: frame)
                let turn = rotation(joint.rotation, frame: frame)
                if let parent = joint.parent {
                    heads[index] = heads[parent] + turns[parent].act(local)
                    turns[index] = turns[parent] * turn
                } else {
                    heads[index] = local
                    turns[index] = turn
                }
            }
            for index in joints.indices {
                layout[index].travel.include(heads[index])
                layout[index].tracked.include(heads[index] - heads[trackingJoint])
            }
        }
        guard layout.allSatisfy({ $0.travel.isValid && $0.tracked.isValid }) else {
            throw CreatorBVHError("The BVH motion exceeds the drawable range.")
        }
        return layout
    }

    public func sample(_ index: Int) throws -> CreatorBVHSample {
        guard (0..<frameCount).contains(index) else { throw CreatorBVHError("Invalid BVH frame index.") }
        var positions: [SIMD3<Float>] = []
        var rotations: [simd_quatf] = []
        for joint in joints {
            positions.append(position(joint.position, frame: index))
            rotations.append(rotation(joint.rotation, frame: index))
        }
        var anchor = SIMD3<Float>.zero
        var ancestor: Int? = trackingJoint
        while let joint = ancestor {
            anchor = joints[joint].offset + positions[joint] + rotations[joint].act(anchor)
            ancestor = joints[joint].parent
        }
        return CreatorBVHSample(positions: positions, rotations: rotations, anchor: anchor)
    }

    func position(_ channel: Int?, frame: Int) -> SIMD3<Float> {
        guard let channel else { return .zero }
        let i = frame * stride + channel
        return SIMD3(samples[i], samples[i + 1], samples[i + 2]) * 0.01
    }

    func rotation(_ channel: Int, frame: Int) -> simd_quatf {
        let i = frame * stride + channel
        let radians = Float.pi / 180
        return simd_quatf(angle: samples[i] * radians, axis: SIMD3(0, 0, 1))
            * simd_quatf(angle: samples[i + 1] * radians, axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: samples[i + 2] * radians, axis: SIMD3(1, 0, 0))
    }
}

private struct BVHReader {
    var text: Substring
    var joints: [CreatorBVHMotion.Joint] = []
    var channelCount = 0
    private(set) var names = Set<String>()

    func invalid(_ reason: String) -> CreatorBVHError {
        CreatorBVHError("Choose a Motion Clip Session BVH exported by Creator (\(reason)).")
    }

    mutating func token() throws -> Substring {
        text = text.drop(while: \.isWhitespace)
        let value = text.prefix(while: { !$0.isWhitespace })
        guard !value.isEmpty else { throw invalid("unexpected end of file") }
        text = text[value.endIndex...]
        return value
    }

    mutating func expect(_ value: Substring) throws {
        guard try token() == value else { throw invalid("expected \(value)") }
    }

    mutating func number() throws -> Float {
        guard let value = Float(try token()), value.isFinite else { throw invalid("invalid number") }
        return value
    }

    mutating func readOffset() throws -> SIMD3<Float> {
        try expect("OFFSET")
        return try SIMD3(number(), number(), number()) * 0.01
    }

    mutating func readJoint(parent: Int?) throws {
        let name = String(try token())
        guard joints.count < 256, names.insert(name).inserted else { throw invalid("invalid joint hierarchy") }
        try expect("{")
        let offset = try readOffset()
        try expect("CHANNELS")
        let channels = try token()
        var position: Int?
        if channels == "6" {
            guard offset == .zero else { throw invalid("position channels require a zero offset") }
            try expect("Xposition")
            try expect("Yposition")
            try expect("Zposition")
            position = channelCount
            channelCount += 3
        } else if channels != "3" || parent == nil {
            throw invalid("unsupported joint channels")
        }
        try expect("Zrotation")
        try expect("Yrotation")
        try expect("Xrotation")
        let index = joints.count
        joints.append(.init(offset: offset, name: name, parent: parent, position: position, rotation: channelCount))
        channelCount += 3
        while true {
            switch try token() {
            case "JOINT": try readJoint(parent: index)
            case "End":
                try expect("Site")
                try expect("{")
                _ = try readOffset()
                try expect("}")
            case "}": return
            default: throw invalid("unexpected hierarchy entry")
            }
        }
    }
}
