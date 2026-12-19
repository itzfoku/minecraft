# Voxel Sandbox Prototype (`forcsidkmaybefinal`)

## Game concept

**Title:** Voxel Sandbox Prototype (`forcsidkmaybefinal`)  
**Genre:** 3D first-person voxel sandbox  
**Engine:** Godot 4.7 · GDScript (tested with Godot 4.8)  
**Status:** Playable prototype · December 2026

Explore a procedurally generated world of mountains, forests, snowy terrain, deserts, rivers, oceans and caves, collect resources, craft building materials and reshape the terrain. The project uses its own voxel generation, chunk meshing, player collision, inventory interface and blocky character model.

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
| Hold left mouse button | Mine a block; release to cancel |
| Right mouse button | Place the selected block / open a workbench or furnace |
| Hold right mouse button with food selected | Eat one fruit (release to cancel) |
| 1–9 or mouse wheel | Select a hotbar slot |
| E / Tab | Open or close the inventory |
| Esc | Close the inventory or open the pause menu |

### Terrain generation v2

The default world uses a separate seed and save directory, `user://saves_v2/`. The 96-block height leaves room for mountains and underground exploration. Nine biome types are selected from independently seeded climate, continental and relief fields: plains, forest, desert, taiga, snowfield, mountains, ocean, river and beach. River banks are blended into the surrounding terrain. Tree roots are determined in world coordinates, including roots outside the current chunk, so vegetation remains consistent across chunk boundaries. Three mineral deposits (coal, iron and copper ore) appear underground alongside 3D noise caves. Pine logs can also be crafted into planks. Coal ore drops coal; iron and copper ore can be processed in a furnace. Sand gravity, flowing water, underwater oxygen and hostile creatures are not yet implemented.

Fog follows the chunk radius, and sunlight, ambient lighting and the connected water surfaces have been adjusted for the new terrain. Solid chunk boundaries still retain their own faces for simple streaming; shared water sides are suppressed and a neighboring water mesh may be rebuilt after an edge edit.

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
- The inventory has **27 backpack slots**, **9 hotbar slots** and a maximum stack size of **64** (tools do not stack).
- When closing the inventory, held items and crafting ingredients are returned to available storage. If a held item cannot fit, the inventory stays open; leftover crafting ingredients remain in their grid until space is available.
- The original blocky explorer preview follows the mouse pointer and animates while the inventory is open. It has olive clothing, tan cuffs and a bare hand. The matching first-person arm shows the selected item, sways during movement and animates when breaking or placing blocks.

| Recipe | Result |
| --- | --- |
| 1 deciduous or pine log | 4 planks |
| 2 planks stacked vertically | 4 sticks |
| 4 planks arranged in a 2×2 square | 1 workbench |
| Coal or charcoal + stick | 4 torches |
| 4 stone | 4 stone bricks |
| 4 sand | 2 sandstone |
| 8 stone around an empty center | 1 furnace |

Place and right-click a workbench to access the 3×3 grid. The 27 recipes include wooden, stone, iron and copper pickaxes, axes, shovels, swords and hoes, with original pixel-art icons and extruded held/drop models. Patterns can be moved within a grid and mirrored horizontally. Click **Рецепты** to browse recipes that fit the active grid and **Заполнить сетку** to transfer ingredients from storage into an empty grid. Shift-click the result to craft as many complete batches as storage permits. Tools now have durability and material-dependent mining speeds. Combat and farming interactions remain planned.

### Mining and tool progression

Hold the break-block action to mine. The target develops six procedurally generated fracture stages and a progress bar; the arm swings repeatedly. Changing the target or selected item, releasing the action, opening a panel or pausing resets progress. After a completed break there is a short 0.16-second interval before the next block. No drops or durability changes occur until a block is actually removed.

| Tool material | Durability (uses with the correct tool) | Preferred-tool speed multiplier | Harvest tier |
| --- | ---: | ---: | ---: |
| Wood | 72 | 2.8× | Stone and coal |
| Stone | 160 | 4.6× | Iron and copper ore |
| Copper | 230 | 5.5× | Iron and copper ore |
| Iron | 320 | 7.3× | Iron and copper ore |

