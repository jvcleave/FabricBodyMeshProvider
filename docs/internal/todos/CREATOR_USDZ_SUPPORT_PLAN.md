# New Features scene and Creator USDZ support

[New Features.fabric](../../../FabricScenes/New%20Features.fabric) builds on the [Character Switching example](../../../FabricScenes/Character%20Switching/Character%20Switching.fabric). One **Mocap Data** node plays a group recording. **Performer Stage** poses one instance of the selected USDZ for each accepted detection. Switch the group every 600 rendered frames. Publish **Frames per Character**, **Maximum Bodies**, and **Face Color**. Open on a frame with several visible faces, through the source camera authored for the recording.

## Sample inputs

Use the four exports in `~/Desktop/SAMPLE_DATA` for local verification. Keep scene references portable when packaging the example.

| File | Role and observed contents |
| --- | --- |
| `frames.bin` | Sole motion source. The compact v3 header declares capacity for 48 people, 4,320 frames, 1920 × 1080 and 23.976 fps. At frame 167, five of six detections exceed the stage’s 0.18 confidence threshold for this example. The recording peaks at 20 on frame 4074, all above that threshold. Frame numbers here are zero-based. |
| `Estella.usdz` | Character A. The body has 21 authored region subsets, including Face (`skin.face`), Neck, and separate ears. Use the adjacent regions to check exactly which triangles receive the material. |
| `Estella2.usdz` | Character B. This export also has a mapped rig and the 21 regions, plus a Skeleton mesh and a Nerves group. If the outer surfaces look alike, give B its own inspector and copy the outer-mesh visibility settings from the [Nerves Visibility example](../../../FabricScenes/Nerves%20Visibility.fabric) to reveal the anatomy. |
| `BLACKPINK - 'How You Like That' DANCE PERFORMANCE VIDEO 04 - Mocap Scene.usdz` | Camera source. The stage contains a perspective camera at `/MocapScene/SourceCamera` with authored transform, lens, clipping and 1920 × 1080 source resolution. The stage and archive share the same frame rate and frame range. |

## 1. Play and swap the group

