# SCP-087: Exploration IV

A short (~8–10 minute) retro first-person horror walking simulator built in **Godot 4.8**, inspired by [SCP-087 ("The Stairwell")](https://scp-wiki.wikidot.com/scp-087) from the SCP Foundation Wiki.

---

## Story & Atmosphere

You are **D-9914**, deployed on **Exploration IV** into SCP-087—an unlit concrete platform stairwell on a university campus whose darkness mysteriously absorbs light beyond roughly 1.5 flights.

Equipped with a 75-watt Foundation floodlight, a VHS body-cam, 12 adhesive LED markers, and a one-way radio link to Control, you must descend 46 curated flights while encountering remnants of Explorations I–III, the persistent sound of a crying child echoing from 200 meters below, and **SCP-087-1**—the pale, pupil-less, nostril-less, mouthless floating face watching from the dark.

---

## Key Features

- **Retro PS1 / Found-Footage VHS Visuals:** Custom full-screen CRT/VHS post-processing shader with low-res pixelation, 4×4 Bayer ordered dithering, color quantization, scanlines, chromatic aberration, and glitch tearing during encounters (configurable in Pause menu: High / Subtle / Off).
- **Oppressive Darkness & Volumetric Fog:** Pitch-black exponential depth fog paired with Godot 4.8 volumetric fog and drifting dust motes so your handheld 75W floodlight beam slices visibly through the stagnant stairwell air.
- **Immersive Horror Soundscape & Voiced Radio Comms:** Built-in PCM audio synthesizer and custom reverb/abyss/radio audio buses generating layered dark ambient horror music, continuous walkie-talkie static ambience that intensifies with depth, dynamic heartbeat, echoing concrete footsteps, distant formant-synthesized child crying, heavy abyssal knocking, radio squelches, and multiple jumpscare stingers—paired with neural TTS radio voicelines for Control.
- **Tightly Paced ~10-Minute Narrative Arc:** 46 switchback flights with quiet buffer landings between beats, featuring interactive remnants from Explorations I–III (D-9035's dead LED markers & torn field log, the gouged step, viscous dark residue, D-9884's sputtering flashlight, the collapsed Flight 37 stair chasm), escalating psychological scares, and a high-intensity pursuit climax leading into **Document 087-IV**.

---

## Controls

| Input | Action |
| :--- | :--- |
| `W A S D` / Arrow Keys | Move |
| `Shift` | Sprint (uses stamina) |
| `Mouse` | Look around |
| `Right Mouse Button` | Camcorder zoom |
| `F` | Toggle 75W floodlight |
| `Q` | Stick green adhesive LED marker on walls |
| `E` | Inspect lore objects / close inspection note |
| `Esc` | Pause & Settings menu (master volume, fullscreen/windowed, sensitivity, retro filter, rebindable keybinds with Restore Defaults) |

---

## Running the Game

1. Install **Godot 4.8** (Forward Plus renderer).
2. Open `project.godot` in the Godot Editor.
3. Press **F5** (Run Project).
4. **Headphones are strongly recommended.** *(Content warning: loud jumpscares and flashing lights.)*

---

## Project Structure

```text
├── project.godot
├── default_bus_layout.tres      # Master, Ambient, Stairwell, Abyss, Radio & Scares audio buses
├── audio/
│   └── voices/                  # Walkie-talkie processed TTS voicelines for Control radio transmissions
├── scenes/
│   ├── main.tscn                # Root scene (WorldEnvironment, Stairwell, Player, Entity, Director, PostFX, HUD)
│   ├── player.tscn              # First-person CharacterBody3D + handheld dual-beam flashlight
│   └── scp087_1.tscn            # SCP-087-1 entity scene
├── shaders/
│   ├── retro_crt.gdshader       # PS1 pixelation, Bayer 4x4 dithering, scanlines, VHS glitch & static
│   └── entity_face.gdshader     # Organic micro-tremor & eerie chiaroscuro glow for SCP-087-1
└── scripts/
    ├── game_manager.gd          # Game state machine, title camera & post-FX coordinator
    ├── stairwell_builder.gd     # 46-flight switchback stairwell, smooth stair colliders & lore props
    ├── player_controller.gd     # FPS movement, headbob, stamina, flashlight flicker & LED markers
    ├── scp087_1_entity.gd       # Sculpted 3D floating face & watch/lunge/peek/flash/pursuit AI
    ├── horror_director.gd       # Curated Exploration IV story timeline, radio comms & jumpscares
    ├── audio_synthesizer.gd     # Procedural 16-bit WAV horror music & SFX generator
    ├── audio_manager.gd         # Dynamic dread crossfading, heartbeat & 3D spatial soundscape
    ├── texture_factory.gd       # Procedural retro pixel textures, stencils & SCP-087-1 face portrait
    ├── interactable.gd          # Reusable inspectable lore object node
    └── hud_controller.gd        # Body-cam REC overlay, telemetry HUD, menus & Document 087-IV debrief
```

---

## License & Attribution

This game is a fan-made adaptation based on **[SCP-087](https://scp-wiki.wikidot.com/scp-087)** by **Zaeyde** from the [SCP Foundation Wiki](https://scp-wiki.wikidot.com/).

Content relating to the SCP Foundation, including the SCP Foundation logo and SCP-087 lore, is licensed under **[Creative Commons Attribution-ShareAlike 3.0 (CC BY-SA 3.0)](https://creativecommons.org/licenses/by-sa/3.0/)**. Accordingly, this project is released under **CC BY-SA 3.0**.
