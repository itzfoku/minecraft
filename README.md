# Voxel Sandbox Prototype (`forcsidkmaybefinal`)

## Game concept

**Title:** Voxel Sandbox Prototype (`forcsidkmaybefinal`)  
**Genre:** 3D First-Person Voxel Sandbox (Godot 4.7)

The player explores a procedurally generated 3D voxel world with rolling terrain, trees, and water, mining blocks and placing new ones from a hotbar to reshape the environment. They collect dropped block items and manage them in an inventory and crafting interface to gather materials and build structures.

## Inventory and explorer update

Open the pack with E or Tab. Left-click picks up, merges or swaps stacks. Right-click takes the larger half or places one item. Shift + left-click moves items between the backpack and the hotbar. Close with E, Tab or Esc. If a held stack cannot fit, free a slot before closing.

Craft one log into four planks. Arrange four planks in a square to make a workbench. Place it and right-click for the larger grid. Logs retain ID 5, including previously saved blocks. New workbenches use ID 9. Inventory contents are still session-only.

The blocky field-worker preview follows the pointer while the pack is open. Its olive sleeve, tan cuff and bare hand also appear in first-person view with the selected item. The compact parchment-colored pack uses square inset slots and a separate dark gameplay hotbar. Drops now sample voxel terrain to land. Each chunk owns its boundary faces, so edits rebuild only the affected mesh.

## First semester snapshot

The checklist, screenshots, code walkthrough and roadmap below describe the earlier prototype.

- [x] **Procedural chunk world generation (`world.gd`):** Generates 16x64x16 voxel chunks around the player using `FastNoiseLite` Perlin terrain height, oak trees (`_build_tree_in_chunk`), water below sea level (`y = 24`), face-culled `ArrayMesh` geometry, and chunk saving/loading to `user://saves/`.
- [x] **First-person movement & custom AABB voxel physics (`player.gd`):** Supports walking, sprinting (`Ctrl` or double-tap `W` with FOV transition), jumping, view bobbing, sneak height interpolation (`1.8` to `1.5`), sneak edge-holding to prevent walking off ledges, ceiling head-clearance checks, strict Y-axis snapping, and anti-void recovery teleport.
- [x] **Block targeting, breaking, placing & viewmodel (`player.gd`):** Uses a 5-block voxel raycast (`raycast_voxel`) with a wireframe `SelectionBox` outline, LMB block breaking, RMB block placement with player AABB overlap checks, and a procedural pixel-textured Steve arm (`setup_viewmodel`) with a tweened swing animation (`swing_hand`).
- [ ] **Water & swimming (partial):** Detecting water block ID `8` at player height, reduced water gravity, slower swim speed, and upward swimming with Jump work in `player.gd`; flowing fluid simulation, underwater tinting, and oxygen mechanics are not implemented yet.
- [ ] **Inventory, hotbar & crafting UI (partial):** The 9-slot hotbar (`1`–`9` / mouse wheel), 27-slot inventory (`E` / `Tab`), slot swapping, and a single 2x2 crafting recipe (4 blocks of ID `4` into ID `5`) work in `player.gd`; the 3x3 workbench grid opens on right-clicking block ID `5`, but `_check_workbench_recipe()` is empty (`pass`) and the 3D `SkinViewport` preview uses a placeholder capsule-and-box figure.
- [ ] **Item drops & chunk collision (partial):** Breaking blocks spawns rotating, bobbing 3D drops (`item_drop.gd`) with impulse, a 0.5 s pickup delay, and magnetic flight toward the player inside an `Area3D` radius (`1.5`), but `world.gd` chunk meshes do not generate `StaticBody3D` colliders, so drops cannot rest on terrain via `move_and_slide()`.
- [ ] **Torches & audio effects (partial):** `_spawn_torch_light()` and `_play_sfx()` exist in `player.gd` and torches (ID `7`) are in the starting hotbar, but placing a torch does not trigger `_spawn_torch_light()`, ID `7` falls back to stone in `world.gd`, and `grass_step.ogg` / `stone_step.ogg` are invalid placeholder files (`valid=false`).
- [ ] **Underground cave generation:** `cave_noise` is initialized in `world.gd`, but is not yet called inside `_calculate_chunk_data()` to carve caves.
- [ ] **Day/night cycle, survival stats & mobs:** Dynamic sun rotation, player health/hunger/fall damage, and entities/mobs are not yet implemented.
- [ ] **Main menu, pause menu & settings:** Title screen, pause menu, and configurable graphics/controls UI remain to be built.

## Prototype screenshots

![First-person exploration and voxel terrain view](screenshot_1.jpg)
*Caption: First-person view overlooking procedurally generated grass terrain and oak trees, showing the center crosshair, the Steve arm viewmodel, and the bottom 9-slot hotbar.*