The core package and Xcode resolve CMCaptureKit at `6de4c09`. Compact v3 archives can declare eight or 48 people per frame. Full v2 archives and their shared frames retain the eight-person limit. Mocap Data sends all detections on **Mocap Frame**. The stage filters them using its **Confidence** and **Maximum Bodies** inputs. [Compact archive reader](https://github.com/jvcleave/CMCaptureKit/commit/6de4c09ecbabb04bcded04e670a24d9edcaf76d9)

| Verification in the Debug Fabric renderer | Result |
| --- | --- |
| Desktop recording, **Maximum Bodies** 48, **Confidence** 0.18 | The stage drew five Estella instances at frame 167. At frame 4074 it drew 20 distinct recorded poses at their recorded placements with both Estella and Estella2. |
| Character switching | Switching A/B/A at frame 4074 reproduced A’s original pixels. On the next two frames, switching to B and back to A drew 18 and 17 instances. Reducing **Maximum Bodies** to eight at the peak drew eight. |
| Capacity and compatibility | A generated compact v3 frame drew all 48 instances. The core reader rejected counts above each declared capacity. The stage rejected shared frames containing nine v2 or 49 v3 detections. Existing full v2 and eight-capacity v3 samples still rendered. |

Estella2 uses 594,541 vertices and 1,133,065 triangles across the model. Its largest part, `Nerves_brain`, has 161,249 vertices and 966,786 triangle indices. The group checks used the existing [character import limits](../../../README.md#performer).

## 2. Assign a material to Face

**Character Inspector** lists the available **Material Regions** by mesh. The plug-in uses MessUSDZImportKit’s validated triangle membership. In A’s inspector, select **Face** on `/Human/body` to expose **Face Material**. The saved inlet uses the stable ID `skin.face`. [Character Inspector](../../../README.md#character-inspector) · [Creator region contract](https://github.com/jvcleave/MessCharacterCreator/blob/7a29ea3b144f9019828622f4ebbdbb78911e6d99/docs/internal/architecture/EXPORT_FORMATS.md#usdz-material-regions)

The local **Creator Group Playback** scene wires a **Physical Material** into A’s **Face Material** and publishes its **Base Color** as **Face Color**. At recording frame 167, all five Estella instances drew the same 4,270 Face triangles, verified against the USDZ subset. The rest of the body drew the complementary indices using the same posed vertices.

After a graph save and reload, the renderer selected A at frame 599, B at 600 and A again at 1200. Changing A’s color left B’s rendered pixels identical. Disconnecting the Face wire restored the underlying material. Reconnecting it reproduced the original pixels. A separate check combined Face, Neck and a whole-body replacement on the same mesh.

## 3. Frame the performance with the USDZ camera

In **Performer Stage → Settings**, **Choose Source Camera USDZ…** selects the matching Creator scene independently of the character slots. The importer opens a USD stage masked to `/MocapScene/SourceCamera` and its ancestors. The stage applies the camera’s world placement to the live capture space once. **Performer Stage Camera** takes **Camera Transform** and **Camera Lens** from the stage. An empty lens inlet uses the existing **Source Size** framing. [Stage camera ports](../../../README.md#performer-stage-camera) · [Camera-only importer revision](https://github.com/jvcleave/MessUSDZImportKIt/commit/db1a84a1b41a3e14f913656ad58a2ec694872091)

The BLACKPINK export specifies 1920 × 1080, a 16.00946° vertical field of view, clipping from 0.01 to 1,000,000 meters, and a camera position of (0.7150754, −0.2658972, 5.113586) meters. A standalone camera read peaked at about 33 MiB resident memory. The earlier full-scene import measured about 1.1 GiB.

At recording frames 167 and 4074, Fabric rendered five and 20 performers. The maximum difference between Fabric’s projected pelvis positions and OpenUSD’s posed skeletons through the authored camera was under 0.001 pixel at 1920 × 1080, including the outermost performers. Seeking back and switching A/B preserved the shot. The lens also passed square-viewport fitting and disconnect/reconnect checks.

## 4. Assemble and verify the example

Adapt a copy of **Character Switching**. Its two saved character sources reopen as **Performer** nodes with standalone **Visible** off and their **Character** wires intact. Select Estella and Estella2 on those nodes. For newly added Performers, turn **Visible** off. Leave each Performer’s motion archive unset and its **Mocap Frame** inlet unconnected so only the stage draws the group. [Performer settings](../../../README.md#performer)

| Source | Destination in the new scene |
| --- | --- |
| Estella Performer · **Character** | A’s **Character Inspector** → **Performer Stage · Character A** |
| Estella2 Performer · **Character** | **Performer Stage · Character B**, through B’s inspector if using anatomy visibility |
| **Mocap Data** · **Mocap Frame** from `frames.bin` | **Performer Stage · Mocap Frame** |

Keep the example’s frame-driven switch on the stage’s **Character Index**. Publish **Frames per Character** with a default of 600. Publish **Maximum Bodies** on the stage and **Face Color** on A’s material. Keep the scene lighting and select the authored USDZ camera for the opening shot. Start with frame 167 and choose a visible body count that makes the faces and poses easy to read. Keep the 20-person peak accessible on the same timeline.

Run the [core tests](../../../README.md#tests), build the plug-in, and verify the graph in the workspace's Xcode Editor. Play, pause, seek backward and export a representative frame. Reopen the scene with its assets relocated together and check the published controls, pose, face boundary and camera in preview and export. Confirm existing [character examples](../../../README.md#use-in-fabric) still open. Keep the Desktop exports local during development and use reviewed distributable assets for the published example.

## 5. Play Creator BVH takes (planned)

### Motion Data

Extend **Mocap Data** to accept Creator Motion Clip Session `.bvh` files alongside CoMotion recordings. Display the node as **Motion Data**, show the selected filename, and use **Time**, **Loop**, and **Playback Rate** for both formats. Display the shared port as **Motion Frame** on the source, **Performer**, and **Performer Stage**. Preserve the serialized node and port IDs, saved archive selections, and existing v2/v3 CoMotion payloads so older graphs reopen with their wires intact. [Current Mocap Data ports](../../../README.md#mocap-data)

Give BVH frames an explicit format identifier. Carry the sampled joint motion and root travel with enough hierarchy information to bind the take to either character. Leave **Source Size** empty for BVH, including when switching from a CoMotion recording. Reuse the example player’s Creator BVH parsing and rig-binding logic. Match joint names and parents, apply motion in the target rig’s bind axes, and retain its bone lengths. Report an incompatible hierarchy on the affected character. [Example player’s BVH implementation and verification](https://github.com/jvcleave/MessCharacterCreatorApp/blob/0950977aea4bc459917e00ec43db6bfc06b1e16f/docs/internal/handoffs/creator-bvh-playback.md)

### Performer Stage and Stage Camera

Draw one performer for a BVH take. Apply the stage’s **Position**, **Orientation**, and **Scale** to the character and its entire path. Switching **Character Index** mid-stride should preserve the playhead, facing, and root travel while each slot supplies its own proportions and inspector materials. Apply **Confidence** and **Maximum Bodies** to CoMotion detections.

Give **Performer Stage Camera** an **Auto** mode. For CoMotion, use the existing capture framing. For BVH, default to **Frame All**, a fixed shot that fits the character throughout the clip. Offer **Follow Character** to track root travel at a steady viewing angle and distance. Supply the full motion bounds and current root position from the stage in scene coordinates. Hold the shot through A/B swaps and use it in both preview and export. A scene can also use its own Fabric camera. [Stage camera ports](../../../README.md#performer-stage-camera) · [Example player’s camera behavior](https://github.com/jvcleave/MessCharacterCreatorApp/blob/0950977aea4bc459917e00ec43db6bfc06b1e16f/docs/guides/RECORDED_MOTION.md#play-a-creator-bvh)

### Verification

Creator’s reference player reads the local `Motion Clip Session 19.bvh` as 613 frames at about 120 fps. At frames 0, 306, and 612, both Otis and Estella2 produced 53 joint transforms and changed pose across the sampled frames. Use these frames for the Fabric playback comparison.

1. In a copy of **Otis Region Map**, replace **Stationary Pose** with **Motion Data** and select the local `Motion Clip Session 19.bvh` beside the scene. Set **Full Turn (seconds)** to zero and keep the orthographic camera. Scrub a clip with a walk and a turn. Check the root path, facing, and region materials. [Otis Region Map example](../../../README.md#otis-region-map-sample)
2. Compare the exporting Human’s pose with Creator at the same frame. Pause mid-stride, swap to a differently proportioned Human, and resume. Check for stretched limbs, a jump in placement, or a restarted take.
3. With **Performer Stage Camera**, seek to both ends of the walk in **Frame All**, then play in **Follow Character**. Swap A/B in each mode and compare a preview frame with its export.
4. Open an existing CoMotion graph, switch its source to BVH and back, then save and reopen. Verify the timing controls, group filtering, source framing, and saved connections.

## Separate follow-ups

Direct playback of baked USDZ performers, per-performer casting and tracking, materials on USD groups such as Nerves, and soundtrack playback can follow independently. The [earlier plan](https://github.com/jvcleave/FabricBodyMeshProvider/blob/0a93bed5f91f906ab692938f7b7372628d3e65d8/docs/internal/todos/CREATOR_USDZ_SUPPORT_PLAN.md) records the importer measurements, one-frame visibility fixture and proposed coverage for those features.
