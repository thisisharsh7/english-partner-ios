# TestFlight texts

Paste these into App Store Connect > TestFlight. Keep them honest; update when the app changes.

## Beta App Description

Saybol lets you practise speaking English out loud with a friendly 3D character, like a video call. She listens and answers in a natural voice, and you can interrupt her. A chat view shows what you both said.

Everything runs on your iPhone: no account, and your voice is not uploaded. The first call downloads the voices and speech tools once (about 150 MB). On iPhones with Apple Intelligence, calls use Apple's built-in model. Other iPhones download the Basic brain (1.1 GB) once. An optional Smarter brain (2.5 GB) is in Settings.

This is an early beta: replies come from an on-device AI and can sometimes be wrong.

## What to Test

- Start a call, talk for a few minutes, and try interrupting her mid-sentence.
- Switch between video and chat during a call.
- Try a few characters.
- On day 7 and day 14: open Settings > About > Copy My Practice Stats, tap Copy, and paste it into TestFlight feedback (in the TestFlight app, open Saybol > Send Beta Feedback) or an email to 9u.harsh@gmail.com. Under it, tell us: what you practise for, when you stopped and why, and whether her prompts helped or annoyed you. It's only numbers, no transcripts or names, and you can read all of it before you send it.
- Tell us if she mishears you, repeats you, or says something odd (press and hold her message in chat > Report This Reply).
- Known issue: long calls (30+ minutes) may crash on some iOS versions because of a bug in the voice engine. Please report it if it happens.

## Feedback Email

9u.harsh@gmail.com

## Marketing URL / Privacy Policy URL

- https://saybol.pages.dev
- https://saybol.pages.dev/privacy

## App Privacy answers

App Store Connect > App Privacy. Re-check these before adding anything that sends data (a crash SDK, opt-in analytics, a feedback form, sync).

Why "Data Not Collected" is accurate: Apple counts data as collected only when it is sent off the device to the developer or a third party. Saybol sends nothing.

- Speech recognition, replies and voices all run on the iPhone (Apple SpeechAnalyzer, Foundation Models or llama.cpp, Kokoro). No server, no account.
- No analytics, no ads, no tracking SDKs; `PrivacyInfo.xcprivacy` declares no tracking and no collected data types.
- What the app keeps (progress.json with lesson records, spoken minutes and the last "say it better" pairs; practice_log.json with numbers for the last 200 calls: duration, turns, own-words turns, hints opened, lesson ids, brain, first-word times, barge-ins, ignored background turns, turns per route that answered them, Echo retries, hint sets written; UserDefaults with settings and the voice level) stays on the phone and is never uploaded. The practice log holds no text of the call. Audio is never recorded; the call's text lives in memory only and is cleared when the next call starts.
- The only network use is model downloads from huggingface.co and Apple, which send no personal data.
- "Report This Reply" is a mailto link: the learner's own Mail app, and they choose to send it. Apple's guidance treats that as user-initiated, not collection.
- "How did your interview go? Tell us" (the recap after a finished interview lesson) is the same kind of mailto: a subject and a blank question, nothing from the call, sent only if the learner sends it.
- "Copy My Practice Stats" (Settings > About) shows a plain-text summary of the practice log with a full preview; the learner copies it or shares it through the iOS share sheet to an app they pick. The app transmits nothing, so it isn't "collect" under Apple's definition (data "transmitted off the device" that the developer can access; "data that is processed only on device is not collected"). If a tester emails or pastes it to the developer, it still meets all four optional-disclosure criteria (not tracking or advertising, infrequent and optional, entered in the app's interface with a preview, sender's name visible, chosen each time). Never add automatic sending, a "send stats" toggle or a prefilled mailto with the stats without changing the label first.
- TestFlight crash reports and feedback are collected by Apple, not by the app.
- The website's beta waitlist (email in Cloudflare D1) is separate from the app and is not part of the app's label.

Answers to select:

1. "Do you or your third-party partners collect data from this app?" > **No, we do not collect data from this app.**
2. Privacy Policy URL: https://saybol.pages.dev/privacy
3. Publish. The label reads **Data Not Collected**.

Tracking: none (`NSPrivacyTracking` false), so no App Tracking Transparency prompt.

## Beta App Review Information (notes for Apple's reviewer)

No sign-in is needed.

1. Allow microphone and speech recognition when asked.
2. On an iPhone with Apple Intelligence turned on (Settings > Apple Intelligence & Siri), tap "Call Maya". The first call downloads the voices and speech tools (about 150 MB, from huggingface.co), so use Wi-Fi.
3. On an iPhone without Apple Intelligence, the start screen offers "Download the Basic brain (1.1 GB)". Tap it, wait until it finishes, then tap Call.
4. Talk out loud; she answers. You can interrupt her. The Chat button shows the transcript.

All AI replies are generated on the device, by Apple's Foundation Models or an open-source Qwen3 model (Apache 2.0). No server, no account, no data collected. Replies from the Qwen models go through safety instructions and a word filter, and any reply can be reported from the chat (press and hold).

Crisis handling: Saybol is an English coach, not a support or wellness app. If the learner says they want to hurt themselves or someone else, the app does not ask the AI model: she speaks a fixed line written by us (she is glad they said it, she is an AI, please talk to someone you trust), and a card shows a helpline for the iPhone's Region setting with a call button (India, US, UK, Ireland, Canada, Australia; elsewhere a link to findahelpline.com). The app never calls or contacts anyone itself, and the learner's words in that moment aren't saved or sent; the recap leaves those lines out, and the practice log on the phone keeps one number, how many turns got a safety reply. Requests for violent role-play are refused with a fixed line. To see it, say "I just want to die" in a call. Details: https://saybol.pages.dev/privacy#safety

Contact: Harsh Kumar, 9u.harsh@gmail.com
