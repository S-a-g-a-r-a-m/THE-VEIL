# THE VEIL

**Dark folklore fantasy action RPG set in Lovecraftian Kerala Backwaters** — built in **Godot 4.7** (`Forward Plus`, `Jolt Physics`, `Terrain3D`).

---

## Quickstart for Team Members

Because 3D models (`.glb`), terrain data (`.res`), and textures (`.png`, `.jpg`) are tracked with **Git LFS**, make sure `git-lfs` is installed before or after cloning:

```bash
git lfs install
git clone https://github.com/S-a-g-a-r-a-m/THE-VEIL.git
cd THE-VEIL
git lfs pull
```

Then open **`game/project.godot`** in **Godot 4.7**.

---

## Controls (`kerala_backwaters.tscn`)

| Action | Key / Mouse | Description |
| :--- | :--- | :--- |
| **Move / Row / Swim** | `W`, `A`, `S`, `D` / Arrow Keys | Row the *Vallam* canoe, swim in canals, or walk ashore |
| **Transition Mode** | `E` | Dock/board boat near shore, or dive/climb aboard on open water |
| **Swim Up / Dive Down** | `Space` / `C` (or `Ctrl`) | Ascend to water surface or dive down (`-13.8m` deep canals) |
| **Light Kalari Slash** | `Left Mouse Button (LMB)` | 2-hit Kalaripayattu sword combo (`attack_1` → `attack_2`) |
| **Heavy Leap Cleave** | `F` | High-damage leaping slash (`heavy_attack`) |
| **Parry / Shield Block** | `Right Mouse Button (RMB)` | Tap within `0.24s` of an attack to **Perfect Parry**; hold to block |
| **Dodge Roll** | `Space` (on land) | Directional evade roll with invulnerability frames (`dodge_roll`) |
| **Target Lock-On** | `Tab` | Toggle camera & movement lock-on to nearest enemy |
| **Camera Zoom** | `Mouse Wheel Up / Down` | Adjust 3rd-person orbit camera distance |

---

## Project Architecture

See **[`AGENTS.md`](AGENTS.md)** for the full directory map, shader documentation, MocapAnything `.bvh` animation import pipeline, and Git/LFS rules.
