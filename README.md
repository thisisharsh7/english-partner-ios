# Speaky (iOS)

Practise speaking English on a live video call with a friendly 3D character. Everything runs on the iPhone:
private, no account, and offline after the first-time model downloads. Native port of ../english-partner (Mac/Python). Target: iPhone 15 Pro and newer, iOS 26+.

- Voice in: Apple SpeechAnalyzer (en-IN), with FluidAudio VAD and a CoreML Smart Turn model for turn-taking. You can interrupt her mid-sentence.
- Brain: Apple Foundation Models ("Standard"), or the optional "Smarter" Qwen3-4B-Instruct-2507 (4-bit GGUF, ~2.5 GB download) via llama.cpp.
- Voice out: Kokoro TTS, lip-synced to a TalkingHead avatar in a WKWebView (Web/).
- 11 characters with American, British and Indian accents; room backgrounds (Poly Haven, CC0); chat view with a live transcript.

Research notes: ~/Developer/research_notes/Offline AI English speaking partner/

## Build

- First checkout: `scripts/fetch_vendor.sh` (FluidAudio and llama.xcframework) and `scripts/fetch_web_assets.py` (three.js, TalkingHead, avatars).
- Regenerate the Xcode project after editing project.yml or adding files: `tools/xcodegen/bin/xcodegen generate`.
- Compile check: `xcodebuild -project EnglishPartner.xcodeproj -scheme EnglishPartner -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build`.
- Test on a device (the app needs iOS 26); use Release, it's several times faster than Debug for FluidAudio. See CLAUDE.md for the install commands.

## Landing page

`site/` is a static landing page for the TestFlight beta, with a live 3D Maya, a waitlist form and a share step.
Preview it with `cd site && python3 -m http.server 8790`. Deploy it by dragging `site/` onto Netlify Drop or
Cloudflare Pages. GitHub Pages needs a Pages workflow that uploads `site/`, and a paid plan for a private repo.
To collect emails, set `FORM_ENDPOINT` in `site/main.js`; see site/README.md.
