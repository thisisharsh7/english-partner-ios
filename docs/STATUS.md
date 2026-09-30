# Saybol: where things stand

Read this before starting work; update it before ending a session (move items between sections,
add dates). Newest first inside each section. Keep it short: details belong in commits,
research notes or CLAUDE.md rules.

Last updated: 30 Sep 2026 (seamless lessons)

## Uncommitted, awaiting owner review (30 Sep)

**Seamless lessons** (30 Sep, on top of 9921fe8, NOT committed; research: seamless_lessons_flow.md):
lessons now start inside a normal call. First call of the day: her greeting offers the next lesson
(interviews first, next unfinished) with "Let's practise" / "Just chat" chips; yes (voice or chip)
switches the same call (`CallEngine.startLesson`: brain `restart` on both brains, bridge line from
the role, then the opener; clock, goals, pacing, hints and recap from the switch; no carry-over, no
character switch). Practise menu in the call header; spoken requests (`Practice.request`) switch,
mentions only show a chip; "stop the practice" / "let's just chat" and finishing go back to chat
(`backToChat`, `endLesson` saves each attempt). Offer rules in progress.json (`offers`); Settings >
Practice > Start Practice Automatically (UserDefaults `autoPractice`). Removed: home card, streak
pill, LessonsView.swift (sheet, detail, per-lesson character; `role.voice` dropped from the JSON).
Checks pass (check_lessons incl. offer rules, yes/no, requests vs mentions, pick order;
check_turn_gate; hints_check; compile). Not yet run on the phone; device test script in the
session report. Not ported to the Mac app by this change (another agent is porting lessons there).

Lessons (12 lessons, lesson calls, recap), in-call hints (free talk + lessons) and the
background-voice fix (TurnGate, Tune to Your Voice, Mic Mode, Hold to Talk, AGC off) are built,
checks pass, installed on the phone, NOT committed. Owner said: commit and push only after review.
Pending decisions:
- Lessons entry: decided 30 Sep: seamless in-call flow (above), replacing the card and the
  lessons_entry_ux.md book button.
- Interruption fixes 2 ("oh, sorry, go ahead") and 5 (resume after a false stop) skipped by the
  owner for now; 1, 3 and 4 are built (In progress below).
- Pitch (high_stakes_demand.md): lead with job interviews and HR rounds; IELTS demand in India is
  falling fast.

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

- **Interruptions** (30 Sep, uncommitted, awaiting a device test; interruption_audit.md fixes 1, 3,
  4): both brains keep only what the learner heard of a cut line, plus "…" (`interrupted(heard:)`:
  LlamaBrain rolls the KV cache back with `llama_memory_seq_rm`, Brain rebuilds its session from the
  transcript); a reply cut before a word was heard is forgotten with its prompt, which is sent again
  merged with the learner's next words. Chat bubble, echo schedule and hints use the heard text.
  TurnGate: backchannels never stop her; one stop phrase does, at the learner's level. Duck 0.15 with
  a 40 ms ramp, 40 ms fade on stop; avatar brows/eye contact/calmer mouth on the duck, a nod on the
  stop, relax on a false alarm. Checks: `scripts/check_turn_gate.sh`, tests/hints_check, and a Mac
  LlamaBrain harness (scratchpad llama_harness, Qwen3-1.7B: cache ends at line start + heard
  tokens; "repeat what you said" gave only the heard words). Apple transcript rebuild not yet seen
  on the phone. Device test script: in the report / interruption_audit.md section 6. Not yet ported
  to the Mac app (which already truncates, but has no backchannel list, stop phrases or reaction).
- **Learner pacing** (30 Sep, uncommitted, installed, awaiting a device test): TurnPacing.swift
  (pure) sets the pause she waits from Smart Turn plus the transcript's ending (filler / unfinished
  / complete) and a step from Settings > Listening > Give Me More Time (default More), A1/A2 and
  interview/exam lessons. Before: she answered 0.26 s into any pause Smart Turn scored >= 0.5 (it
  scored 0.76-0.97 after "I think", "experience in", "matlab"). Filler-only turns are dropped and
  fillers never barge in. Research: learner_pacing.md. Device test script: end of
  learner_pacing.md (pauses and fillers at each setting, free talk and an interview lesson; watch
  the "pause: smart turn" logs). Not yet ported to the Mac app.
- **TV / background voices** (30 Sep, uncommitted, awaiting a device test): TurnGate.swift (pure
  gating rules, `scripts/check_turn_gate.sh`), VoiceLevel (tuned or adaptive learner level in
  UserDefaults), VoiceTune.swift (tune screen, MicMode picker), CallEngine.listen() runs on the
  gate, AGC off in AudioIO, Settings > Listening (tune, mic mode, hold to talk). Research:
  tv_background_voices.md. To verify on the phone: TV 2-3 m away, AGC-off recognition, the
  "learner level" / "ignored a turn" logs. Not yet ported to the Mac app.
- **Lessons** (29 Sep, uncommitted, awaiting the owner's review and a device run): 12 lessons in
  `Lessons/lessons.json` (Lesson.swift), progress and streak in `progress.json` (Progress.swift),
  lesson prompts in Persona/Brain/LlamaBrain, lesson mode in CallEngine (speaking seconds from
  voice detection, keyword goals plus an Apple-model check, steer line, closing line, partial
  saves), screens in LessonHUD/RecapView (entry: seamless, above). Complete = time (or every goal) + own
  speaking floor + most goals. Logic checks: `scripts/check_lessons.sh`. Not yet run on the phone.
- **In-call hints** (29 Sep, uncommitted, not yet run on the phone): Hints.swift/HintsView.swift
  wired into CallEngine for free talk and lessons (canned at once; Apple-model hints on Standard,
  canned only on the Qwen brains). Lightbulb in the control bar (5 slots, spacing 14), panel above
  the controls in video, dashed ghost bubble in chat, "hear it" in a neutral voice with the mic
  ignored, recap shows hints used. Checks: `tests/hints_check` (command in its header).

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
