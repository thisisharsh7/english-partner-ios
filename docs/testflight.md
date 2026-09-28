# TestFlight texts

Paste these into App Store Connect > TestFlight. Keep them honest; update when the app changes.

## Beta App Description

Speaky lets you practise speaking English out loud with a friendly 3D character, like a video call. She listens and answers in a natural voice, and you can interrupt her. A chat view shows what you both said.

Everything runs on your iPhone: no account, and your voice is not uploaded. The first call downloads the voices and speech tools once (about 150 MB). On iPhones with Apple Intelligence, calls use Apple's built-in model. Other iPhones download the Basic brain (1.1 GB) once. An optional Smarter brain (2.5 GB) is in Settings.

This is an early beta: replies come from an on-device AI and can sometimes be wrong.

## What to Test

- Start a call, talk for a few minutes, and try interrupting her mid-sentence.
- Switch between video and chat during a call.
- Try a few characters.
- Tell us if she mishears you, repeats you, or says something odd (press and hold her message in chat > Report This Reply).
- Known issue: long calls (30+ minutes) may crash on some iOS versions because of a bug in the voice engine. Please report it if it happens.

## Feedback Email

9u.harsh@gmail.com

## Marketing URL / Privacy Policy URL

- https://speaky-223.pages.dev
- https://speaky-223.pages.dev/privacy

## Beta App Review Information (notes for Apple's reviewer)

No sign-in is needed.

1. Allow microphone and speech recognition when asked.
2. On an iPhone with Apple Intelligence turned on (Settings > Apple Intelligence & Siri), tap "Call Maya". The first call downloads the voices and speech tools (about 150 MB, from huggingface.co), so use Wi-Fi.
3. On an iPhone without Apple Intelligence, the start screen offers "Download the Basic brain (1.1 GB)". Tap it, wait until it finishes, then tap Call.
4. Talk out loud; she answers. You can interrupt her. The Chat button shows the transcript.

All AI replies are generated on the device, by Apple's Foundation Models or an open-source Qwen3 model (Apache 2.0). No server, no account, no data collected. Replies from the Qwen models go through safety instructions and a word filter, and any reply can be reported from the chat (press and hold).

Contact: Harsh Kumar, 9u.harsh@gmail.com
