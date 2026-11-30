import Fabric
import Satin
import simd

struct StageMotionFraming
{
    let travel: Bounds
    let tracked: Bounds

    init(travel: Bounds, tracked: Bounds)
    {
        self.travel = travel
        self.tracked = tracked
    }

    var values: [String: Float]
    {
        var values = ["creatorBVHVersion": Float(1)]
        for (prefix, bounds) in [("path", travel), ("follow", tracked)]
        {
            for (index, axis) in ["X", "Y", "Z"].enumerated()
            {
                values[prefix + "Min" + axis] = bounds.min[index]
                values[prefix + "Max" + axis] = bounds.max[index]
            }
        }
        return values
    }

    init(values: [String: Float]) throws
    {
        func bounds(_ prefix: String) throws -> Bounds
        {
            var minimum = SIMD3<Float>.zero
            var maximum = SIMD3<Float>.zero
            for (index, axis) in ["X", "Y", "Z"].enumerated()
            {
                guard values["creatorBVHVersion"] == 1, let low = values[prefix + "Min" + axis],
                      let high = values[prefix + "Max" + axis], low.isFinite, high.isFinite, low <= high else
                {
                    throw FabricError(.execution(.failed), severity: .recoverable, message: "Invalid BVH stage camera bounds.")
                }
                minimum[index] = low
                maximum[index] = high
            }
            return Bounds(min: minimum, max: maximum)
        }
        travel = try bounds("path")
        tracked = try bounds("follow")
    }

    func apply(to camera: PerspectiveCamera, aspect: Float, follow: Bool)
    {
        let bounds = follow ? tracked : travel
        let half = (bounds.max - bounds.min) * 0.5
        let center = bounds.min + half
        let fov: Float = 36
        let setback = max(0.05, max(half.y, half.x / aspect) * 1.08 / tan(fov * .pi / 360))
        var eye = matrix_identity_float4x4
        eye.columns.3 = SIMD4(center.x, center.y, bounds.max.z + setback, 1)
        camera.aspect = aspect
        camera.fov = fov
        camera.near = 0.01
        camera.far = max(1, 2 * half.z + setback + 1)
        if camera.worldMatrix != eye { camera.worldMatrix = eye }
    }
}
