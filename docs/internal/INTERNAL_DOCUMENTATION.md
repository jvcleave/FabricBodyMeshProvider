# Internal Documentation

Start with the [README](../../README.md) for setup and sample scenes. The
[node port reference](../../Documentation/NodePorts.md) lists inlet and outlet
types and defaults. Follow [AGENTS.md](../../AGENTS.md) for engineering guidance.

## Implementation

- The [plug-in plan](todos/PLUG_IN_PLAN.md) covers the CoMotion archive contract,
  the core package and Fabric node boundaries, and Satin's four-influence limit.
- The [USDZ update plan](todos/USDZ_CHARACTER_MODEL_UPDATE_PLAN.md) defines
  Creator model selection, live CoMotion retargeting, and the 2.0 renderable.
- The [Character Inspector update plan](todos/CHARACTER_INSPECTOR_UPDATE_PLAN.md)
  covers graph-driven visibility and material overrides for mapped USDZ characters.
- The [New Features scene plan](todos/CREATOR_USDZ_SUPPORT_PLAN.md) covers
  group playback from 48-capacity archives, character swapping, Face materials, and the embedded USDZ camera.

## Verification

Use the [core test command](../../README.md#tests) and the
[sample scenes](../../README.md#use-in-fabric) for a Fabric playback check.
See [SampleData](../../SampleData/README.md) for local test archives.

## Handoffs

- [Recorded face playback](handoffs/creator-face-playback.md) covers the facial companion, HM08 target preparation, and strength verification.

- [Compact rig motion](handoffs/compact-rig-motion.md) records v2/v3 reader and Editor rendering verification.

Keep substantial Body Mesh Provider checkpoints in
`docs/internal/handoffs/<task-slug>.md`. Record the affected revisions, the
latest verification result, and the next exact action.
