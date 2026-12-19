# Voxel Sandbox Prototype (`forcsidkmaybefinal`)

## Game concept

**Title:** Voxel Sandbox Prototype (`forcsidkmaybefinal`)  
**Genre:** 3D first-person voxel sandbox  
**Engine:** Godot 4.7 · GDScript (tested with Godot 4.8)  
**Status:** Playable prototype · December 2026

Explore a procedurally generated world of hills, trees and water, collect resources, craft building materials and reshape the terrain. The project uses its own voxel generation, chunk meshing, player collision, inventory interface and blocky character model.

## Getting started

1. Clone the repository or [download the main branch as a ZIP](https://github.com/itzfoku/minecraft/archive/refs/heads/main.zip).
2. Open Godot 4.7 or a compatible newer version and import `project.godot`.
3. Press **F5** to run the main scene (`world.tscn`).

No additional plugins are required.

## Controls

| Input | Action |
| --- | --- |
| W / A / S / D | Move |
| Mouse | Look around |
| Space | Jump (hold to repeat) / swim upward |
| Ctrl + W or double-tap W | Forward sprint / fast swimming in deep water |
| Shift | Sneak / descend in water |
| Left mouse button | Break a block |
| Right mouse button | Place the selected block / open a workbench |
| 1–9 or mouse wheel | Select a hotbar slot |
| E / Tab | Open or close the inventory |
| Esc | Close the inventory or open the pause menu |

### Settings

Press **Esc → Settings** during gameplay. The world pauses while the menu is open. The original explorer-themed interface has five sections:

- **Camera:** FOV (45–110°), sprint FOV, view bobbing, crosshair and hotbar visibility.
- **Mouse and input:** sensitivity (10–250%), inverted Y and double-tap sprint.
- **Key bindings:** rebind movement, jump, sneak, sprint, inventory, block interaction, hotbar scrolling and slots 1–9 using keyboard or mouse. If a compatible binding is already in use, the actions swap keys. Escape is reserved for navigation; wheel input cannot be assigned to held movement actions.
- **Graphics:** chunk radius 2–5, brightness, shadows, MSAA (off/2×/4×), FPS limit, VSync, fullscreen and FPS counter. Display and renderer support may vary.
- **Audio:** master and effects volume. Existing placeholder footstep files still need replacement.

Settings apply directly to gameplay and are saved separately from the world in `user://settings.cfg`. Each section can be reset to its defaults. The render distance changes actual chunk loading, not just the camera.

### Movement physics

| Mode | Speed / measurement |
| --- | ---: |
| Walk | 4.3 blocks/s |
| Forward sprint | 5.6 blocks/s |
| Sneak / crawl | 1.3 blocks/s |
| Wading | 1.95 blocks/s |
| Swimming | 2.2 blocks/s |
| Fast swimming | 3.9 blocks/s (horizontal, looking straight ahead) |
| Jump height | 1.25 blocks |

Air steering preserves momentum without unbounded acceleration. Standing and crouching use 1.8- and 1.5-block collision heights; the low swimming/crawling pose is 0.62 blocks tall. A player exiting a low passage stands automatically when there is room. Shift prevents grounded steps off a platform, and walls cancel land sprinting. The inventory disables input but physics continues.

### Inventory and crafting

The redesigned inventory uses a compact, light parchment-colored panel, square recessed slots, a dark gameplay hotbar, item icons, stack counts and hover highlights.

- **Left-click:** pick up, place, merge or swap stacks.
- **Right-click:** pick up the larger half of a stack or place one item at a time.
- **Shift + left-click:** quickly transfer items between the backpack and hotbar.
- The inventory has **27 backpack slots**, **9 hotbar slots** and a maximum stack size of **64**.
- When closing the inventory, held items and crafting ingredients are returned to available storage. If a held item cannot fit, the inventory stays open; leftover crafting ingredients remain in their grid until space is available.
- The original blocky explorer preview follows the mouse pointer and animates while the inventory is open. It has olive clothing, tan cuffs and a bare hand. The matching first-person arm shows the selected item, sways during movement and animates when breaking or placing blocks.

| Recipe | Result |
| --- | --- |
| 1 log | 4 planks |
| 4 planks arranged in a 2×2 square | 1 workbench |

Place a workbench and right-click it to access the 3×3 grid. Both grids support the current recipes. More recipes and tools are planned.

## Current progress

- [x] **Procedural world:** 16×64×16 voxel chunks generated with Perlin noise, rolling terrain, vegetation and water below sea level.
- [x] **Persistent world seed:** `world_seed.dat` stores the seed between sessions. Coordinate-seeded random generation keeps new chunks and trees consistent regardless of exploration order.
- [x] **Chunk streaming and saving:** nearby chunks load in distance order; modified chunks are saved when unloaded or on normal window closure. Existing chunk saves are preserved.
- [x] **First-person movement:** custom AABB voxel collision with subdivided vertical sweeps, directional sprint and wall cancellation, 1.25-block jumps with held-key repeat, crouch edge protection, low-space crawling, smooth camera motion and sprint FOV. Opening the inventory no longer suspends gravity.
- [x] **Block interaction:** target highlighting within five blocks, breaking, placing and player-overlap checks.
- [x] **Inventory and hotbar:** redesigned UI, stack splitting, merging, swapping, quick transfer and held-item display.
- [x] **Basic crafting:** functional 2×2 and 3×3 crafting grids with log-to-planks and workbench recipes. Workbenches use block ID `9`, separate from logs (ID `5`).
- [x] **Avatar and viewmodel:** original procedural blocky character, cursor-following head movement, idle animation, matching first-person hand and swing animation.
- [x] **Item drops:** rotating 3D pickups, terrain-aware landing, falling when support is removed, magnetic pickup and inventory capacity checks.
- [x] **Performance optimization:** flat-index face checks, mesh instance reuse, single-chunk rebuilds, chunk queues updated on chunk crossings, and disabled portrait rendering while the inventory is closed.
- [ ] **Water simulation (partial):** shallow-water wading, swimming up/down, directional fast swimming with a lower hitbox, and jumping out onto shore work. Flowing water, underwater visual effects and oxygen are still missing.
- [ ] **Player/inventory persistence:** world blocks and seed are saved, but inventory contents and player progress are still session-only.
- [x] **Foliage and torches:** leaf cutout faces preserve terrain behind them, with denser green canopies and matching inventory icons. Torches use a slender 3D model in the world, hand and drops, a non-solid selection volume, and up to 12 nearby warm lights (without shadows).
- [ ] **Sound:** valid footstep audio is still needed.
- [x] **Pause and settings:** five sections, persistent preferences, validated rebindable controls and live graphics/audio/camera options.
- [ ] **Caves, biomes, day/night, survival, creatures, title screen and world selection:** planned.

## Performance

Measurements from the chunk optimization update, comparing the previous and optimized code on the same headless Linux/Godot 4.8 environment. The values are approximate median CPU times for repeated block edits.

| Block edit | Before | After | Improvement |
| --- | ---: | ---: | ---: |
| Inside a chunk | 13.2 ms | 5.4 ms | 2.4× |
| At a chunk corner | 41.9 ms | 5.4 ms | 7.8× |

Each chunk creates its own boundary faces; a block edit rebuilds only that chunk, and the existing mesh node is reused. The trade-off is that hidden faces along shared chunk boundaries are not removed yet.

The optimized prototype passed 28 automated checks covering inventory, crafting, movement of dropped items and chunk persistence. The subsequent visual redesign also passed headless UI layout, inventory, crafting and avatar/hand positioning checks at multiple window sizes. These tests do not measure actual rendered FPS; the earlier timings predate the foliage and torch rendering fix. Nine additional headless checks passed for the cutout geometry, torch mesh, targeting, collision and light removal. The screenshots below show the updated visuals in Godot's Compatibility renderer.

### Movement regression tests

The 30 automated movement checks passed in Godot 4.8, including jump height at different tick rates, sprint directions, platform edges, ceiling and wall collision, swimming, crawling, and inventory gravity. A separate graphical smoke test loaded all 49 initial chunks, moved and jumped in the generated world, opened the inventory while airborne and rendered a frame. The regression fixture does not touch saved worlds.

```sh
godot --headless --path . --script res://tests/movement_test.gd
```

### Settings regression tests

In Godot 4.8, all 26 settings checks and all 30 movement checks passed. The settings tests cover validation, rebinding and conflict swaps, file persistence, live preference application, pause/resume and HUD controls. A graphical smoke test also applied FOV, brightness, shadows, chunk distance and MSAA in the real world. VSync support depends on the display driver and has not been verified on macOS.

```sh
godot --headless --path . --script res://tests/settings_test.gd
```

## Current gameplay screenshots

Actual in-game captures at 1280×720 from the updated prototype, using Godot 4.8's Compatibility renderer on Linux. The inventory contains example items to demonstrate the crafting interface.

![First-person exploration with the redesigned hand and hotbar](screenshot_1.jpg)

*Procedural forest with corrected foliage, upright 3D torches, matching held torch and hotbar.*

![Redesigned inventory, 3D explorer preview and crafting grid](screenshot_2.jpg)

*New inventory panel, original 3D avatar, backpack slots, hotbar and a log-to-planks crafting example.*

![Camera settings](screenshot_settings.jpg)

*Camera and HUD preferences in the pause menu.*

![Keyboard and mouse bindings](screenshot_controls.jpg)

*Rebindable gameplay controls.*

![Graphics options](screenshot_graphics.jpg)

*Rendering options including the actual chunk radius, brightness, shadows and antialiasing.*

## How one feature works

**Feature:** Block targeting, breaking/placing and arm animation  
**Files:** `player.gd` (`raycast_voxel()`, `_unhandled_input()`, `swing_hand()`), `world.gd` (`set_block_id()`, `build_chunk_mesh()`), `item_drop.gd`.

1. During gameplay, `raycast_voxel(5.0)` samples points along the camera's forward direction at 0.05-unit intervals, converts them to voxel coordinates and checks block IDs. Air and water are skipped.
2. The hit supplies the targeted block and previous voxel position. The selection outline moves to the hit block, or is hidden if there is no hit.
3. Left-click removes the selected block, marks its chunk dirty and rebuilds only that chunk's mesh. A dropped item appears and falls using voxel terrain checks.
4. Right-click opens a workbench if targeted; otherwise it places the selected item in the adjacent space if the player does not overlap it and consumes one item from the active stack.
5. For a successful break or placement, `swing_hand()` animates both the position and rotation of the camera-relative hand pivot. It moves forward for 0.095 seconds and returns to its idle transform over 0.155 seconds. Movement bobbing, mouse sway and equip motion are handled in the player update.

**Predicted effect of a specific change:** Increasing the ray step size from 0.05 to 0.8 would reduce the maximum number of samples from 100 to 6, though it could skip voxels near corners and produce inaccurate placement positions. A future grid-traversal algorithm could improve raycast efficiency without relying on fixed distance samples.

## Project structure

| File | Responsibility |
| --- | --- |
| `project.godot` | Project settings, input actions and startup scene |
| `world.tscn` | Main world scene |
| `world.gd` | Seed, procedural generation, streaming, meshing and chunk storage |
| `player.tscn` / `player.gd` | Player, camera, movement, block interaction and inventory logic |
| `tests/movement_test.gd` | Isolated movement regression checks |
| `game_settings.gd` | Preference validation, persistence and input mappings |
| `settings_menu.gd` | Pause and settings interface |
| `tests/settings_test.gd` | Settings regression checks |
| `pack_ui.gd` | Inventory, hotbar, crafting UI and item display |
| `explorer.gd` | Procedural 3D avatar, first-person arm and animations |
| `item_drop.gd` | Dropped-item motion, voxel terrain collision and pickup |

## Semester 2 roadmap

| Feature | Description | Priority |
| --- | --- | --- |
| Player and inventory saves | Save player position, backpack, hotbar and crafting contents. | High |
| Crafting expansion | Add tools, building materials and torch recipes with a scalable recipe system. | High |
| Lighting and audio | Improve lighting, add wall-mounted torches and support rules, replace placeholder audio and add meaningful sound feedback. | High |
| World generation | Implement caves, vary biomes and improve vegetation. | Medium |
| Rendering and streaming | Cull shared chunk boundary faces, improve raycasting, and profile graphical FPS on actual hardware. | Medium |
| Game menus | Add a title screen and world selection; expand the existing pause and settings menus. | Medium |
| Survival and exploration | Add a day/night cycle, health, environmental challenges and original creatures. | Low |

## Save compatibility

World data is stored in Godot's `user://saves/` directory, including the persistent seed. Older saves created before the seed fix are retained, but their original seed cannot be recovered; newly generated terrain can therefore mismatch their existing borders. No migration deletes saved chunks.
