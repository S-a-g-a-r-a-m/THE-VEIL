# AGENTS.md — AI Agent & Developer Architecture Guide for **THE VEIL**

**THE VEIL** is a **Lovecraftian Kerala Backwaters Dark Folklore Action RPG** built in **Godot 4.7** (`Forward Plus` renderer, `Jolt Physics`).

This document provides future AI coding agents and developers with the complete structural map, conventions, asset pipelines, and Git/LFS rules for the repository.

---

## 1. Repository Layout

The Git repository root is `/home/me/Videos/THE-VEIL`, and the **Godot 4.7 project root** (`res://`) is inside **`game/`**:

```text
THE-VEIL/
├── .gitattributes                  # Root Git LFS tracking (*.glb, *.res, *.png, *.jpg, etc.) & LF normalization
├── .gitignore                      # Ignores **/.godot/ editor cache; tracks *.import and *.uid
├── AGENTS.md                       # This architecture & convention guide for AI agents
├── README.md                       # Project overview & quickstart
└── game/                           # Godot 4.7 Project Root (res://)
    ├── project.godot               # Main config (main_scene = res://scenes/world/kerala_backwaters.tscn)
    ├── addons/
    │   ├── terrain_3d/             # Terrain3D GDExtension (heightmaps, texturing, instanced foliage)
    │   └── godot_agent/            # Built-in AI Chat Dock plugin (docked in DOCK_SLOT_RIGHT_UL)
    ├── assets/
    │   ├── animations/             # .bvh / .res motion-capture & keyframe animation libraries
    │   ├── materials/              # Custom .gdshader files & Terrain3DAssets (.tres)
    │   │   ├── backwater.gdshader          # Animated backwater waves, depth fade & Blood Moon reflection
    │   │   ├── lovecraft_blood_sky.gdshader # Abyssal sky, cratered Blood Moon, rim-lit clouds
    │   │   ├── palm_trunk_wind.gdshader    # World-space wind sway & triplanar coconut bark shader
    │   │   ├── palm_frond_wind.gdshader    # World-space wind flutter shader for palm fronds
    │   │   └── new_terrain_3d_assets.tres  # Terrain3D texture & foliage asset registry
    │   ├── models/                 # 3D meshes (.glb) and reusable prop/foliage scenes (.tscn)
    │   │   ├── kerala_boatman.glb          # Rigged 19-bone Malayali boatman character (16.7k tris)
    │   │   ├── kerala_manor_downloaded.glb # Two-tiered Kerala Nalukettu manor house
    │   │   ├── kerala_village_zone.glb     # Riverside village, market stalls, jetties, ghats, temple
    │   │   ├── coconut_palm.tscn           # Wind-animated coconut palm tree instanced by Terrain3D
    │   │   ├── temple.glb                  # Ancient folklore temple mesh (Git LFS)
    │   │   ├── tree1.glb, tree2.glb, tree3.glb, dead-tree.glb # Foliage models (Git LFS)
    │   └── textures/               # PBR albedo/height/normal/roughness textures & bark/foliage maps
    ├── resources/                  # Custom Godot Resource (.tres) data definitions
    │   ├── abilities/              # Kalaripayattu / eldritch ability data resources
    │   ├── enemies/                # Enemy stat & AI configuration resources
    │   └── weapons/                # Weapon stats (Urumi, Churika, Otta, Vallam oar, shields)
    ├── scenes/
    │   ├── world/                  # Playable world & zone scenes
    │   │   ├── kerala_backwaters.tscn      # Primary open-world Kerala Backwaters & Village zone
    │   │   └── test_world.tscn             # Sandbox test arena (uses player.tscn)
    │   ├── player/                 # Player & vehicle scenes
    │   │   ├── kerala_boat.tscn            # Open Vallam canoe + rigged Boatman + 3rd-person camera & combat
    │   │   └── player.tscn                 # Standalone CharacterBody3D prototype controller
    │   ├── enemies/                # Enemy character scenes
    │   │   └── kalari_enemy.tscn           # Corrupted Kalari warrior enemy (Skeleton3D + weapon attachments)
    │   ├── weapons/                # Standalone weapon scenes & hitboxes
    │   └── ui/                     # HUD, menus, inventory, dialogue scenes
    ├── scripts/
    │   ├── player/
    │   │   ├── kerala_boat.gd              # Seamless Boat Rowing + Deep Diving/Swimming + Souls-like Kalari Combat
    │   │   └── player.gd                   # Basic CharacterBody3D movement controller
    │   ├── enemies/
    │   │   └── kalari_enemy.gd             # Souls-like enemy AI (aggro, chase, telegraphed windup, lunge, stagger)
    │   ├── combat/                 # Shared combat hitboxes, poise/stamina calculators, status effects
    │   └── systems/
    │       └── import_bvh_to_godot.gd      # Headless CLI utility to bake MocapAnything .bvh animations into scenes
    └── terrain_data/               # Terrain3D binary region files (terrain3d_*.res, 7 active regions)
```

---

## 2. Key Systems & Technical Details

