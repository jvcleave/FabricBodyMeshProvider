import Fabric

public struct CharacterInspectorSettings: NodeSettings
{
    public struct Target: Codable, Equatable, Identifiable, Sendable
    {
        public enum Kind: String, Codable, Sendable
        {
            case meshVisibility
            case groupVisibility
            case materialVisibility
            case material
            case regionMaterial
        }

        public let kind: Kind
        public let path: String
        public let label: String
        public let regionID: String?

        public init(
            kind: Kind,
            path: String,
            label: String,
            regionID: String? = nil
        )
        {
            self.kind = kind
            self.path = path
            self.label = label
            self.regionID = regionID
        }

        public var id: String
        {
            if kind == .regionMaterial, let regionID { return "\(kind.rawValue):\(path)#\(regionID)" }
            return "\(kind.rawValue):\(path)"
        }

        public var portName: String
        {
            switch kind
            {
                case .meshVisibility, .groupVisibility: return "\(label) Visible"
                case .materialVisibility: return "\(label) Material Visible"
                case .material, .regionMaterial: return "\(label) Material"
            }
        }
    }

    public let targets: [Target]
    public let groupNerves: Bool

    public init(targets: [Target], groupNerves: Bool = true)
    {
        self.groupNerves = groupNerves
        var seen = Set<String>()
        self.targets = targets.filter { seen.insert($0.id).inserted }
    }

    private enum CodingKeys: String, CodingKey
    {
        case targets = "characterInspectorTargets"
        case groupNerves = "characterInspectorGroupNerves"
    }

    public init(from decoder: Decoder) throws
    {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            targets: try container.decodeIfPresent([Target].self, forKey: .targets) ?? [],
            groupNerves: try container.decodeIfPresent(Bool.self, forKey: .groupNerves) ?? true
        )
    }
}