This is the project's own balance. Pickaxes harvest stone, sandstone, masonry, furnaces and ore. Axes speed up wood, shovels speed soil/sand/snow/gravel, hoes clear foliage, and swords can cut foliage. An unsuitable tool can destroy a mineral block slowly but yields no resource; the progress meter warns about this. Bedrock, water and air cannot be mined. Tools consume one durability on correct use, two on other block types (except torches), and break at zero. Durability bars appear in inventory and hotbar; exact condition appears in the inventory hover text. Moving a tool between slots preserves its individual condition. The prototype's starting building supplies remain unchanged; six forest fruits are included in the last backpack slot. Combat, repairs, farming and player/inventory saves are not yet implemented.

### Survival: health, hunger and food

The gameplay HUD shows health and hunger (both start at 20). Walking, sprinting, jumping and elapsed simulation time reduce hunger; sprinting and fast swimming require more than 4 hunger. With at least 15 hunger, lost health regenerates by one point every three seconds and consumes hunger. Empty hunger causes one health damage every four seconds. The world continues while the inventory is open but pauses in Settings.

Falls of up to three blocks are safe. Longer falls deal two health points per additional block (rounded upward); entering water clears fall distance. The calculation uses the actual resolved position and detects water during vertical collision subdivisions, rather than using frame rate or impact velocity. A brief protective fall is allowed when spawning above terrain.

Select a **forest fruit** and hold the place/interact action (right mouse button by default) for 0.85 seconds to eat. Release or change slots to cancel. Each completed eating action consumes one item; press again for another. A forest fruit restores 2.5 hunger; roasting it in the furnace produces a roasted fruit that restores 5. Every third harvested foliage block drops a fruit instead of foliage, so placing and re-breaking foliage cannot produce unlimited food without consuming blocks. Food has its own original icons and held/drop meshes and cannot be placed in the world.

At zero health, movement, mining, inventory pickup and world interaction stop and a death screen appears. Respawning reloads the original spawn region and finds a safe available location. Health and hunger reset; the backpack, hotbar, crafting grids, cursor stack and tool condition are kept (a deliberate prototype rule). Player and inventory persistence across application restarts is still planned.

### Furnace

Place the crafted furnace and right-click it. Add sand, a log or ore to the upper slot and wood, sticks, coal or charcoal to the lower slot. Each batch takes four seconds of fuel. The output slot accepts glass, charcoal, coal, iron or copper ingots, and roasted fruit. Furnace contents and remaining burn time persist in `furnaces.dat` on inventory close or normal game exit; processing pauses while the chunk is unloaded. Empty the furnace before breaking it. Player inventory remains session-only.

## Current progress

- [x] **Procedural world (v2):** 16×96×16 chunks, nine biome types, continuous climate and relief noise, river valleys, oceans, sandy shores, underground caves and mineral deposits. Deciduous and conifer trees use world-coordinate roots and can span chunk boundaries. Ten new natural block types use original procedural textures.
- [x] **Persistent world seed:** `world_seed.dat` stores the seed between sessions. Coordinate-seeded random generation keeps new chunks and trees consistent regardless of exploration order.
- [x] **Chunk streaming and saving:** nearby chunks load in distance order; modified chunks are saved when unloaded or on normal window closure. Existing chunk saves are preserved.
- [x] **First-person movement:** custom AABB voxel collision with subdivided vertical sweeps, directional sprint and wall cancellation, 1.25-block jumps with held-key repeat, crouch edge protection, low-space crawling, smooth camera motion and sprint FOV. Opening the inventory no longer suspends gravity.
- [x] **Block interaction and mining:** target highlighting within five blocks, timed harvesting, six fracture stages, tool requirements and durability, placement and player-overlap checks.
- [x] **Inventory and hotbar:** redesigned UI, stack splitting, merging, swapping, quick transfer and held-item display.
- [x] **Crafting and smelting:** 27 recipes, two grid sizes, mirrored/translated patterns, recipe guide and autofill, bulk crafting, 20 tools, furnace storage and original item models.
- [x] **Avatar and viewmodel:** original procedural blocky character, cursor-following head movement, idle animation, matching first-person hand and swing animation.
- [x] **Item drops:** rotating 3D pickups, terrain-aware landing, falling when support is removed, magnetic pickup and inventory capacity checks.
- [x] **Performance optimization:** flat-index face checks, mesh instance reuse, single-chunk rebuilds, chunk queues updated on chunk crossings, and disabled portrait rendering while the inventory is closed.
- [ ] **Water simulation (partial):** shallow-water wading, swimming up/down, directional fast swimming with a lower hitbox, and jumping out onto shore work. Flowing water, underwater visual effects and oxygen are still missing.
- [ ] **Player/inventory persistence:** world blocks and seed are saved, but inventory contents and player progress are still session-only.
- [x] **Foliage and torches:** leaf cutout faces preserve terrain behind them, with denser green canopies and matching inventory icons. Torches use a slender 3D model in the world, hand and drops, a non-solid selection volume, and up to 12 nearby warm lights (without shadows).
- [ ] **Sound:** valid footstep audio is still needed.
- [x] **Pause and settings:** five sections, persistent preferences, validated rebindable controls and live graphics/audio/camera options.
- [x] **Survival foundations:** health and hunger, stamina limits, regeneration, starvation, height-based fall damage, food and furnace roasting, death screen and safe respawn with inventory retention.
- [ ] **Day/night, creatures, title screen and graphical world selection:** planned.

