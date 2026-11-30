import BodyMeshProviderCore
import XCTest
import simd

final class CreatorBVHMotionTests: XCTestCase
{
    private let fixture = """
    HIERARCHY
    ROOT Root { OFFSET 0 0 0 CHANNELS 6 Xposition Yposition Zposition Zrotation Yrotation Xrotation
      JOINT pelvis { OFFSET 0 100 0 CHANNELS 3 Zrotation Yrotation Xrotation End Site { OFFSET 0 10 0 } } }
    MOTION
    Frames: 2
    Frame Time: 0.5
    0 0 0 0 0 0 0 0 0
    200 0 0 90 0 0 0 0 0
    """

    func testTravelAndFollowBoundsUseTheRotatedHierarchy() throws
    {
        let take = try CreatorBVHMotion(data: Data(fixture.utf8))
        XCTAssertEqual(take.frameRate, 2)
        XCTAssertEqual(take.duration, 1)
        let last = try take.sample(1)
        XCTAssertLessThan(simd_distance(last.anchor, SIMD3(1, 0, 0)), 0.00001)
        let pelvis = take.layout[1]
        XCTAssertLessThan(simd_distance(pelvis.travel.maximum, SIMD3(1, 1, 0)), 0.00001)
        XCTAssertEqual(pelvis.tracked.minimum, .zero)
        XCTAssertEqual(pelvis.tracked.maximum, .zero)
        XCTAssertThrowsError(try take.sample(2))
        XCTAssertEqual(try take.sample(0).anchor, SIMD3(0, 1, 0))
    }

    func testInvalidChannelsAndMotionRowsAreRejected()
    {
        for malformed in [
            fixture.replacingOccurrences(of: "Zrotation Yrotation Xrotation", with: "Xrotation Yrotation Zrotation"),
            fixture.replacingOccurrences(of: "200 0 0", with: "nan 0 0"),
            fixture.replacingOccurrences(of: "Frames: 2", with: "Frames: 1"),
            fixture.replacingOccurrences(of: "200 0 0", with: "200 0"),
            fixture.replacingOccurrences(of: "JOINT pelvis", with: "JOINT Root")
        ]
        {
            XCTAssertThrowsError(try CreatorBVHMotion(data: Data(malformed.utf8)))
        }
    }
}
