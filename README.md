# Saybol

Saybol is an iPhone app for practising spoken English out loud, mainly for job interviews and HR
rounds. You video-call a friendly 3D character, she asks you questions and listens, and you can
interrupt her the way you would a real person. Everything runs on the phone: no account, no
server, and your voice is never uploaded.

<p>
  <img src="site/assets/maya-start.webp" alt="The start screen, with Maya and the character picker" width="260">
  <img src="site/assets/maya-call.webp" alt="A video call with Maya" width="260">
</p>

Website: https://saybol.pages.dev

## Why I built it

Plenty of people can read and write English well and still freeze when they have to say it out
loud, and a job interview is where that hurts most. Practising with a person helps, but it costs
money, needs a schedule and can feel embarrassing. I wanted something you could open at night and
talk to for ten minutes without being judged, and that didn't send recordings of your voice
anywhere. Phones are now fast enough to do the listening, thinking and speaking on their own, so
that's how Saybol works.

## Status

Early. A free TestFlight beta is coming soon; there is no App Store release yet.

- Calls, interrupting her and the chat view have been running on my iPhone 16 for a while.
- Most of the newer work (lessons, hints, the after-call tips, how long she waits when you pause,
  ignoring a TV in the background) passes its logic checks on the Mac, but hasn't had a full test
  on a phone yet.
- The Basic brain, meant for iPhones without Apple Intelligence, has never been run on one of
  those phones.
- Long calls (30 minutes or more) may crash on some iOS versions because of a bug in the voice
  engine.
- Her replies and tips come from small on-device models and can be wrong.

[docs/STATUS.md](docs/STATUS.md) has the detailed, day-to-day picture.

## What it does

- **Video calls with a 3D character.** 13 characters with American, British and Indian accents.
  She keeps eye contact, nods while you talk and lip-syncs to her own voice.
- **You can interrupt her.** Start talking and her voice drops at once; she stops when she hears
  it's really you, and remembers only the part of her line you actually heard.
- **Time to think.** She waits longer after "umm", "and" or "I think" than after a finished
  sentence. Settings > Give Me More Time makes her wait longer still.
- **12 short lessons** that start inside a normal call: Tell me about yourself, an HR round, IELTS
  Speaking Parts 1 and 2, small talk, a café, an airport check-in, booking by phone, complaining
  politely and office English. Each has a few goals and takes a few minutes.
- **Hints** when you're stuck: a starter, then a sentence frame, then a full sentence you can hear
  read out.
- **Tips after the call.** Up to two "You said / Better" lines, only for real mistakes. No scores
  or grades.
- **A chat view** with the whole conversation as text, during the call.
- **Ask her to slow down** ("slow down", "too fast", "dheere bolo") and she does, from her next
  words.

It doesn't correct you mid-sentence, tell you whether you'll get the job, save your calls, or look
anything up online.

About the tips: I test them on 135 typed learner sentences, 61 correct and 74 with a mistake. Good
English was wrongly "corrected" in 1 of the 61 on the Standard and Smarter brains, and 0 of 61 on
Basic. That was measured on a Mac with the app's own code, from typed text, so speech recognition
errors aren't included. How many mistakes it catches varies a lot by brain and drops on sentences
the rules weren't tuned on; the full table is on the website.

## How it works

```
microphone (voice processing, echo cancellation)
  -> voice detection (Silero VAD)
  -> speech to text (Apple SpeechAnalyzer, Indian English, live)
  -> has the learner finished? (Smart Turn v3.2, plus the last few words)
  -> reply, streamed (Apple Foundation Models, or Qwen3 through llama.cpp)
  -> her voice (Kokoro, piece by piece, with word timings)
  -> speaker, plus mouth shapes for the 3D character (TalkingHead in a WKWebView)
```

There are three brains, picked in Settings:

| Brain | Model | Download |
|---|---|---|
| Standard | Apple Intelligence (Foundation Models) | None, it's part of iOS |
| Basic | Qwen3-1.7B, 4-bit | 1.1 GB, for iPhones without Apple Intelligence |
| Smarter | Qwen3-4B-Instruct-2507, 4-bit | 2.5 GB, optional |

[docs/OVERVIEW.md](docs/OVERVIEW.md) explains each step in more detail.

## Privacy

The app has no account, no analytics, no ads and no tracking. There is no Saybol server for it to
talk to.

| What | Leaves the phone? |
|---|---|
| Speech recognition, her replies, her voice | No, all done on the iPhone |
| Your audio | Never recorded |
| The call transcript | No. Kept in memory only, gone when the next call starts |
| Lesson progress, last tips, voice level, settings | No. Saved on the iPhone; Settings > About > Reset Saybol deletes them |
| Model downloads | A normal download request (so your IP address) to huggingface.co and Apple: about 150 MB of voices and speech tools on the first call, plus Basic or Smarter if you choose them |
| Report This Reply | Only if you press Send. It opens your own Mail app |
| TestFlight crash reports | Only if you allowed them in iOS. They go to Apple, then to me |

