# English Partner (iOS)

Native iPhone port of ../english-partner (Mac/Python). Fully on-device: Apple SpeechAnalyzer (en-IN),
Apple Foundation Models ("Standard") or Qwen3-4B-Instruct-2507 via llama.cpp ("Smarter", optional 2.5 GB download), Kokoro TTS, TalkingHead avatar in a WKWebView.
Target: iPhone 16, iOS 26+. Research notes: ~/Developer/research_notes/Offline AI English speaking partner/ios_app_*.md

**Start of every session: read `docs/STATUS.md` (what's done, in progress, next). `docs/OVERVIEW.md` explains what the app is and how it works; `docs/CHANGELOG.md` is the history by day. Before finishing, update STATUS.md and add noticeable changes to CHANGELOG.md.**

## Build

- First checkout: `scripts/fetch_vendor.sh` (FluidAudio as an archive plus its prebuilt NemoTextProcessing, and llama.cpp's llama.xcframework; Xcode's own git clone stalls on slow connections).

- Regenerate the Xcode project after editing project.yml or adding files: `tools/xcodegen/bin/xcodegen generate`
  (XcodeGen is downloaded into tools/, not installed via brew).
- Compile check (no simulator/device needed): `xcodebuild -project EnglishPartner.xcodeproj -scheme EnglishPartner -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build`
- Install on the iPhone (Release is several times faster than Debug for FluidAudio): `xcodebuild ... -configuration Release -destination 'id=00008140-000878A93CDB801C' -derivedDataPath build -allowProvisioningUpdates build`, then `xcrun devicectl device install app --device 00008140-000878A93CDB801C build/Build/Products/Release-iphoneos/EnglishPartner.app` and `xcrun devicectl device process launch --terminate-existing --device 00008140-000878A93CDB801C com.thisisharsh7.saybol`.
- Lesson logic checks (catalogue, keyword goals, completion rule, days spoken, progress file): `scripts/check_lessons.sh` (swiftc needs `-enable-bare-slash-regex` for the app's regex literals).
- Only iOS 18.2 simulators are installed; the app needs iOS 26, so test on the device.

## Rules learned the hard way

- Don't add soniqo/speech-swift: it pulls ~30 packages (web server, NIO, WhisperKit, swift-syntax) and hangs resolving. Use FluidAudio (no dependencies) + our own CoreML Smart Turn loader.
- FluidAudio's VAD runs in 256 ms chunks (4096 samples at 16 kHz); keep the RNN state with processStreamingChunk.
- Apple's Foundation Model writes script-style stage directions ("(You laugh and say, ...)", "*smiles*"); every reply must go through Brain.spokenOnly before it's spoken or shown, and prompts shouldn't contain bracketed notes.
- Apple's model follows a seeded Transcript (instructions + example turns + greeting as her reply) much better than a long rule list or a fake bracketed user message; keep instructions under ~120 words with no quoted phrases.
- LlamaBrain can be tested on the Mac with the macOS slice of vendor/llama.xcframework and a small ChatML GGUF (e.g. Qwen2.5-0.5B-Instruct): compile LlamaBrain.swift + Persona.swift + Brain.swift with swiftc -F <slice> -framework llama.
- The avatar is TalkingHead in a WKWebView (Web/index.html + avatar.js), served via an app:// WKURLSchemeHandler because WebKit blocks ES modules from file://. The page never plays audio (streamStart gain 0, lipsyncType "words"); Swift sends word timings with Avatar.say.
- Chat auto-follow: "at the newest line" comes from a 1pt end marker's onScrollVisibilityChange, not from scroll-distance math (LazyVStack's estimated height left "Latest" stuck). Only the learner's drag (scroll phase) turns following off, and the "Latest" button must not change the bottom inset.
- A full-screen overlay (like the video call's bottom fade) goes in its own layer with .ignoresSafeArea() on the container; laid out inside the safe area it stops above the home bar with a hard line.
- ModelStore keeps one background URLSession for the app's lifetime; invalidating it and recreating the same identifier right away leaves a dead session (downloads never start). Set cellular access per URLRequest, and never touch MainActor state with assumeIsolated in URLSession delegate callbacks (they run off the main thread).
- Buttons on dark glass use `.buttonStyle(PressStyle())` + `.glassEffect(.regular.tint(.black.opacity(0.35)))`, never `.interactive()` glass (its press glow flashes white). PressStyle adds `.contentShape(.rect)`: without it only the icon's pixels take taps and the circle around it feels dead. The app accent is AccentColor (icon coral), not system blue.
- A full-screen image behind content goes in `Color.clear.overlay { Image(...).scaledToFill() }.clipped()`; a bare scaledToFill image grows the ZStack and pushes the controls off screen.
- Landing page (site/): never paint expensive effects (blur/backdrop-filter, the blurred chat still) while hidden; an invisible full-screen blur cost ~1.4 s of main-thread blocking on mobile Lighthouse. Load the 3D avatar on first interaction, not on idle. Never put invented testimonials, counts or queue positions on the page.
- Storage numbers: "downloaded" = Application Support only. Caches holds iOS's compiled CoreML copies (com.apple.e5rt.e5bundlecache, a fresh ~93 MB set per app install, so dev reinstalls pile up GBs) and tmp holds unfinished CFNetworkDownload pieces; show them separately and clear them on Reset.
- When a turn ends is decided by TurnPacing.swift (Smart Turn plus the transcript's last words, per patience step), never by Smart Turn alone: it scored 0.8-0.97 after "I think" and "experience in" on test audio. Fillers never barge in or get a reply.
- Who is talking is decided in TurnGate.swift (pure, checked by `scripts/check_turn_gate.sh`), not inline in CallEngine.listen(); the learner's level is measured with voice processing's AGC off (AudioIO.gainControl), so changing that setting means re-tuning.
- Any path that stops her mid-line goes through CallEngine.learnerStarted(), which works out the heard words from `schedule` and calls `brain.interrupted(heard:)`; a new brain must implement it (roll the history back to the heard text), or "what were you saying?" answers from words the learner never heard.
- Details budget (ui_details_audit.md 5): one primary action per screen; in a call at most a header capsule, captions, one transient (queue: error > hints > offer > notice > tip, in ContentView.transient) and a 4-button bar, never over her face; every new element must replace one; check strings at 375 pt. Tokens: capsule / 20 / concentric radii, black 0.55 content fill, glass tint 0.35 for controls, motion 0.12 / 0.2 / 0.3, 44 pt targets, "Lesson" (never Practice/Practise) on screen.
- Every brain praises by habit ("That's great!" after "Yes.") and flirts back without help, whatever the prompt says: the coach rules live in Persona.coach (instructions), Persona.note (a line added after a flirt), PraiseGate and Brain.unsafe (code, both brains). A new brain needs all four.
- `schedule` is read as the current bubble's words (reveal, barge-in, hush): a fixed line that starts a new bubble (speakGreeting) clears it first, or the previous reply's words show up in the closer or speed line.
- Apple's model copies its own earlier reply verbatim, turn after turn, once it's in the transcript (no repetition penalty), and notes don't stop it; only taking those turns out of the transcript does (Brain's Echo retry). Notes to any brain name the new topic, never the old question: the small models copy its words.
- Indian English is valid: `SayBetter.rules` hold grammar errors only. Indianisms (prepone, revert back, do the needful, today morning, native place, a deadline with till) are in `SayBetter.globalRules`, which fire only in `Lesson.globalCalls` (Office English for global calls) and show as "Global calls", not "Better". Don't add rules for other Indian English forms; label such lines correct in tests/corrections outside that lesson.
- Brain quality is measured with `scripts/eval_all.sh [--quick]` (corrections main / held-out / fresh, coach, repetition, latency; one table). Run it before and after any prompt, rule or gate change; on the 8 GB Mac run one model at a time (it waits for 20% free memory). A new correction rule needs a fix and a correct look-alike in scripts/check_lessons.swift; check it on tests/corrections/fresh.json-style lines it wasn't written against.
- Safety turns are decided in Safety.swift (`Safety.check`, asserts in check_lessons) at the top of CallEngine.respond, before any brain, and answered with a fixed line; a guardrailViolation on learner input never answers "say that another way". A new brain needs the guardrail/filter fallbacks too, and a new harness that compiles Brain.swift needs Safety.swift.
- AudioIO rebuilds its engine after route changes, interruptions and media resets (`build()`): any new engine or voice-processing setting goes in `build()`, or it's lost on the first AirPods switch or phone call.
- AVSpeechSynthesizer.write's marker callback never fires (macOS 26.6); word markers come through the delegate's `willSpeak marker`, only with write called on a thread that has a run loop (main), and `byteSampleOffset` is in bytes (SystemVoice).
