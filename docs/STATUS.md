# Saybol: where things stand

Read this before starting work; update it before ending a session (move items between sections,
add dates). Newest first inside each section. Keep it short: details belong in commits,
research notes or CLAUDE.md rules.

Last updated: 29 Sep 2026

## Current state

- App name **Saybol** (was English Partner, then Speaky). Bundle id `com.thisisharsh7.saybol`.
  The Xcode project, target and folders are still called `EnglishPartner` on purpose.
- Branch: `main` (feature/auto-brain was fast-forwarded into it on 29 Sep; both are identical).
- Brains: Standard (Apple Intelligence), Basic (Qwen3-1.7B, 1.1 GB, for phones without Apple
  Intelligence), Smarter (Qwen3-4B, 2.5 GB, optional).
- 13 characters, all VRoid-based (see Characters below). Every character's voice is downloaded on
  the first call, so later calls work offline.
- Mac app (`~/Developer/english-partner`, main) is in sync with iOS as of iOS `66e1e67`
  (Mac `498194e`). Every iOS change gets ported there (see the memory rule / ask Claude).
- Landing page: https://saybol.pages.dev (Cloudflare Pages project `saybol`, D1 `saybol-waitlist`).
  Deploy with `site/deploy.sh`.

## In progress

- Nothing running. Waiting on the owner's pick of the next feature (see Next).

## Next

Top candidate (29 Sep): **Lessons + in-call hints** (awaiting owner go-ahead). User feedback:
"feels like a normal chatting tool"; the #1 complaint about AI speaking apps is "just a chatbot".
Research notes: user_feedback_language_apps.md, lessons_design.md, lesson_catalog.md (40 lessons,
7 categories, first 12 listed), lessons_implementation.md (data model, brain, completion, screens
with ASCII mockups, 10-step build plan), in_call_hints.md.
- Lessons all open (no locks). 3-8 min each. Complete = time + own speaking (~1/3 of the time)
  + 2 of 3 goals; otherwise "Practised, try again", never "failed". Free talk stays.
- Screens: home "Today's lesson" card + streak pill; lessons list by category; lesson detail;
  in-call time ring, goals pill, hint lightbulb; recap with "say it better" lines.
- Hints: lightbulb in the control bar; tap = starter, again = frame, again = full sentence;
  2-3 options + repair phrase; tap to hear (neutral voice, mic paused); fade when the learner
  speaks; generated in the background while she talks, canned ones meanwhile.
- Build order (~2-3 weeks): home + lessons screens (show owner) -> lesson calls -> recap ->
  hints -> Mac port.

Other candidates from research on 29 Sep (owner to choose):
- From Duolingo's Video Call (duolingo_video_call.md): better turn-taking for beginners (longer
  wait, "um" tolerance, optional hold-to-talk, "sorry, I missed that"); a ringing screen that hides
  the first reply; a post-call recap with 2-3 "say it more naturally" rewrites; distinct
  personalities and visible memory; user-chosen call length.
- Languages (multiple_languages.md): Hindi UI plus Hindi hints now (~1-2 weeks; Apple's model
  can't write Hindi, Qwen can); teaching Spanish/French later via a LanguageProfile.

2. Hide the Smarter brain on phones with less than 8 GB of memory.
3. Test the Basic brain on the phone (launch argument `-forceBasic YES`), and a long-call soak test.
4. TestFlight (needs the owner): Apple Distribution certificate; App Store Connect record (name
   Saybol, bundle id above); privacy answers, age rating, EU trader status; paste
   `docs/testflight.md`; screenshots; then `scripts/testflight.sh`.
5. Optional: buy saybol.com on Cloudflare Registrar, then point Pages, og/canonical URLs and the
   app's Privacy/Website links at it; Email Routing for hello@saybol.com.
6. Three more men (Leo am_fenrir, Oliver bm_fable, Rohan hm_psi) plus a new face so Ethan and
   Arjun stop sharing one. Needs VRoid Studio (installed in /Applications): either the owner
   makes them, or Claude drives it once cmux Computer Use works (it reported "onboarding still in
   progress" on 29 Sep even with both permissions granted).

## Characters

- Picker order (Persona.swift, also the site): Maya, Michael, Emma, Zoe, Ethan, Priya, Bella,
  George, Holly, Ananya, Arjun, Mia, Chloe. Look-alikes never sit together (Ethan/Arjun share a
  face; Maya/Priya, Priya/Ananya, Emma/Chloe look alike). Each has a colour (Persona.colors)
  drawn behind a transparent portrait, the same as their card on the website.

- Built from pixiv's official VRoid sample models (free for commercial use and modification, no
  credit required), recoloured and restyled by script, converted for TalkingHead with visemes,
  blinks, hair swing (hair-only dynamic bones) and baked AO. Built without the hinzka donor face
  (its embedded licence says Redistribution_Prohibited).
- In the app: `EnglishPartner/Web/characters/*.glb` + `hair.js`, portraits in
  `Assets.xcassets/portrait_<voiceid>`, voices in `Persona.swift`, model map and ANIME_SHADE
  shading in `Web/avatar.js`.
- Build workshop (scripts, presets, base VRMs, Blender VRM add-on, render harness):
  `/private/tmp/claude-501/-Users-harsh-Developer-laya/08a042e2-64c2-452a-8eeb-887175e07082/scratchpad/charbuild`
  (README.md inside). It is in a temp folder the system can wipe; copy the scripts somewhere
  permanent before relying on it.
- Old characters (Ready Player Me, DialogLab and unlicensed GitHub models, non-commercial or no
  licence): removed from both apps; backup with licence notes in `~/Developer/saybol-old-characters`.
- Rejected routes: MakeHuman/MPFB script (looked bad), fully AI-generated characters (not usable
  yet, see research note ai_3d_characters.md).

## Decisions

- No hosted services in the app: everything runs on the phone; only model downloads use the network.
- Free only: no paid tools, artists or assets.
- Characters look 18-24, friendly, modestly dressed; no school uniforms.
- Keep the app small: ship only what is used (app is ~48 MB before model downloads).

## Where to look

- What the app is and how it works: `docs/OVERVIEW.md`. History by day: `docs/CHANGELOG.md`.
- Build and rules: `CLAUDE.md`. TestFlight texts: `docs/testflight.md`.
- Research notes: `~/Developer/research_notes/Offline AI English speaking partner/` (character
  notes: character_workflow.md, character_age.md, more_characters_voices.md, ai_3d_characters.md).
- Research on the landing page, licences and names from earlier sessions is summarised in the
  commits of `site/` and in `docs/testflight.md`.
