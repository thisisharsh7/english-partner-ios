# Changelog

What changed, by day, in plain words. Newest first. Add to this when you commit something
people would notice (the full list is `git log`).

## 30 Sep 2026

- Lessons start inside a normal call (uncommitted, awaiting the owner's review). Tap Call as
  before; on the first call of the day she offers one lesson ("Want to practise Tell me about
  yourself today? About six minutes. Or we can just chat.") with two chips. Say yes or tap and the
  same call becomes the lesson; anything else is a normal chat. A Practise menu in the call header,
  "let's practise an HR round", and "stop the practice" work any time; after a lesson she offers the
  next one or goes back to chatting. Two declines in a row pause the offer for 3 days; Settings >
  Start Practice Automatically starts it without asking. Gone: the Today's lesson card, the streak
  pill, the lessons sheet and detail page (the streak is one line in the recap now, and a lesson's
  phrases are in the hint panel and the recap).
- Interrupting her feels smarter (uncommitted, not yet run on the phone). After you cut her off she
  remembers only what you actually heard, so "what were you saying?" gets the right answer.
  "Mm-hmm", "yeah", "okay" and "I see" no longer stop her; "stop", "wait", "sorry?" or "hold on"
  alone do (a TV saying them doesn't). The moment you start talking her voice dips further and she
  raises her brows and looks at you; when she stops she fades out and gives a small nod. Time to
  silence is still about 0.8-1.3 s (the docs used to say half a second).
- She no longer jumps in while the learner pauses to think (uncommitted, not yet run on the
  phone). How long she waits now depends on Smart Turn and on the words so far: ~1 s after a
  finished sentence, 2-4 s after "umm", "and", "went to the" or "I think". "Umm", "haan" and other
  fillers never stop her or get an answer. New Settings > Listening > Give Me More Time (Normal,
  More, Most; More by default); beginners and interview/exam lessons get extra. Checks:
  `scripts/check_turn_gate.sh`.
- TV and people talking nearby no longer count as the learner (uncommitted, not yet run on the
  phone). A turn needs ~0.5 s of speech (~0.8 s to cancel her reply while she thinks), must be
  mostly as loud as the learner (12 dB margin, 75 % of its speech), and she stops talking only on
  2 of the learner's words. New "Tune to your voice" step before the first call and in Settings;
  Settings also gets Microphone Mode (opens Voice Isolation) and Hold to Talk. Voice processing's
  automatic gain control is off. Checks: `scripts/check_turn_gate.sh`.

## 29 Sep 2026

- In-call hints: a Hint lightbulb in every call (free talk and lessons) shows what you could say
  next, a little at a time (a starter, then a frame, then the full sentence), with a button to hear
  it in a neutral voice. Lesson recaps show how many hints you used.
- Lessons: 12 short roleplay lessons (café, small talk, airport, phone booking, complaint,
  interview, HR round, IELTS Parts 1 and 2, office English) with live goals, a time ring, a
  closing line when done, and a recap with "say it better" lines in the character's voice.
  Home shows Today's lesson and a speaking streak; Reset also clears lesson progress.
- Switching characters is one smooth 0.3 s crossfade; each character appears in their own pose,
  centred on their head. Bella has a younger outfit (white raglan tee with rose sleeves).
- Landing page: blurred previews while images load (no blank cards or empty hero phone); Bella's
  new outfit is live.
- Landing page live with the 13 new characters (clips, portraits, 3D Maya, share image, credits).
- Each character's portrait sits on their own colour (same as the website cards) instead of pink;
  picker reordered so look-alikes are never next to each other.
- Characters switched to VRoid-based models (from pixiv's free official samples), then made
  sharper, softly shaded and dressed as young adults; skin no longer shows through clothes.
- Two new characters: Ananya (Indian, voice hf_beta) and Chloe (American, af_aoede). 13 in total.
- Every character's voice downloads on the first call, so all characters work offline afterwards.
- feature/auto-brain merged into main. Old copyrighted characters backed up to
  `~/Developer/saybol-old-characters` and removed from both apps; ~5 GB of build leftovers deleted.
- Added docs/STATUS.md, OVERVIEW.md and this changelog for tracking across sessions.

## 28 Sep 2026

- Renamed Speaky to **Saybol** everywhere (app, site, Mac app); bundle id `com.thisisharsh7.saybol`;
  site moved to saybol.pages.dev with a new wordmark and share image; old Cloudflare projects deleted.
- Basic brain (Qwen3-1.7B) for iPhones without Apple Intelligence, offered on the start screen.
- Settings: storage section with Reset Saybol, app version, privacy policy and website links,
  acknowledgements with full licence texts; the Done button removed.
- Safety rules, a word filter and "Report This Reply" in chat.
- TestFlight prep: version numbers, privacy manifest, upload script, beta texts and review notes.
- Landing page built and deployed: real app screens in the phones, character cards, voice demo,
  waitlist in Cloudflare D1, privacy and 404 pages, performance and honesty fixes.
- Tried our own CC0 Blender (MakeHuman) characters; replaced the next day because they looked bad.

## 27 Sep 2026

- The on-device voice loop: listen, think, speak, with download progress and release builds.
- Talking 3D avatar with lip sync from Kokoro's timing; video and chat modes.
- Optional Smarter brain (Qwen3-4B via llama.cpp), resumable download, remembered choice.
- Full redesign: start screen with settings sheet, wordmark and app icon, one press style,
  chat screen with blurred character backdrop, same controls in video and chat.
- Faster, more reliable interrupting; replies keep only spoken words (no emoji or stage directions).
- Six more characters with names and voices; sharper avatar, softer light, room backgrounds.

## 26 Sep 2026

- iOS project set up with a device check screen.