## Performance

Measurements from the chunk optimization update, comparing the previous and optimized code on the same headless Linux/Godot 4.8 environment. The values are approximate median CPU times for repeated block edits.

| Block edit | Before | After | Improvement |
| --- | ---: | ---: | ---: |
| Inside a chunk | 13.2 ms | 5.4 ms | 2.4× |
| At a chunk corner | 41.9 ms | 5.4 ms | 7.8× |

The original optimization reused mesh nodes and retained owned chunk boundaries. In the v2 terrain, water additionally hides connected side faces and may rebuild its neighbor after an edge edit. Hidden solid faces along shared chunk boundaries are not removed yet.

The optimized prototype passed 28 automated checks covering inventory, crafting, movement of dropped items and chunk persistence. The subsequent visual redesign also passed headless UI layout, inventory, crafting and avatar/hand positioning checks at multiple window sizes. These tests do not measure actual rendered FPS; the earlier timings predate the foliage, torch and terrain v2 updates. Nine additional headless checks passed for the cutout geometry, torch mesh, targeting, collision and light removal. The screenshots below show the updated visuals in Godot's Compatibility renderer.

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

### Terrain regression tests

All 23 terrain checks passed in Godot 4.8 (including seed determinism, biome coverage, caves, ores, cross-chunk trees, safe spawn, taller-chunk persistence, new item icons and water boundaries). All 30 movement and 26 settings checks still passed, for a total of 79 checks. The legacy generator was also compared against the previous source for three chunk coordinates with the same seed; all cells matched exactly. The graphical terrain captures below use seed 42 in the Compatibility renderer. Actual FPS on a physical GPU has not been profiled.

```sh
godot --headless --path . --script res://tests/terrain_test.gd
```

### Crafting regression tests

All 47 crafting checks passed, including translated and mirrored recipes, cursor capacity, batch crafting, autofill, guide filtering, tool stacking, models and furnace processing/persistence. The 30 movement, 26 settings and 23 terrain checks also passed (126 total).

```sh
godot --headless --path . --script res://tests/crafting_test.gd
```

### Mining regression tests

All 33 mining checks passed, covering timing, cancellation, tool tiers, harvest restrictions, durability, slot transfers, completed world edits, furnace protection, unloaded chunks and progress UI state. The 126 previous tests also passed (159 total). These are headless Godot 4.8 tests; rendered fracture appearance and macOS performance still require graphical verification.

```sh
godot --headless --path . --script res://tests/mining_test.gd
```

### Survival regression tests

All 33 survival checks passed, including gameplay rates, real falls and water landings, hunger-based sprint restrictions, eating cancellation/consumption, roasting, non-placeable food, finite leaf drops and death/respawn inventory retention. All 159 earlier checks also passed (192 total). The movement scenarios now reset health and hunger independently. These tests run headlessly; the rendered HUD and death screen still require graphical verification.

```sh
godot --headless --path . --script res://tests/survival_test.gd
```

## Terrain v2 screenshots

Actual generated world views using a debug aerial camera at 1280×720 in the Compatibility renderer.

![Snowy mountains and conifer forest](screenshot_mountains.jpg)

![Desert hills and neighboring forest](screenshot_desert.jpg)

![Snow-covered trees and waterside terrain](screenshot_snow.jpg)

