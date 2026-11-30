# New Features scene and Creator USDZ support

[New Features.fabric](../../../FabricScenes/New%20Features.fabric) builds on the [Character Switching example](../../../FabricScenes/Character%20Switching/Character%20Switching.fabric). One **Motion Data** node plays a group recording. **Performer Stage** poses one instance of the selected USDZ for each accepted detection. Switch the group every 600 rendered frames. Publish **Frames per Character**, **Maximum Bodies**, and **Face Color**. Open on a frame with several visible faces, through the source camera authored for the recording.

## Sample inputs

Use the four exports in `~/Desktop/SAMPLE_DATA` for local verification. Keep scene references portable when packaging the example.

| File | Role and observed contents |
| --- | --- |
| `frames.bin` | Sole motion source. The compact v3 header declares capacity for 48 people, 4,320 frames, 1920 × 1080 and 23.976 fps. At frame 167, five of six detections exceed the stage’s 0.18 confidence threshold for this example. The recording peaks at 20 on frame 4074, all above that threshold. Frame numbers here are zero-based. |
| `Estella.usdz` | Character A. The body has 21 authored region subsets, including Face (`skin.face`), Neck, and separate ears. Use the adjacent regions to check exactly which triangles receive the material. |
| `Estella2.usdz` | Character B. This export also has a mapped rig and the 21 regions, plus a Skeleton mesh and a Nerves group. If the outer surfaces look alike, give B its own inspector and copy the outer-mesh visibility settings from the [Nerves Visibility example](../../../FabricScenes/Nerves%20Visibility.fabric) to reveal the anatomy. |
| `BLACKPINK - 'How You Like That' DANCE PERFORMANCE VIDEO 04 - Mocap Scene.usdz` | Camera source. The stage contains a perspective camera at `/MocapScene/SourceCamera` with authored transform, lens, clipping and 1920 × 1080 source resolution. The stage and archive share the same frame rate and frame range. |

## 1. Play and swap the group

The core package and Xcode resolve CMCaptureKit at `6de4c09`. Compact v3 archives can declare eight or 48 people per frame. Full v2 archives and their shared frames retain the eight-person limit. Motion Data sends all detections on **Motion Frame**. The stage filters them using its **Confidence** and **Maximum Bodies** inputs. [Compact archive reader](https://github.com/jvcleave/CMCaptureKit/commit/6de4c09ecbabb04bcded04e670a24d9edcaf76d9)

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

Adapt a copy of **Character Switching**. Its two saved character sources reopen as **Performer** nodes with standalone **Visible** off and their **Character** wires intact. Select Estella and Estella2 on those nodes. For newly added Performers, turn **Visible** off. Leave each Performer’s motion archive unset and its **Motion Frame** inlet unconnected so only the stage draws the group. [Performer settings](../../../README.md#performer)

| Source | Destination in the new scene |
| --- | --- |
| Estella Performer · **Character** | A’s **Character Inspector** → **Performer Stage · Character A** |
| Estella2 Performer · **Character** | **Performer Stage · Character B**, through B’s inspector if using anatomy visibility |
| **Motion Data** · **Motion Frame** from `frames.bin` | **Performer Stage · Motion Frame** |

Keep the example’s frame-driven switch on the stage’s **Character Index**. Publish **Frames per Character** with a default of 600. Publish **Maximum Bodies** on the stage and **Face Color** on A’s material. Keep the scene lighting and select the authored USDZ camera for the opening shot. Start with frame 167 and choose a visible body count that makes the faces and poses easy to read. Keep the 20-person peak accessible on the same timeline.

Run the [core tests](../../../README.md#tests), build the plug-in, and verify the graph in the workspace's Xcode Editor. Play, pause, seek backward and export a representative frame. Reopen the scene with its assets relocated together and check the published controls, pose, face boundary and camera in preview and export. Confirm existing [character examples](../../../README.md#use-in-fabric) still open. Keep the Desktop exports local during development and use reviewed distributable assets for the published example.

## 5. Play Creator BVH takes

**Motion Data** accepts Creator Motion Clip Session BVH files and CoMotion recordings. Both share the timing controls and **Motion Frame** outlet. Existing graphs retain the original serialized node and port IDs and the CoMotion v2/v3 payloads. BVH frames identify their format and carry joint names, parents, translations, rotations and clip bounds. **Source Size** is empty for BVH. [Motion Data](../../../README.md#motion-data)

**Performer** and **Performer Stage** bind each BVH joint to the selected Human by name and parent, including Creator’s translation helpers. They retain target bone lengths and bind axes. The stage draws one performer and applies its transform to the entire path. Both stage slots consume the same sampled frame. [Creator reference player](https://github.com/jvcleave/MessCharacterCreatorApp/blob/0950977aea4bc459917e00ec43db6bfc06b1e16f/docs/internal/handoffs/creator-bvh-playback.md)

Connect the stage’s **Camera Lens** to **Performer Stage Camera**. For BVH, **Auto** and **Frame All** use fixed bounds over the whole clip. **Follow Character** uses pelvis-relative bounds. Framing includes both compatible slots so the shot holds through swaps. CoMotion continues to use capture framing. [Stage camera ports](../../../README.md#performer-stage-camera)

### Local verification

[Otis BVH Playback](../../../FabricScenes/Otis%20BVH%20Playback.fabric) pairs the supplied 613-frame take (about 120 fps) with Otis, 22 region materials, and a fixed orthographic camera. The local `Motion Clip Session 19.bvh` and `Otis.usdz` belong beside the scene.

Fabric’s GPU-skinned Otis body matched the Creator reference player within 0.000002 m across 150 sampled vertices at each of frames 0, 306, and 612. The stage held the shot through a paused switch to Estella2. A second check used Parthena’s taller skeleton and body mesh with Otis’s plain material. Her posed vertices matched Creator at the same three frames, and swapping mid-stride preserved both shots.

The renderer exercised standalone Performer, the transformed stage, explicit time, reverse playback, looping, clamping, and switching from BVH to CoMotion and back. A mismatched joint hierarchy produced a recoverable error and cleared the character. Selecting the original clip restored it. At frame 306 the preview and single-frame export had identical foreground silhouettes with the orthographic camera and with both stage camera modes.

## 6. Cast characters by recorded track ID

The [BLACKPINK Tracked Duet](../../../README.md#blackpink-tracked-duet-sample)
assigns Otis to track 9 and Rebecca to track 19. At frames 1882 and 1883,
track 19 moves from the fourth pose in `frames.bin` to the third. Both stages
kept their assigned poses through that change, backward seeks and a loop.
Seeking to frame 167 drew Otis alone, and seeking to frame 4074 drew the
assigned duet among 20 recorded tracks. Preview and export produced identical
foreground silhouettes at frames 1726 and 1883.

## Separate follow-ups

Direct playback of baked USDZ performers, materials on USD groups such as Nerves, and soundtrack playback can follow independently. The [earlier plan](https://github.com/jvcleave/FabricBodyMeshProvider/blob/0a93bed5f91f906ab692938f7b7372628d3e65d8/docs/internal/todos/CREATOR_USDZ_SUPPORT_PLAN.md) records the importer measurements, one-frame visibility fixture and proposed coverage for those features.