### A. Terrain3D & Backwater World (`res://scenes/world/kerala_backwaters.tscn`)
- **Terrain3D Data (`res://terrain_data/`)**: 7 sculpted regions (`458,752` vertices) featuring a `68m`-wide sinusoidal S-bend main river channel, a `40m`-wide East–West tributary canal, and a `136m`-wide northern diving lagoon carved to **`Y = -14.5m`** (`13.3m` underwater diving depth below the `Y = -1.2m` water surface).
- **East Riverbank Village Plaza**: Flattened to `Y = +0.25m` (`X in [-9..+42], Z in [-34..+34]`) hosting `KeralaVillageZone` (`kerala_village_zone.glb`) and `KeralaManorHouse` (`kerala_manor_downloaded.glb`).
- **Critical Headless Rule for Agents**: Never call `Terrain3DData.new()` standalone in a headless `SceneTree` script without a `Terrain3D` node in the scene tree (causes a segfault in `libterrain`). Always instantiate `kerala_backwaters.tscn`, add it to `get_root()`, `await process_frame`, and access `terrain.data`. Also avoid calling `ResourceSaver.save()` on `new_terrain_3d_assets.tres` in `--headless` mode, as the dummy renderer strips `Texture2D` references.

### B. Multi-Mode Player & Souls-like Kalaripayattu Combat (`res://scripts/player/kerala_boat.gd`)
- **3 Seamless Modes**:
  1. **Rowing (`ROWING`)**: Row the open Kerala *Vallam* canoe along the canals (`W/S` or `move_forward/move_back`, `A/D` or `move_left/move_right`).
  2. **Diving & Swimming (`SWIMMING`)**: Press **`E`** on open water to dive off the boat (`Space` swim up, `C`/`Ctrl` dive down to `-13.8m`, **`E`** near boat to climb back aboard, or swim onto any riverbank below `Y > -0.85m` to transition automatically to walking).
  3. **Shore Walking & Souls-like Combat (`WALKING`)**: Press **`E`** near a shore/jetty (or swim ashore) to walk on land and automatically draw the **Kalari Churika Sword & Shield**.
- **Combat Controls**:
  - **`LMB`**: Light Kalari Slash Combo (`attack_1` → `attack_2`)
  - **`F`**: Heavy Leap Cleave (`heavy_attack`)
  - **`Space`**: Directional I-Frame Dodge Roll (`dodge_roll`)
  - **`RMB` (Hold)**: Raise Shield / Block (`block`); tapping within `0.24s` of an enemy strike triggers a **Kalari Perfect Parry** (staggers enemy for `2.2s` + `1.8x` riposte damage)
  - **`Tab`**: Target Lock-On to nearest `kalari_enemies` group member

### C. MocapAnything Video-to-Godot Animation Pipeline (`res://scripts/systems/import_bvh_to_godot.gd`)
- Both `kerala_boatman.glb` (player) and `kalari_enemy.tscn` share a unified **19-bone humanoid `Skeleton3D`**:
  `Hips`, `Spine`, `Chest`, `Neck`, `Head`, `ShoulderL`, `UpperArmL`, `ForearmL`, `HandL`, `ShoulderR`, `UpperArmR`, `ForearmR`, `HandR`, `ThighL`, `ShinL`, `FootL`, `ThighR`, `ShinR`, `FootR`.
- To import a `.bvh` animation generated by MocapAnything into both player and enemy `AnimationPlayer` libraries:
  ```bash
  godot --headless --path /home/me/Videos/THE-VEIL/game -s res://scripts/systems/import_bvh_to_godot.gd -- /path/to/motion.bvh <anim_name>
  ```

---

## 3. Git, Git LFS & Godot 4.7 File Tracking Rules

1. **NEVER Commit `game/.godot/`**:
   - The `.godot/` folder contains machine-specific shader caches (e.g., D3D12 on Windows vs. Vulkan on Linux) and local imported binary caches. It is ignored in `.gitignore`.
2. **ALWAYS Commit `*.import` and `*.uid` Files**:
   - Godot 4.7 generates a `.import` file next to every texture/mesh and a `.uid` file next to every script/shader. These small text files store import settings and globally unique `uid://` IDs so scenes never lose references across teammates' machines.
3. **Git LFS for Binary Assets (`.gitattributes`)**:
   - All `.glb`, `.fbx`, `.blend`, `.res` (including `terrain_data/*.res`), `.png`, `.jpg`, `.webp`, `.wav`, `.ogg`, and `.mp4` files are tracked via **Git LFS**.
   - Teammates cloning the repo must have `git-lfs` installed (`git lfs install && git lfs pull`) so `.glb` models download as real binaries rather than 134-byte LFS text pointers.
4. **GDScript Strict Typing in Godot 4.7**:
   - Avoid `:=` type inference on Variant-returning functions or untyped Array lookups; always use explicit type annotations (`var x: float = absf(...)`, `var v: Vector3 = arr[i]`).
   - Verify script changes via CLI:
     ```bash
     godot --headless --path /home/me/Videos/THE-VEIL/game --quit
     ```
