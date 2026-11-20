# CUTE ♡ CUTE ♡ PARANOIA ♡

A dark girlfriend-management sim on a fictional desktop OS (♡OS), made in **Godot 4.7**.
You live with your girlfriend **Ophia**, an indie game dev who has 14 days to make rent by shipping games online.
She is fragile, and how you treat her decides which of **10 endings** you reach.

- **Progression is hardcoded:** every morning, afternoon and night you choose what she does in `TODO.exe` (work, care, risky actions, release).
- **Between choices** Ophia texts you on the `phone`. Her messages are written live by a **local LLM (Ollama)** that remembers your history. You reply with quick chips or by typing anything; a **phrase recogniser** turns what you say into a deterministic game effect.
- **It feels like texting a person:**
  - She sends bursts of 1-4 bubbles, with typing time scaled to how long each one is. When she's paranoid, her typing starts and stops.
  - Your texts show sent/read receipts, and she can tapback them (♥, haha, ;-;, !!, ?).
  - When she's stressed, she makes typos and then sends `*correction` follow-ups.
  - Leave her waiting and she double-texts. When you're idle she texts you out of nowhere.
  - You can text her yourself between choices (4 texts a day).
  - She asks real questions and remembers if you never answered.
- **Her replies stay human:**
  - The model fills in a private `a_thought` (what she just heard and how it lands) before writing her bubbles. You can see it in `memories.dat`.
  - Few-shot voice examples set her texting style for each mood.
  - The real chat history is sent as multi-turn messages.
  - Code filters repeats, echoes of your texts, and schema junk.
- **Options are tone-coded:**
  - Reply chips always offer a ♥ soft, .. honest, ! push and x cold option.
  - `TODO.exe` shows each action as a card with effect previews (`+dev -mot`) and Ophia's own take on it when you hover.
  - Events show her face, typewriter text, and `[kind] [risky] [$] [text her]` tags.
- **She doesn't forget:** a layered memory system (character bible, live feelings, long-term memories with semantic retrieval, promise tracking and daily diary summaries) feeds every message.
- **As her paranoia rises, ♡OS corrupts:** the accent colour bleeds red, window titles glitch, fake notifications appear, eyes show up in the window, and the screen tears.

![desktop](media/00_desktop_day1.png)

## Setup

1. Install [Ollama](https://ollama.com) and pull the models:
   ```powershell
   ollama pull llama3.1:8b
   ```
   ```powershell
   ollama pull nomic-embed-text
   ```
   For the benchmark, also pull `llama3.2:3b` (optional).
2. Open `ai-game-thingy/project.godot` in Godot 4.7 and press **F5**.
3. Without Ollama the game still plays fully: it uses hand-written fallback texts, and the phrase tables still recognise what you type.

The settings are in [`ai-game-thingy/dm_config.json`](ai-game-thingy/dm_config.json): model, embedding model, context size, days, and memories per turn.

## Controls

The game is mouse-driven.

| Input | Action |
|---|---|
| Click desktop icons | open apps |
| Drag title bars | move windows |
| **F3** | `taskmgr` (live telemetry) |
| **Ctrl+M** | `memories.dat`, everything Ophia remembers, with retrieval scores |
| **F12** | screenshot into `media/` |

## How the AI is wired in

```
TODO.exe action --> Actions.perform() (hardcoded effects) --> Story.next_event() (hand-written events)
                                                         \
phone interlude: Ophia texts first  <-- GF.opener(situation)
  you reply (chip / typed) --> Intents.recognise(): regex tables -> embedding similarity -> LLM tiebreak
                           --> Intents.apply(): clamped, context-aware stat effect (deterministic)
                           --> GF.reply(text, intent, how-it-landed)
                                  prompt = character bible + feelings + Mem.retrieve(top-k) + promises + last 12 texts
                                  POST /api/chat {format: JSON schema} -> {reply, mood, player_intent, remember[]}
                                  remember[] --> Mem.add() --> /api/embed (nomic-embed-text)
end of day --> GF.day_summary() -> diary.txt entry + core memory + chirp posts; promises checked vs. action log
```

| File | Role |
|---|---|
| `scripts/ai/ollama_client.gd` | async client: `/api/chat` with structured outputs, `/api/embed`, `/api/show`, `/api/ps`, `/api/tags` |
| `scripts/ai/memory.gd` | long-term memory, semantic retrieval, promise tracker, paranoia distortion |
| `scripts/ai/intents.gd` + `data/intents.json` | phrase recogniser: 25 intents, context rules, quick-reply chips |
| `scripts/ai/girlfriend_ai.gd` + `data/ophia.json` | prompt layers, Ophia's voice, release, diary and final-text generation |
| `scripts/ai/telemetry.gd` | CSV and JSON logging of every request, plus hardware |
| `scripts/core/*` | game state, actions, events and endings, the game loop |
| `scripts/os/*` | ♡OS: pixel font, windows, desktop, apps, overlays |
| `data/*.json` | all hand-written content: actions, events, endings, fallback texts |
| `tests/smoke_test.gd` | automated runs (caring, crunch, neglect) plus a memory and recogniser test |

## Telemetry output (in `logs/`)

- **`telemetry_<session>.csv`:** one row per model call (`text_opener`, `text_reply`, `day_summary`, `release`, `final_text`, `embed_*`) plus `intent` rows. The columns are model, round-trip ms, Ollama load/prompt/eval durations, prompt and output tokens, tok/s, JSON validity, fallback flag, day, and **memories retrieved**.
- **`session_<session>.json`:** hardware (CPU, threads, RAM, GPU, OS, Godot), model metadata (name, digest, parameter size, quantisation, Ollama version, VRAM, embedding model), and per-kind averages and p95.
- **`benchmark_<session>.csv`:** 3B vs 8B on the same Ophia prompts.

## Reproduce the evidence

```powershell
& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --path ai-game-thingy res://tests/smoke_test.tscn
```
This is the fast offline test.

```powershell
& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --path ai-game-thingy res://tests/smoke_test.tscn -- --live
```
This plays a full live run on the LLM and saves screenshots.

```powershell
& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --path ai-game-thingy res://scenes/benchmark.tscn
```
This runs the model benchmark.

Art: see [ART_SPEC.md](ART_SPEC.md). The write-up is in [COMMENTARY.md](COMMENTARY.md).

*Content warning: depression, anxiety, paranoia, burnout, emotional dependency, implied self-harm. If you're struggling, please reach out to someone you trust or a helpline (findahelpline.com).*
