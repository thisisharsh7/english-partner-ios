<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/assets/wordmark-dark.svg" />
    <img src="site/assets/wordmark.svg" alt="Saybol" width="260" />
  </picture>
</p>

**Practise spoken English out loud, on a video call that never leaves your iPhone.** You talk to a
friendly 3D character who asks you questions, listens, and can be interrupted like a real person.
Speech recognition, her replies and her voice all run on the phone: after a one-time download of
about 150 MB, calls work in airplane mode.

<div align="center">

[![Website](https://img.shields.io/badge/website-saybol.pages.dev-FF5E4A)](https://saybol.pages.dev)
[![iOS 26](https://img.shields.io/badge/iOS-26-111317?logo=apple)](#requirements)
[![Mac version](https://img.shields.io/badge/Mac%20version-english--partner-555B66)](https://github.com/thisisharsh7/english-partner)

</div>

<p align="center">
  <img src="site/assets/maya-start.webp" alt="The start screen, with Maya and the character picker" width="260">
  <img src="site/assets/maya-call.webp" alt="A video call with Maya" width="260">
</p>

## Get it

There is no App Store release yet. A free TestFlight beta is coming soon; leave your email at
[saybol.pages.dev](https://saybol.pages.dev) to hear once when it opens. Until then you can
[build it from source](#building-from-source).

You need iOS 26, and an iPhone 15 Pro or newer for the default brain. More in
[Requirements](#requirements).

## Your first call

1. Open Saybol and pick a character. The first call downloads her voice and the speech tools
   (about 150 MB), once.
2. Tell her what you're practising for (a job interview, an exam, work calls, everyday English),
   and the date if there is one. You can skip this.
3. Tap call and talk. Interrupt her whenever you like; say "slow down" if she's too fast.
4. Stuck? Open hints for a starter, then a sentence frame, then a full sentence.
5. Hang up to see up to two "You said / Better" tips, only for real mistakes.

To practise something specific, start one of the [12 lessons](#what-it-does), such as Tell me
about yourself or an HR round. Each takes a few minutes inside a normal call.

## What it does

- **Video calls with a 3D character.** 13 characters with American (7), British (3) and Indian (3)
  accents. She keeps eye contact, nods while you talk and lip-syncs to her own voice.
- **You can interrupt her.** Start talking and her voice drops at once; she stops when she hears
  it's really you, and remembers only the part of her line you actually heard.
- **Time to think.** She waits longer after "umm", "and" or "I think" than after a finished
  sentence, and if you go quiet after her question she offers help step by step instead of moving
  on. Settings > Listening > Give Me More Time makes her wait longer still.
- **12 short lessons**: Nice to meet you, Coffee and Wi-Fi, small talk with someone new, How was
  your weekend?, airport check-in, booking by phone, complaining politely, Tell me about yourself,
  an HR round, IELTS Speaking Parts 1 and 2, and Office English for global calls.
- **Hints** when you're stuck, and **tips after the call**. No scores or grades. With the Standard
  brain your lines are checked a few at a time during the call, so the tips are ready sooner after
  you hang up. When you spoke enough and there is no other note, the tips show your speaking pace
  ("About 95 words a minute while you were speaking").
- **"Sorry, I missed that"**: when you clearly spoke and no words came through, she asks you to
  say it again with a fixed line (never twice in a row, at most three a call, not for a TV).
- **Call Length** (Settings > Listening, Off by default; 5, 10 or 15 minutes): in a chat she says
  goodbye near the time and the call ends into the tips. Lessons keep their own time.
- **One reminder, if you ask for it.** Under your interview or exam date, "Remind me the day
  before" is off until you turn it on; iOS asks about notifications only then. It is one
  notification the evening before, set on the iPhone with no server, and it says only "Time for a
  quick practice?". Changing the date, Forget Everything About Me and Reset cancel it.
- **Three coach marks, each shown once**: a hand-drawn circle round Hint the first time you seem
  stuck, one round the mic in your first two calls when she starts a long reply, and one round the
  gear after your first call, when she remembers something. At most one a day.
- **A chat view** with the whole conversation as text, during the call.
- **Safety turns** are caught in code before any brain sees them: she answers with a fixed line,
  and for self-harm or harm to others a helpline card shows (India, US, UK, Ireland, Canada and
  Australia numbers; findahelpline.com elsewhere). Settings > About > Safety says what happens and
  shows the same card. Press and hold a reply in the chat for Report This Reply (your own Mail app).
- **Settings > What Maya Remembers** lists everything kept about you in plain sentences; each line
  can be removed.

It doesn't correct you mid-sentence, tell you whether you'll get the job, save your calls, or look
anything up online.

## Measured

All numbers below were measured on a Mac (M1 MacBook Air, 8 GB) with the app's own Swift code and
models. None were measured on an iPhone yet.

**After-call tips.** Quick run of [`scripts/eval_all.sh --quick`](scripts/eval_all.sh), 3 October
2026, on typed sentences (so speech recognition errors aren't included). "Mistakes caught" is on
[`tests/corrections/fresh.json`](tests/corrections/fresh.json), lines written before the latest
rules, which is the honest figure; the sets the rules were tuned on score higher.

| Brain | Good English wrongly "corrected" | Mistakes caught (fresh set) |
|---|---|---|
| Standard (Apple Intelligence) | 1 of 92 | 91% |
| Basic (Qwen3-1.7B) | 0 of 92 | 87% |
| Smarter (Qwen3-4B) | 0 of 92 | 91% |

The Qwen brains answer with some randomness, so these move by a sentence or two between runs. Which
sentences count as correct was decided by the test's author, not an English teacher.
[`scripts/check_corrections.sh`](scripts/check_corrections.sh) runs the tips test on its own.

**Speed.** Best clean runs from [`scripts/bench_latency.sh`](scripts/bench_latency.sh) on the
same Mac:

| Step | Mac, measured |
|---|---|
| Speech recogniser, final text | 0.14-0.25 s |
| Smart Turn (has the learner finished?) | 3-13 ms |
| Basic: first token, speed | 0.17-0.32 s, 25-42 tokens/s |
| Smarter: first token, speed | 0.6-1.2 s, 7-10 tokens/s |
| Her voice (Kokoro), first 4-6 words, warm | 0.16-0.17 s |

Apple's model isn't usable as a figure on an 8 GB Mac, and the Mac was shared and swapping, so its
worst runs were 3-10x slower. iPhone targets and estimates are in [docs/STATUS.md](docs/STATUS.md)
under "Speed".

**Speech recognition by accent.** Apple's recogniser with this app's options, run on macOS 26 by the
Mac repo's [`asr_accents.py`](https://github.com/thisisharsh7/english-partner#accent-test), 9 October
2026, 174 short clips from open accent sets. Mean word error rate per clip:

| Speech | WER |
|---|---|
| Read speech, British, Scottish/Irish and US (VCTK) | 1.4-2.1% |
| Indian (Svarah, EdAcc) | 9.6-10.8% |
| Conversational US (EdAcc, the control) | about 26% |
| Conversational Nigerian, Kenyan and heavy L2 (EdAcc, AfriSpeech) | 28-41% |

The locale (en-IN, en-US, en-GB) barely changes these. Samples are small (7-20 clips per group), and
Filipino speakers and Common Voice aren't included. The full table is in the Mac README.

## Known limits

- **Tested on one iPhone 16.** Not yet on any older iPhone.
- **The Basic brain has never run on an iPhone without Apple Intelligence**, the phones it's meant
  for.
- **Much of the newer work** (lessons, hints, the after-call tips, the silence help, ignoring a TV
  in the background, the coach marks, the safety replies and the Safety page, What Maya Remembers,
  the tips checked during the call, the speaking pace, "Sorry, I missed that", Call Length, the
  reminder) passes its logic checks on the Mac but hasn't had a full test on a phone. The reminder
  has not been tried on the phone at all: no notification has been scheduled on a device yet.
- **Accents far from the recogniser's training** (Nigerian, Kenyan, heavy L2) get 28-41% of words
  wrong in conversation, so tips for those learners are less reliable.
- **Long calls** (30 minutes or more) may crash on some iOS versions because of a bug in the voice
  engine.
- **Her replies and tips come from small on-device models** and can be wrong. The lessons were
  written with AI help and no English teacher has reviewed them yet.

[docs/STATUS.md](docs/STATUS.md) has the day-to-day picture.

## Privacy

No account, no analytics, no ads, no tracking, and no Saybol server for the app to talk to.

It can't do damage: Saybol never sends anything or acts for you, and can't reach your other apps. The only network
use is downloading the models; anything else that leaves the iPhone is something you copy, share or send yourself.

| What | Leaves the phone? | Who can read it |
|---|---|---|
| Speech recognition, her replies, her voice | No, all done on the iPhone | Nobody but you |
| Your audio | Never recorded | Nobody: nothing is kept |
| The call transcript | No. Kept in memory only, gone when the next call starts | Nobody but you |
| Lesson progress, practice log, last tips, lines the recap already checked, settings | No. Saved on the iPhone; Settings > What Maya Remembers shows each one and Forget Everything About Me deletes them (models kept); Settings > About > Reset Saybol deletes everything | You, on your iPhone (and in your iPhone backup, if you make one) |
| The interview reminder (off until you turn it on) | No. One notification set on the iPhone by iOS; no server sends it, and it says only "Time for a quick practice?" | Anyone who can see your lock screen; it doesn't say what it's for |
| Model downloads | A normal download request (so your IP address) to huggingface.co and Apple: about 150 MB on the first call, plus Basic or Smarter if you choose them. Each file is pinned to a fixed version | Hugging Face and Apple see your IP address and which file, nothing about you or your calls |
| Report This Reply | Only if you press Send. It opens your own Mail app | Your email provider and me; only that reply |
| Copy My Practice Stats | Only if you paste or share it. Numbers only, never what was said | Whoever you share it with |
| Helpline card | Only if you tap it: an ordinary phone call, or findahelpline.com in Safari | Your phone network sees the number; findahelpline.com sees your IP address |
| Privacy Policy and Website links (About) | Only if you tap them: saybol.pages.dev in Safari | Cloudflare (the host) sees your IP address |
| TestFlight crash reports | Only if you allowed them in iOS. They go to Apple, then to me | Apple and me; never your calls |

To check it yourself: after the first download, turn on airplane mode and do a call. Or turn on Settings > Privacy &
Security > App Privacy Report, use Saybol for a few days, and look at Saybol's network activity: only Hugging Face
(huggingface.co and hosts ending in hf.co), on download days. The App Privacy Report check hasn't been done on an
iPhone yet; the list above comes from reading the code (9 Oct 2026). The Mac version works the same way: its only
network use is the pinned model downloads from Hugging Face; since 9 Oct 2026 the 3D character code (three.js,
TalkingHead) ships with it instead of coming from jsDelivr on the first run.

The full policy is at [saybol.pages.dev/privacy](https://saybol.pages.dev/privacy) (source in
[site/privacy.html](site/privacy.html)).

## How it works

```
microphone (voice processing, echo cancellation)
  -> voice detection (Silero VAD)
  -> speech to text (Apple SpeechAnalyzer, live; your region's English, or Settings > Listening > My Accent)
  -> has the learner finished? (Smart Turn v3.2, plus the last few words)
  -> reply, streamed (Apple Foundation Models, or Qwen3 through llama.cpp)
  -> her voice (Kokoro, piece by piece, with word timings)
  -> speaker, plus mouth shapes for the 3D character (TalkingHead in a WKWebView)
```

Three brains, picked in Settings:

| Brain | Model | Download |
|---|---|---|
| Standard | Apple Intelligence (Foundation Models) | None, it's part of iOS |
| Basic | Qwen3-1.7B, 4-bit | 1.1 GB, for iPhones without Apple Intelligence |
| Smarter | Qwen3-4B-Instruct-2507, 4-bit | 2.5 GB, optional; needs about 3.2 GB of free memory |

[docs/OVERVIEW.md](docs/OVERVIEW.md) explains each step in more detail.

## Requirements

- iOS 26.
- For the Standard brain: an iPhone with Apple Intelligence (iPhone 15 Pro or newer) with it turned
  on. Other iOS 26 iPhones must download the Basic brain (1.1 GB) first; that path hasn't been
  tried on such a phone.
- The Smarter brain is offered on any iPhone but only used when about 3.2 GB of memory is free.
- About 150 MB free for the first download, plus 1.6 GB for Basic or 3.5 GB for Smarter.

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
iPhone with iOS 26. Test on a device rather than the simulator: the app depends on the microphone,
SpeechAnalyzer and Apple Intelligence. Use the Release configuration, since the audio code is
several times faster than in Debug. Regenerate the project after editing `project.yml` or adding
files.

### Checks

The app's pure logic has small checks that build and run on the Mac in seconds:

```sh
scripts/check_turn_gate.sh   # who is talking, when a turn ends, the silence help
scripts/check_lessons.sh     # lessons, goals, progress, recap, correction rules
scripts/check_variety.sh     # she doesn't repeat herself
scripts/check_speed.sh       # "slow down" and "speak faster"
scripts/check_judge.sh       # the word list and the tips review, with stub brains
scripts/check_corrections_stub.sh  # known-wrong stub brains must score as wrong
python3 scripts/check_pins.py      # every model download is pinned to a commit
scripts/check_traces.sh      # recorded turn traces still give the same turns
python3 scripts/check_good_tags.py  # tag_good.sh and bisect_traces.sh, in a throwaway repo
python3 scripts/mutation_check.py --quick  # each check must fail when the code it guards is broken
```

Known-good builds: when a build has been tried on the phone and works, `scripts/tag_good.sh <commit>` marks it with
an annotated `good-<date>` tag (local; `--push` shares it). When a turn-taking problem shows up later,
`scripts/bisect_traces.sh [captured call folder]` runs `git bisect` with `scripts/check_traces.sh` from the latest
good tag to HEAD and prints the commit that broke it, skipping commits the check can't judge.

`scripts/eval_all.sh [--quick]` runs those plus the tips, coach, repetition and (full mode) latency
tests for every brain whose model files it finds (`SAYBOL_GGUF_DIR`), and prints one table ending in
`RESULT: P pass, F fail, S skip, T timeout`; a skip or timeout is not a pass. It takes about 30
minutes in quick mode. There is no CI: these run by hand. `scripts/testflight.sh` archives a build
and uploads it to TestFlight.

## Repo layout

```
EnglishPartner/   the app (SwiftUI), still named after the app's old name
  Web/            the 3D character page, the characters (.glb) and room photos
  Lessons/        lessons.json
project.yml       XcodeGen project definition
scripts/          dependency fetching, checks, benchmarks, TestFlight upload
tests/            test data and harnesses for corrections, hints, coach, latency
site/             the website (see site/README.md)
docs/             status, overview, changelog, TestFlight texts
```

Docs: [STATUS](docs/STATUS.md) (done, in progress, next), [OVERVIEW](docs/OVERVIEW.md) (how a call
works), [CHANGELOG](docs/CHANGELOG.md) (by day), [CLAUDE.md](CLAUDE.md) (build notes and rules
learned the hard way).

## Credits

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

Saybol's own code has no licence file yet, so no open-source licence is granted for it.

iPhone, Apple Intelligence and TestFlight are trademarks of Apple Inc. Saybol isn't affiliated with
or endorsed by Apple.

---

## Why and how it was made

Plenty of people can read and write English well and still freeze when they have to say it out
loud, and a job interview is where that hurts most. Practising with a person costs money, needs a
schedule and can feel embarrassing. I wanted something you could open at night and talk to for ten
minutes without being judged, and that didn't send recordings of your voice anywhere.

I'm one person, and I built Saybol with a lot of help from
[Claude Code](https://claude.com/claude-code): the app, the website and much of the text. A Mac
version written in Python came first and is kept in step with this one:
[english-partner](https://github.com/thisisharsh7/english-partner).

Harsh, 9u.harsh@gmail.com. Bug reports and "she said something odd" stories are welcome.
