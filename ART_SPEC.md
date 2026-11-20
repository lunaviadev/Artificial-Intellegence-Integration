# ART_SPEC: what to draw for CUTE ♡ CUTE ♡ PARANOIA ♡

The game runs on a **640×360 pixel canvas**, integer-scaled to 1280×720, 1920×1080 and so on, with nearest-neighbour filtering and no smoothing. Draw at **1×** pixel size. Godot imports PNGs as nearest-filtered by default in this project.

To replace a placeholder, drop the PNG in at the path below. No code changes are needed: `scripts/os/art.gd` loads your file when it exists and only generates a placeholder when it doesn't.

## Ophia (the `room.cam` webcam sprite)

**Current setup:** one sprite, `ai-game-thingy/art/ophia/ophia.png` (160×160, transparent), is used for every mood. `room.cam` shows the mood with a tint, how fast she breathes, how far she slumps, shake, and overlays: hearts for love, z's for sleeping, rain for sad and crying, a red afterimage plus scanline tears for paranoid. You can see all ten in `media/mood_sheet.png`.

**Optional upgrade:** drop in any of the files below and that mood uses your drawing instead, with no tint. Moods you don't draw keep using `ophia.png`.

| File | Size | Notes |
|---|---|---|
| `ai-game-thingy/art/ophia/neutral.png` | 160×160 | default |
| `.../happy.png` | 160×160 | motivation high, stress low |
| `.../love.png` | 160×160 | affection 75+, stress low |
| `.../sad.png` | 160×160 | motivation low / sad reply |
| `.../crying.png` | 160×160 | stress 80+ |
| `.../angry.png` | 160×160 | affection 20 or lower / hurt reply |
| `.../tired.png` | 160×160 | stress 60+ |
| `.../working.png` | 160×160 | shown after a successful WORK action (glasses or monitor glare?) |
| `.../paranoid.png` | 160×160 | paranoia 70+, the dark-twist face |
| `.../sleeping.png` | 160×160 | end-of-day diary scene |

- **Framing:** a bust or upper body, bottom edge cropped by the frame. The sprite sits at x=26, y=6 inside a 212×170 view. A 40px caption bar covers the bottom of the view, so keep her face in the top ~110px.
- **Background:** a transparent PNG. The room is drawn behind her by code (window, poster, desk, monitor), and it changes with the time of day and her paranoia.
- **Palette that matches the UI:**

| Colour | Hex |
|---|---|
| near-black | `#0b0a0f` |
| panel | `#14121b` / `#1f1b29` |
| line | `#f2eef7` |
| dim | `#8a8398` |
| signal pink | `#ff2e88` |
| acid | `#c6ff3d` |
| red | `#ff3b30` |

  You can use more colours, but these keep her on-brand.
- **The mood each sprite shows** is set by her stats and by the mood the LLM returns with each text (`Schemas.MOODS`).

## Ending CGs (optional)

`ai-game-thingy/art/cg/<ending_id>.png`, 640×360. They're shown behind the ending text at 45% opacity.

| Ending | id |
|---|---|
| CUTE ♡ CUTE (true ending) | `cute_cute` |
| Indie Darling | `indie_darling` |
| Quiet Life | `quiet_life` |
| Sold Out | `sold_out` |
| Crunch Ghost | `crunch_ghost` |
| PARANOIA | `paranoia` |
| Read Receipt | `read_receipt` |
| Evicted | `evicted` |
| Persona | `persona` |
| Work In Progress | `wip` |

## Nice-to-haves (not wired up yet; tell me and I'll hook them in)

- Idle and blink animation strips: `art/ophia/<expr>_strip.png`, frames 160×160 laid out horizontally.
- Desktop icons at 16×16 (room, phone, todo, vitals, chirp, bazaar, diary, taskmgr, settings).
- A custom wallpaper at 640×346 (the taskbar takes the bottom 14px).
- A pixel font of your own. The current one is a hand-coded 5×7 face in `scripts/os/pixel_font.gd`.
