# Kinetic Animator

free roblox studio animator plugin.

## install
1. grab `KineticAnimator.rbxmx` (or run `python3 build.py` to rebuild it from `src/`)
2. studio > Plugins tab > Plugins Folder, drop it in, restart studio
3. two toolbar buttons: **Kinetic Animator** (timeline) and **Kinetic Tools** (tools panel). both are dockable

## features
- spawn R6 / R15 / R7 / your avatar in one click
- R7 = r6 with a hip joint, export bakes it to plain r6
- make any parts/model animatable (plays in game natively)
- compact timeline with camera + vfx/sfx lanes, drag keys, right click to delete
- 12 easing styles, non-native ones get baked so game = editor
- rotate/move gizmo, snap, simple IK (drag a hand/foot), mirror flip / L>R / R>L
- onion skin: keys or time step, 0-3 before/after, any colour, opacity
- camera keys + camera view preview
- vfx: 12 built in presets, creator store import by id, retexture with your own ids
- sfx: built in sounds or any audio id
- undo/redo, data saved inside the rig

## using it in game
export makes `ReplicatedStorage.KineticAnims.<Rig>_Anim` + `ReplicatedStorage.KineticPlayer`.
upload the KeyframeSequence (the upload window opens on export), paste the id into **Anim ID** in Tools, then from a LocalScript:

```lua
local KineticPlayer = require(game.ReplicatedStorage.KineticPlayer)
KineticPlayer.Play(character, game.ReplicatedStorage.KineticAnims.MyRig_Anim)
```
camera is only touched if you keyed it. effects/camera run on whoever calls Play.

## kenney vfx textures (CC0)
download packs from kenney.nl (particle pack, smoke particles), bulk import them with studio's Asset Manager,
then paste a texture id into the **texture id** box with a VFX key selected.
