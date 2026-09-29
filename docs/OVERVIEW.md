# Saybol: what it is and how it works

## What we are building

An iPhone app for practising spoken English. You video-call a friendly 3D character, talk out
loud, and she answers in a natural voice. You can interrupt her like a real person, switch to a
chat view that shows what you both said, and pick from 13 characters with American, British and
Indian accents.

Everything runs on the phone: no account, no server, your voice is never uploaded. The only
network use is downloading models once (voices and speech tools ~150 MB on the first call; the
Basic or Smarter brain if chosen). A Mac version (Python, `~/Developer/english-partner`) came first
and is kept in sync.

Audience: learners who want speaking practice without being judged; free TestFlight beta first.

## How a call works

```
mic -> AudioIO (voice processing, echo cancellation)
    -> voice detection (Silero VAD, 256 ms chunks) -> Transcriber (Apple SpeechAnalyzer, en-IN, live)
    -> Smart Turn v3.2 (has the learner finished?) -> Brain (reply text, streamed)
    -> Brain.spokenOnly (strip stage directions, emoji) -> Voice (Kokoro, per piece, with timings)
    -> AudioIO playback + Avatar.say (mouth shapes from Kokoro's own durations) + chat text reveal
```

- **Interrupting (barge-in):** while she talks, loud speech clearly above her echo level, or new
  words that aren't her own (`isEcho`, stopword-aware), stop her within about half a second. A
  quiet false start is dropped after 4 chunks or 3 s. If the learner keeps talking after a turn
  ends, the bubble is merged but the brain only gets the new words.
- **Brains** (`Brain.swift`, `LlamaBrain.swift`, chosen in Settings, remembered):
  - Standard: Apple Foundation Models (Apple Intelligence phones).
  - Basic: Qwen3-1.7B Q4_K_M via llama.cpp, 1.1 GB, for phones without Apple Intelligence.
  - Smarter: Qwen3-4B-Instruct-2507 Q4_K_M, 2.5 GB, optional.
  - All go through `Persona` instructions plus `Persona.safety`; Qwen replies also pass a word
    filter and change topic if unsafe. Any reply can be reported from the chat (long press).
- **Downloads** (`ModelStore.swift`): background URLSession, resumes after the app is swiped away,
  cellular allowed per request. Voices: every character's voice is fetched on the first call.
- **Storage** (Settings): "Downloaded models" counts Application Support only; caches and temp
  are shown separately; "Reset Saybol" deletes everything back to a fresh install.

## Screens (SwiftUI, iOS 26 Liquid Glass)

- **Start:** wordmark, the character in 3D, a portrait picker, the call button; gear or swipe up
  for Settings (brain, character, background, captions, storage, about, acknowledgements).
- **Video call:** full-screen avatar, captions, control bar (captions, mute with mic level,
  chat/video toggle, end).
- **Chat:** the same header and control bar, bubbles over a blurred still of the character, a
  "Latest" pill when scrolled up.

## The 3D characters

- TalkingHead (three.js) inside a WKWebView, served from `app://` (`Web/index.html`, `Web/avatar.js`).
  Swift only sends mouth shapes and moods; the page never plays audio.
- 13 characters in `Web/characters/*.glb`, built from pixiv's official VRoid sample models
  (commercial use and changes allowed, no credit needed). A script recolours hair, eyes, skin and
  clothes, swaps hairstyles and outfits, hides skin under clothes, bakes soft shadows, and adds
  the TalkingHead rig, visemes, blinks and hair swing (`hair.js`).
- Look: `ANIME_SHADE` in `avatar.js` keeps the anime colours (no grey skin) with soft 3D shading.
- Rendering: 3x on the call screen (2x while the brain is thinking), room photo backgrounds (CC0).
- Portraits for the picker: `Assets.xcassets/portrait_<voiceid>`.
- Character build workshop and history: see docs/STATUS.md, "Characters".

## Landing page (`site/`)

Static site on Cloudflare Pages (https://saybol.pages.dev): a live 3D Maya, character cards with
short clips, a voice demo, beta sign-up saved to Cloudflare D1 (`functions/api/join.js`, honeypot
field), a privacy page and a 404 page. Rules: no invented numbers or testimonials; load heavy
things only when needed (see CLAUDE.md).

## Tools and versions

- XcodeGen (`project.yml` -> `tools/xcodegen/bin/xcodegen generate`), Swift 6, iOS 26.
- FluidAudio (Kokoro, Silero VAD, speech tools), llama.cpp b11205 xcframework, TalkingHead @ b3e277b3,
  three.js 0.180. Fetched by `scripts/fetch_vendor.sh`.
- Version: marketing 0.1; build number = timestamp at build time.
- TestFlight upload: `scripts/testflight.sh`; texts in `docs/testflight.md`.
- Licences for everything shipped: Settings > Acknowledgements and `EnglishPartner/Licenses.txt`.
