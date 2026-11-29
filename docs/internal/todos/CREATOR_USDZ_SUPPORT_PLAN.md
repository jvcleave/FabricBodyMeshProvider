# Creator USDZ playback and character controls plan

Play Creator's baked USDZ scenes in Fabric from graph time, with their authored
cameras and performer visibility. Extend **Character Inspector** with material
targets for regions and groups. Add 48-person compact v3 archive support to
CoMotion playback.

## Current behavior

**Body Mesh Character** loads a mapped Rigged USDZ and drives it with CoMotion
poses from `frames.bin`. **Character Inspector** already exposes whole-mesh
visibility and material-binding overrides. **Body Mesh USDZ Camera** in the
working tree gets cameras through the mapped character importer.
[Plug-in usage](../../../README.md#body-mesh-character)

Fabric's **Model Mesh** animated three performers in a reduced copy of the
BLACKPINK export, including a one-frame appearance. A headless probe of the
original was still preparing meshes after 80 seconds. The current camera path
hit its 64 MiB source-file limit on the same input.

## Local verification fixtures

Use the refreshed files in `Downloads/SAMPLE_DATA` for integration checks.

- `BLACKPINK - 'How You Like That' DANCE PERFORMANCE VIDEO 04 - Mocap Scene.usdz`
  is the primary baked playback and camera fixture. It preserves the original
  export's 89 track IDs, animation, visibility, camera, and shared Human.
  The earlier `BLACKPINK - How You Like That - Tracked Group.usdz` includes
  the soundtrack for follow-up audio checks.
- `Estella.usdz` supplies one mapped 53-joint rig and 21 body material regions,
  including `skin.face`. The region sets partition all 24,904 exported body
  triangles and match the authored triangle hash. Use a separate fixture with
  an authored group for group-material checks.
- `frames.bin` is a compact v3 archive with a 48-person header, 4,320 frames,
  and a peak of 20 poses at frame 4074. Its pose counts match baked visibility
  on every frame. Use it with Estella for CoMotion playback. Use a generated
  48-pose frame and matching `tracks.bin` for full-capacity tracking checks.

## 1. Verify the shared importer

MessUSDZImportKit `0b5728c3`, the revision recorded by the MESS bundle,
includes verified material regions, animated rig visibility, and compact scene
validation. MessScene's 48-rig validation also
measured a reduction from 768 MB to 107 MB in its animation cache after sharing
skin buffers. [Importer validation](https://github.com/jvcleave/MessUSDZImportKIt/blob/0b5728c38eb8d04d4f5b74b40865f126424b7674/docs/internal/plans/usdz-import-validation.md)

An isolated release-mode probe returned a complete BLACKPINK import using
the `.maps` limits in 13.2 seconds, with 1,086 MiB peak sampled resident memory.
It extracted 89 rigs, 1,157 mesh parts, 12 textures, and
`/MocapScene/SourceCamera` at 16:9. The importer handled the absent confidence
samples, preserved the one-frame appearance at 102, and returned 20 visible
rigs at 4074. Estella imported with `.standard` limits and returned
`/Human/Rig` and all 21 material regions with zero reported issues.

- Measure allocations as the plug-in adopts the candidate, especially geometry
  and skinning shared across the 89 tracks. Use those results to choose the
  scene import limits. Keep USD composition and extraction in MessUSDZImportKit.
- Check a single-Human baked USDZ with the candidate. Record the tested revision
  and API requirements in the component handoff before changing the plug-in pin.

## 2. Play the baked scene and expose Source Camera

- Add a plug-in node that loads a baked USDZ by file reference, takes **Time**
  in seconds from the stage start, and outputs **Duration**. Resolve relative
  references through Fabric's existing asset path handling. A single-Human bake
  and a multi-performer **MOCAP SCENE** should use the same playback contract.
- Prepare data off the render thread. Publish a complete replacement on the
  render side when the requested source is ready. Share immutable bind geometry,
  skin weights, and textures for slots that reference the same Human. Reuse the
  plug-in's GPU skinning for all authored influences and keep an independent pose
  for each visible rig.
- Evaluate each animation channel at its authored times and apply held
  visibility before skinning and drawing. Use stage paths to identify rigs and
  retain exact `UInt64` track IDs where authored. Size track storage for the
  capture and reuse draw resources as performers appear and disappear.
- Read `Source Camera` from the same stage data. Let the existing **Body Mesh
  USDZ Camera** use that metadata through its file reference, including the
  authored lens, transform, clipping and aspect ratio. A camera queried on its
  own should use a stage read focused on camera metadata.

Verify the refreshed BLACKPINK scene at frames 101 through 103, where
`Mesh_84` appears only at 102, and at frame 4074, where 20 performers are
visible. Seek backward and forward, compare preview and rendered output at
those times, and check Source Camera framing at 1920 × 1080. Save and reopen a
graph using the asset. Measure frame evaluation at the 20-performer peak.

## 3. Target material regions and groups

- Use validated `creatorRegions` triangle membership from the shared importer.
  Add region targets to **Character Inspector** Settings using mesh path and
  stable region ID. Expose authored USD groups by prim path so a single material
  input can style a group such as **Nerves**.
- Build material draw ranges from the prepared mesh and keep its shared skinning
  inputs. Keep overrides on the character reference so two placements of one
  USDZ can have distinct looks. A region override takes precedence over a
  broader assignment within that placement. Clearing an inlet uses the next
  applicable assignment or the authored material.
- Style Estella's **Face** independently from its neighboring regions. In the
  group fixture, apply a group material and then override one child. Verify reset,
  save and reopen, and independent overrides on two views of the same asset.
  Keep whole-mesh and material-binding targets available for untagged USDZs.
- To target body regions in baked scenes, add the tags to Creator's shared
  `Human.usdc` and re-export. The BLACKPINK fixture has zero region subsets.
  Verify independent targets on two tracks of a tagged scene after adding
  export support in Creator. [Creator material region contract](https://github.com/jvcleave/MessCharacterCreator/blob/7a29ea3b144f9019828622f4ebbdbb78911e6d99/docs/internal/architecture/EXPORT_FORMATS.md#usdz-material-regions)

## 4. Accept 48-person CoMotion archives

The standalone CMCaptureKit `6de4c09` reader validated every frame of the
supplied `frames.bin` and decoded the 20 poses at frame 4074 on random access.

- Use CMCaptureKit `6de4c09` as the candidate for compact v3 support. Accept v3
  headers declaring eight or 48 people. Use the original eight-person capacity
  explicitly in the plug-in's full v2 reader.
- Update **Maximum Bodies** and shared-frame validation together. Keep
  performer IDs capture-scoped through **CoMotion Data**, including IDs on
  high-index detections in a 48-person frame.
- Verify 20 visible people at frame 4074 of the supplied `frames.bin` with
  **Maximum Bodies** set to 48 and **Confidence** set to 0.18. Check full v2,
  eight-capacity v3, and a generated 48-person frame with a matching tracking
  companion. Include high-index performer selection, missing-performer behavior,
  and an older saved graph.
  [48-person archive reader](https://github.com/jvcleave/CMCaptureKit/commit/6de4c09ecbabb04bcded04e670a24d9edcaf76d9)

This archive update can ship independently of baked USDZ playback.

## Workspace verification

Run the [core tests](../../../README.md#tests) and build the workspace plug-in.
Use generated fixtures for repeatable playback, region and archive regressions.
Keep the supplied data and earlier soundtrack export as local integration
fixtures. Verify discovery and preview in the workspace's Xcode Editor, and run
the existing character and archive sample graphs. Record the tested dependency and component revisions.

## Follow-up features

- Add a group cast map when one graph needs to assign models to many tracked
  performers. Base assignments on the existing capture-scoped performer IDs.
- Evaluate soundtrack playback and export synchronization on the shared stage
  clock after visual playback and camera framing pass.
- Revisit **Continue Loop** and `.messclip` import when there is a Fabric
  workflow that needs reusable single-character motion.
