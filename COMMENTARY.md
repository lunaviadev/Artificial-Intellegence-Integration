# Technical Commentary: CUTE ♡ CUTE ♡ PARANOIA ♡

## Implementation and connection

*CUTE ♡ CUTE ♡ PARANOIA ♡* is a dark relationship sim built in Godot 4.7 (GDScript) on a fictional desktop OS. You keep your fragile girlfriend Ophia, an indie game dev, afloat for 14 days. **Progression is hand-authored:** hardcoded actions, JSON events and ten endings. The AI lives in the **texting interludes between choices**.

Ophia is **Llama 3.1 8B served locally by Ollama**. Requests go to `/api/chat` with a **JSON schema in `format`** and the real chat history as multi-turn messages. Each turn returns `{a_thought, messages[1-4], react, mood, player_intent, question, remember[]}`:
- `a_thought` is a private reaction to what you said. Ollama emits keys alphabetically, so the name makes it generate *before* the bubbles, which grounds the reply.
- Each message becomes a bubble with length-based typing time.
- `react` is a tapback on your text, and `mood` drives her sprite.

Code strips repeated or echoed bubbles and leaked schema words, adds stress typos with `*corrections`, and retries empty turns.

**The model writes words; game code decides numbers.** A three-pass **phrase recogniser** (regex tables, then embedding similarity, then the LLM as tiebreaker) maps your text to one of 25 intents, each with a clamped, context-aware effect. Pushing work when she's overwhelmed backfires, spammed "i love you"s lose value, and false claims that the action log contradicts count as lies.

## Memory

Each prompt is rebuilt from:
1. a hand-written **character bible** with few-shot voice examples;
2. her **state as feelings**;
3. the **top 8 memories**, ranked by `nomic-embed-text` similarity, importance and recency. Core memories are always included;
4. a **promise tracker** checked against what you actually did;
5. the **last 12 texts**.

The model adds memories via `remember[]`, and near-duplicates merge. A nightly summary becomes both a memory and her in-game diary. At high paranoia, weak memories are tagged "hazy" and recalled suspiciously.

## Data processed and generated

- **Input:** player texts, game state, the action log, and 768-dimension memory embeddings.
- **Generated:** texts, moods, memories, diaries, game titles, reviews (star ratings are rolled by code), social posts, and ending messages.
- **Telemetry:** per-call latency, Ollama durations, tokens, tok/s, validity, memories retrieved, and the intent detected; plus a session JSON with model and hardware.

## Tools

Godot 4.7, Ollama 0.40.16, Llama 3.1 8B and 3.2 3B (Q4_K_M), and nomic-embed-text. No plugins and no AI art: the UI and the 5×7 font are hand-coded, and Ophia's sprite is by the author.

## How AI enhanced the game

You can *talk*, not just pick. Ophia replies like a person, not a support bot: a hurt "k" gets "why wont u even talk to me", and a memory prompt gets "btw u ate all of them". She double-texts when ignored and texts first when you're idle. Reply chips are tone-coded (soft, honest, push, cold), and some events succeed only if your text reads as comfort. Everything works offline with hand-written fallbacks.

## Ethics

The darkest beats are hand-written and implied. There's a content warning, a help-resources line and a reduce-effects toggle. The prompt forbids self-harm detail. Inference is local, so no text leaves the machine. Clamping defeats prompt injection. The AI improvises dialogue; the story, endings and art are human-made.
## Results (measured: `logs/`)

**Live 14-day run on llama3.1:8b**, which ended in Indie Darling:

| Measure | Result |
|---|---|
| Model calls | 401 |
| Schema-valid replies | 99.5% |
| Average latency / p95 | 1.7 s / 4.9 s |
| Text replies (n=108) | 2.8 s at 33 tok/s, ~1,620 prompt tokens, 7.8 memories retrieved |
| Embedding query | 0.4 s |
| Model in VRAM | 5.8 GB, fully offloaded |
| Memories by day 14 | 56 |
| Recognised intents | 59 from chips, 48 from phrases |

**Benchmark, same prompts:**

| Model | Cold load | Text avg | Diary | tok/s | Valid |
|---|---|---|---|---|---|
| llama3.2:3b | 5.1 s | 2.6 s | 2.7 s | 53.4 | 5/5 |
| llama3.1:8b | 14.0 s | 3.0 s | 3.5 s | 36.4 | 5/5 |

The 3B model is faster, but when asked about the pancake memory it answered "lol yeah lol", while the 8B model recalled it in character. So 8B stays the default for memory fidelity.

Hardware: AMD Ryzen 7 260 (16 threads), NVIDIA RTX 5060 Laptop (8 GB, CUDA), 15.3 GB RAM, Windows 11.
