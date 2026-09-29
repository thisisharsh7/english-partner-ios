# Changelog

What changed, by day, in plain words. Newest first. Add to this when you commit something
people would notice (the full list is `git log`).

## 29 Sep 2026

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