## Interface screenshots from earlier updates

Actual earlier in-game captures at 1280×720 from the inventory, torch and settings updates, using Godot 4.8's Compatibility renderer on Linux. The backgrounds use the earlier terrain; the interfaces still apply. The inventory contains example items to demonstrate crafting.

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
3. Holding the break action accumulates progress using the target's hardness and the selected tool. Upon completion, the block is removed and its chunk is marked dirty and rebuilt (and a neighboring water edge when needed). An eligible resource drops, and the tool loses durability. The drop falls using voxel terrain checks.
4. Right-click opens a workbench if targeted; otherwise it places the selected item in the adjacent space if the player does not overlap it and consumes one item from the active stack.
5. For a successful break or placement, `swing_hand()` animates both the position and rotation of the camera-relative hand pivot. It moves forward for 0.095 seconds and returns to its idle transform over 0.155 seconds. Movement bobbing, mouse sway and equip motion are handled in the player update.

**Predicted effect of a specific change:** Increasing the ray step size from 0.05 to 0.8 would reduce the maximum number of samples from 100 to 6, though it could skip voxels near corners and produce inaccurate placement positions. A future grid-traversal algorithm could improve raycast efficiency without relying on fixed distance samples.

## Project structure

| File | Responsibility |
| --- | --- |
| `project.godot` | Project settings, input actions and startup scene |
| `world.tscn` | Main world scene |
| `world.gd` | Seed, legacy generation, streaming, meshing and chunk storage |
| `terrain_generator.gd` | World-coordinate biomes, relief, caves, ores and cross-chunk trees |
| `terrain_blocks.gd` | Original natural block textures and IDs |
| `tests/terrain_test.gd` | Terrain, persistence and block integration checks |
| `player.tscn` / `player.gd` | Player, camera, movement, block interaction and inventory logic |
| `tests/movement_test.gd` | Isolated movement regression checks |
| `game_settings.gd` | Preference validation, persistence and input mappings |
| `settings_menu.gd` | Pause and settings interface |
| `tests/settings_test.gd` | Settings regression checks |
| `pack_ui.gd` | Inventory, hotbar, crafting, recipe guide, furnace UI and item display |
| `crafting.gd` | Recipe matching, smelting recipes and fuel durations |
| `craft_items.gd` | Item IDs, stack limits, durability, food values, original icons and meshes |
| `survival.gd` | Health, hunger, regeneration, starvation and fall damage rules |
| `tests/survival_test.gd` | Survival and food integration regression tests |
| `mining.gd` | Block hardness, harvest tiers, speed, drops and wear rules |
| `mining_cracks.gd` | Cached procedural fracture textures and overlay shader |
| `tests/mining_test.gd` | Mining, wear, drop and inventory transfer regression checks |
| `furnace.gd` | Fuel and smelting state machine |
| `tests/crafting_test.gd` | Crafting, recipe guide, item models and furnace regression checks |
| `explorer.gd` | Procedural 3D avatar, first-person arm and animations |
| `item_drop.gd` | Dropped-item motion, voxel terrain collision and pickup |

## Semester 2 roadmap

| Feature | Description | Priority |
| --- | --- | --- |
| Player and inventory saves | Save player position, backpack, hotbar and crafting contents. | High |
| Tool progression | Add tool repair, combat and farming interactions. | Medium |
| Lighting and audio | Improve lighting, add wall-mounted torches and support rules, replace placeholder audio and add meaningful sound feedback. | High |
| World generation | Expand cave entrances, biome vegetation and underground variety. | Medium |
| Rendering and streaming | Cull shared chunk boundary faces, improve raycasting, and profile graphical FPS on actual hardware. | Medium |
| Game menus | Add a title screen and world selection; expand the existing pause and settings menus. | Medium |
| Survival and exploration | Add a day/night cycle, environmental challenges, oxygen and original creatures. | Medium |

## Save compatibility

The default v2 world uses `user://saves_v2/`, including its own persistent seed and 96-high chunks. **Existing saves in `user://saves/` are left intact.** To return to an old world, launch the project with the legacy flag:

```sh
godot --path . -- --legacy-world
```

Legacy mode uses the previous generator and the original 64-high chunk file format. Saves made before the earlier seed fix still cannot recover their missing original seed. No terrain migration deletes or overwrites existing worlds.
