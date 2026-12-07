# Kinetic Animator

free roblox studio animator plugin.

## install
1. grab `KineticAnimator.rbxmx` (or run `python3 build.py` to rebuild it from `src/`)
2. studio > Plugins tab > Plugins Folder, drop it in, restart studio
3. two toolbar buttons: **Kinetic Animator** (main window) and **Kinetic Tools** (inspector)

## layout
- both are floating glass windows inside the viewport. drag the title bar to move, the side edges
  to make it wider / narrower, the corner grip for height. they remember where you left them
- main window: menu bar (File, Edit, Rig, Keys, Camera, Effects, View), rig picker, playback,
  time + frame, speed, Export. timeline groups fold (Scene, Body, Props). zoom slider bottom right,
  scroll the timeline to pan when zoomed
- inspector: tabs (Pose, Keys, Feet, Props, FX, Cam). every section folds and shows a summary when
  closed. the card on top shows what you've picked
- View > Reset Window Layout if a window ends up somewhere weird

## grain (optional)
upload `assets/KineticGrain.png` (Asset Manager > Bulk Import), copy its id and paste it into
`Theme.grain` in `src/Theme.luau` as `"rbxassetid://<id>"`, then rebuild

## features
- spawn R6 / R15 / R7 / your avatar in one click
- R7 = r6 with a hip joint, export bakes it to plain r6
- make any parts/model animatable (plays in game natively)
- compact timeline with camera + vfx/sfx lanes, drag keys, right click to delete
- 12 easing styles, non-native ones get baked so game = editor
- rotate/move gizmo, snap, simple IK (drag a hand/foot), mirror flip / L>R / R>L
- foot planting: plates under the feet, Plant L / Plant R locks a foot to the floor across time
  (no foot sliding), legs bend with 2 bone IK, toe stays put and the heel lifts when the body
  moves too far. baked into the export
- drag anything by hand (limbs use ik, the root slides) or use axis locked arrows that follow
  the rig's directions (Axes: Rig / Local). Advanced = lock hand dragging to a plane for diagonals
- Pin Feet: feet stay put while you move / rotate the body, so body and legs stay separate
- foot plates are draggable: click a plate, move/rotate it and the leg follows. plates can't go
  through the floor (Ground), the foot rides on its plate with an adjustable Sink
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

## example: pickaxe swing with sfx, vfx, throw + catch
1. Spawn Rig (R15 or whatever your game uses)
2. Props & Tools: Attach To = Right Hand, pick your pickaxe from the StarterPack dropdown
   (or select the pickaxe model anywhere and hit Add Selected). it's held with the tool's real grip
3. pose the swing, key it. drag the pickaxe while it's attached to fix how it's held
4. throw: playhead where it leaves the hand > select pickaxe > Detach Here, then key it flying
5. catch: key it near the hand, then Attach Here and it snaps back into the grip
6. drag a sound from the Toolbox into the game, select it, Add Selected Sound at the swing.
   click the event dot to edit volume / speed / start / length / fades
7. Add VFX (Impact Burst / Sparks) on the impact frame, tweak size / amount / colour in Selected Event
8. Add Shake + Add Marker "Hit" on the impact frame
9. 3d vfx: Add Selected any model you made (Attach To = None), Key Look with scale / fade to grow + fade it
10. Export, upload, paste the id into Anim ID

```lua
-- server script: everyone sees the swing, pickaxe, vfx, sfx
local KineticPlayer = require(game.ReplicatedStorage.KineticPlayer)
KineticPlayer.Play(character, game.ReplicatedStorage.KineticAnims.MyRig_Anim, {
	onMarker = function(name)
		if name == "Hit" then
			-- damage the rock here
		end
	end,
})
```
the tool they were holding gets unequipped during the animation and re-equipped after.
the pickaxe prop is removed when it ends. call it from a LocalScript too if you want camera keys / shake.

## shortcuts
- Z move, X rotate, V resize (props), L global / local axes
- K key the selected joint, Space play / pause
- tap an arrow or ring to click what's behind it, hold or drag to use it