After the downloads, calls work in airplane mode. The full policy is at
https://saybol.pages.dev/privacy (source in [site/privacy.html](site/privacy.html)).

## Requirements

- iPhone 15 Pro or newer, with iOS 26
- About 150 MB free for the first download, more for the Basic or Smarter brain

The deployment target is iOS 26, so some older iPhones can install it, but I've only tested on an
iPhone 16.

## Building from source

You need a Mac with Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The scripts
expect XcodeGen at `tools/xcodegen/bin/xcodegen` (`tools/` is gitignored); if you installed it with
`brew install xcodegen`, run `xcodegen` instead.

```sh
scripts/fetch_vendor.sh               # FluidAudio, llama.xcframework, three.js, TalkingHead
tools/xcodegen/bin/xcodegen generate  # writes EnglishPartner.xcodeproj from project.yml
```

Compile check, no device needed:

```sh
xcodebuild -project EnglishPartner.xcodeproj -scheme EnglishPartner \
  -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

To run it, open `EnglishPartner.xcodeproj`, pick your own team under Signing, and run it on an
iPhone with iOS 26. I test on a device rather than the simulator, since the app depends on the
microphone, SpeechAnalyzer and Apple Intelligence. Use the Release configuration: the audio code is
several times faster than in Debug.

Regenerate the project after editing `project.yml` or adding files.

### Checks

The app's pure logic has small checks that build and run on the Mac in seconds:

```sh
scripts/check_turn_gate.sh   # who is talking, when a turn ends
scripts/check_lessons.sh     # lessons, goals, progress, recap
scripts/check_variety.sh     # she doesn't repeat herself
scripts/check_speed.sh       # "slow down" and "speak faster"
```

`scripts/check_corrections.sh` scores the after-call tips and `scripts/bench_latency.sh` times the
brains; both take minutes and need the model files (see the comments at the top of each).
`scripts/testflight.sh` archives a build and uploads it to TestFlight.

## Repo layout

```
EnglishPartner/   the app (SwiftUI), still named after the app's old name
  Web/            the 3D character page, the characters (.glb) and room photos
  Lessons/        lessons.json
project.yml       XcodeGen project definition
scripts/          dependency fetching, checks, benchmarks, TestFlight upload
tests/            test data for corrections, hints and latency
site/             the website (see site/README.md)
docs/             status, overview, changelog, TestFlight texts
```

## Docs

- [docs/STATUS.md](docs/STATUS.md): what's done, in progress and next
- [docs/OVERVIEW.md](docs/OVERVIEW.md): what the app is and how a call works
- [docs/CHANGELOG.md](docs/CHANGELOG.md): what changed, by day
- [CLAUDE.md](CLAUDE.md): build notes and rules learned the hard way

## Credits

Saybol is built on a lot of open work:

- [TalkingHead](https://github.com/met4citizen/TalkingHead) by Mika Suominen and
  [three.js](https://threejs.org) for the 3D character (MIT)
- [llama.cpp](https://github.com/ggml-org/llama.cpp) runs the Basic and Smarter brains (MIT)
- [FluidAudio](https://github.com/FluidInference/FluidAudio) for the voice, voice detection and
  speech tools (Apache 2.0), including NVIDIA NeMo text processing (Apache 2.0)
- [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) by hexgrad for the voices (Apache 2.0).
  The voices are synthetic.
- [Qwen3](https://github.com/QwenLM/Qwen3) 1.7B and 4B by the Qwen team at Alibaba Cloud
  (Apache 2.0), GGUF files by Unsloth
- [Smart Turn v3.2](https://github.com/pipecat-ai/smart-turn) by Daily (BSD 2-Clause)
- [Silero VAD](https://github.com/snakers4/silero-vad) (MIT)
- Apple's SpeechAnalyzer and Foundation Models, part of iOS
- The characters are based on pixiv's official VRoid Studio sample models (free for commercial use
  and modification), recoloured and restyled for Saybol, with the face and lip-sync setup from
  TalkingHead. They are not AI-generated pictures.
- Room photos from [Poly Haven](https://polyhaven.com) (CC0)
- The wordmark is drawn with the Leckerli One font by Gesine Todt (SIL Open Font License)

The full licence texts are in [EnglishPartner/Licenses.txt](EnglishPartner/Licenses.txt) and in the
app under Settings > Acknowledgements.

iPhone, Apple Intelligence and TestFlight are trademarks of Apple Inc. Saybol isn't affiliated with
or endorsed by Apple.

## How it was made

I'm one person, and I built Saybol with a lot of help from
[Claude Code](https://claude.com/claude-code): the app, the website and much of the text. The
lessons were written with AI help too, and no English teacher has reviewed them yet.

A Mac version written in Python came first and is kept in step with this one:
[english-partner](https://github.com/thisisharsh7/english-partner).

## Contact

Harsh, 9u.harsh@gmail.com. Bug reports and "she said something odd" stories are welcome.
