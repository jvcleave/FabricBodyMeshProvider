import BodyMeshProviderCore
import Fabric
import Foundation

struct BodyMeshFrameSelection: Equatable
{
    let frameIndex: Int
    private let confidenceThreshold: Float
    private let maximumBodyCount: Int

    init(node: Node, graphTime: TimeInterval, archive: CoMotionArchiveReader)
    {
        self.init(node: node, frameIndex: Self.resolveFrameIndex(node: node, graphTime: graphTime, archive: archive))
    }

    init(node: Node, frameIndex: Int)
    {
        self.frameIndex = frameIndex
        let inputConfidence: ParameterPort<Float> = node.port(named: "inputConfidence")
        let inputMaximumBodies: ParameterPort<Int> = node.port(named: "inputMaximumBodies")
        let confidence = inputConfidence.value ?? 0.2
        confidenceThreshold = confidence.isFinite ? min(max(confidence, 0.05), 1) : 0.2
        maximumBodyCount = min(max(inputMaximumBodies.value ?? 1, 1), CoMotionArchiveFormat.maximumRigPeoplePerFrame)
    }

    static func resolveFrameIndex(node: Node, graphTime: TimeInterval, archive: CoMotionArchiveReader) -> Int
    {
        resolveFrameIndex(node: node, graphTime: graphTime, sample: archive.frameIndex)
    }

    static func resolveFrameIndex(node: Node, graphTime: TimeInterval, sample: (TimeInterval, Bool) -> Int) -> Int
    {
        let inputTime: ParameterPort<Float> = node.port(named: "inputTime")
        let inputLoop: ParameterPort<Bool> = node.port(named: "inputLoop")
        let inputRate: ParameterPort<Float> = node.port(named: "inputPlaybackRate")
        let time: TimeInterval
        if inputTime.connectedOutlets.isEmpty
        {
            time = graphTime * TimeInterval(inputRate.value ?? 1)
        }
        else
        {
            time = TimeInterval(inputTime.value ?? 0)
        }
        return sample(time, inputLoop.value ?? true)
    }

    func select<Person>(_ people: [Person], confidence: KeyPath<Person, Float>) -> [Person]
    {
        people.enumerated()
            .filter { $0.element[keyPath: confidence] > confidenceThreshold }
            .sorted { first, second in
                if first.element[keyPath: confidence] == second.element[keyPath: confidence] { return first.offset < second.offset }
                return first.element[keyPath: confidence] > second.element[keyPath: confidence]
            }
            .prefix(maximumBodyCount)
            .map(\.element)
    }
}