![Inventory and crafting interface view](screenshot_2.jpg)
*Caption: In-game inventory screen (`E` / `Tab`) open above mined terrain blocks, showing the 27-slot inventory, 9-slot hotbar, 2x2 crafting grid with result slot, and placeholder 3D character preview.*

## How one feature works

**Feature:** Block Targeting, Breaking/Placing, and Arm Swing Animation  
**Files & Controlling Code:** `player.gd` (`raycast_voxel()`, `_create_selection_box()`, `_unhandled_input()`, `_overlaps_player_aabb()`, `swing_hand()`) and `world.gd` (`get_block_id()`, `set_block_id()`, `build_chunk_mesh()`).

- **What triggers it:** Every frame in `_process()`, `raycast_voxel(5.0)` runs from the player camera to update the target highlight. Pressing the Left Mouse Button (`MOUSE_BUTTON_LEFT`) or Right Mouse Button (`MOUSE_BUTTON_RIGHT`) while the mouse is captured (`Input.MOUSE_MODE_CAPTURED`) triggers block breaking or placement inside `_unhandled_input()`.
- **How it works:**
  1. `raycast_voxel(5.0)` steps forward along `-camera.global_transform.basis.z.normalized()` in increments of `step_size = 0.05` units up to `5.0` units, converting each sample point into integer voxel coordinates (`floor`) and calling `world.get_block_id()`. When it hits a block that is neither air (`-1`) nor water (`8`), it returns a dictionary with `hit: true`, `block_pos`, `place_pos` (`prev_pos`), `normal`, and `id`.
  2. `_process()` moves the wireframe `SelectionBox` (`MeshInstance3D`) to `Vector3(hit_res.block_pos) + Vector3(0.5, 0.5, 0.5)` when `hit` is true, or hides it otherwise.
  3. On **LMB**, if `target_pos.y >= 0` and the block is breakable, `world.set_block_id(Vector3(target_pos), -1)` clears the block and rebuilds the chunk mesh (plus neighbor chunks if on a chunk boundary), `swing_hand()` runs, and an `item_drop.gd` instance spawns at the block center with a random impulse.
  4. On **RMB**, if the active hotbar item has `id != 0` and `_overlaps_player_aabb(place_grid_pos)` is `false`, `world.set_block_id(Vector3(place_grid_pos), active_item.id)` places the block, decrements the stack, updates the UI, and calls `swing_hand()`.
  5. `swing_hand()` kills any active `swing_tween`, resets `hand_pivot` (`Node3D`) to `HAND_IDLE_POS` and `HAND_IDLE_ROT`, and tweens `rotation_degrees` to `Vector3(-75.0, -10.0, 10.0)` over `0.08` s before easing back to `HAND_IDLE_ROT` over `0.14` s.
- **What the player sees:** Aiming at any solid block within 5 blocks highlights it with a black wireframe outline (`SelectionBox`). Left-clicking swings the pixel-textured Steve arm down and across, removes the block, and pops out a small spinning item drop; right-clicking swings the arm and places the currently selected hotbar block onto the aimed face.
- **Predicted effect of one specific change:** Increasing `step_size` inside `raycast_voxel()` in `player.gd` from `0.05` to `0.8` would cut the maximum loop iterations from `100` down to `6`, slightly lowering per-frame raycast cost, **but** the ray would skip over block corners and thin edges and record inaccurate `prev_pos` values. The player would see the `SelectionBox` jump unpredictably between blocks and placed blocks would sometimes appear misaligned or fail to place against the visible face.

## Semester 2 roadmap

| Feature | Description | Priority |
| --- | --- | --- |
| Full Crafting & Workbench Recipes | Implement `_check_workbench_recipe()` and expand `_check_recipe()` in `player.gd` to support shaped and shapeless recipes for planks, tools, torches, and building materials, and align item/block IDs cleanly with `world.gd`. | High |
| Chunk Colliders & Item Drop Physics | Add `StaticBody3D` collision generation to `build_chunk_mesh()` in `world.gd` (or voxel collision for `item_drop.gd`) so dropped items rest on terrain instead of falling through non-colliding meshes. | High |
| Cave & Biome World Generation | Use the existing `cave_noise` (`FastNoiseLite`) inside `_calculate_chunk_data()` in `world.gd` to carve underground caves and introduce basic biome variation (stone hills, beaches, forests). | Medium |
| Dynamic Lighting, Torches & Day/Night Cycle | Connect `_spawn_torch_light()` when placing torches, give block ID `7` a proper torch mesh/material in `world.gd`, and rotate `Sun` with dynamic sky colors over time. | Medium |
| Audio Polish, Health & Pause/Main Menu | Replace invalid placeholder `.ogg` files with real footstep/block sounds, add player health and fall damage, and build a start/pause menu UI with world management and settings. | Low |
