# Saybol: where things stand

Read this before starting work; update it before ending a session (move items between sections,
add dates). Newest first inside each section. Keep it short: details belong in commits,
research notes or CLAUDE.md rules.

Last updated: 7 Dec 2026 ("Where things stand, 5 Dec" and "Four leftovers closed, 7 Dec" below; the dated sections
after them hold the details).

## Where things stand, 5 Dec

- **Built since 21 Nov** (iOS, compiled and covered by the model-free checks; each section says what reached the Mac):
  the helpline numbers for Canada and Australia, the site FAQ entry and the reviewer note; the recap's lines
  checked during the call (Standard only); the voice warm-up lengths, Smarter's six-word first piece and the Apple
  prewarm; the speaking pace line; coach mark C; "Sorry, I missed that"; Call Length; the interview reminder;
  Settings > About > Safety; "Report This Reply" in the chat menu. Mac only: the pacing and interruption rules it
  already had are now shown to fail (mutation rows). Built 15 Oct - 21 Nov: the dated sections from "Known-good
  tags" down.
- **Untested on the phone**: all of it, and everything since 15 Oct that runs in a call or on a screen. The checks
  are model-free; no phone call, Apple-model run or Qwen run has exercised the in-call recap batches, the
  warm-up, the pace number, mark C, the missed-turn line, the call-length goodbye, the reminder (no notification
  has ever been scheduled or shown), the Safety page, the recap cache, the reply gates or the test screens on a
  device. No `good-*` tag exists.
- **Owner's next steps**, in order:
  1. Install a Release build and capture real calls (`scripts/capture_call.sh good` / `bad-<symptom>` right after
     each): a free-talk call, a lesson, one repeated self-introduction (`already checked`, `recapCached`), and a
     5-minute Call Length chat to the goodbye. Tag a build that feels right with `scripts/tag_good.sh`.
  2. The reminder, on the phone (list in the 4-5 Dec section): turn it on for tomorrow's date, see iOS ask once,
     lock the phone and read the lock screen at 7 pm; then change the date, Forget and Reset, and check nothing
     comes.
  3. Settings > About > Safety at 375 pt, and "Report This Reply" opening Mail; say the 12 trigger lines and 10
     idioms on each brain (safety spec 5.7), still not done.
  4. Run the Apple-model eval on a Mac with room, one model at a time: `scripts/eval_all.sh --quick` (first real
     coach rule-break counts, brain-only recall, and the grammar flag against a run without it).
  5. Screenshots: `scripts/screens.sh` on the phone, then pick the references to keep.
  6. App Privacy Report: a few days of use, then check Saybol's network activity shows only Hugging Face on
     download days (README "Privacy"). The reminder must add nothing there.
  7. Deploy the site (privacy.html changed 4-5 Dec, the FAQ safety answer 7 Dec).
  8. TestFlight: `scripts/testflight.sh`, with the texts in docs/testflight.md.

## Four leftovers closed, 7 Dec

Model-free only; nothing here was tried on the phone or in a Mac call.

- iOS mutation rows for pacing and interruptions (the Mac got its nine on 23-24 Nov): ten rows, all KILLED by
  check_turn_gate. "TurnPacing.tail always complete", "an open ending waits no longer", "TurnPacing ignores the
  setting", "a filler-only turn is answered", "a held filler-only turn is answered", "isBackchannel always
  false", "backchannels count as fresh words", "hasStopPhrase always false", "her own stop word echoed back stops
  her" (SURVIVED at first, as on the Mac: one new assert on `hasStopPhrase` itself) and "a lone filler after her
  line is an answer". The last is the lone-filler test in the one-word-answer rule, which the 23 Nov entry called
  unreachable: on iOS it is reached when the word arrives in the first quiet chunk after her line, so it has a
  row and two asserts ("yes" there is an answer, "umm" isn't). check_turn_gate 476 (floor 476). No row dropped.
  The Mac has no row for that test yet.
- Mac: a full mutation run exited 2 on two stale rows, not one. "review never passes the global-calls lesson"
  (its text was in corrections.py twice since 17 Nov) now names the line in `review`; "coach_flags ignores
  barge-ins" (stale since mark C added a key after it, 30 Nov) matches the line again. Both KILLED; no row in
  either table is stale now. A full Mac run: 129 killed, 0 survived, exit 0. The full iOS run was not repeated.
- "Nothing is saved": the site FAQ safety answer (and its JSON-LD entry, same text; the JSON parses) and
  docs/testflight.md's crisis paragraph now say what the Safety page says: the words in that moment aren't saved
  or sent, and the practice log on the phone keeps one number, how many turns got a safety reply. Not deployed.
  Still the owner's: whether the practice log should stop counting the safety route instead. The helpline card's
  own last line ("Saybol doesn't save or send this.") was not asked for and is unchanged.
- Helpline card: the line under the number is `Helpline.hours`, from a `free` flag per region. "Free, any time of
  day." for IN, US, GB and IE (the note's table says free for each); "Any time of day." for CA and AU, where the
  note and the 24 Nov read of 988.ca and lifeline.org.au confirm 24/7 only. check_lessons +6 (floor 34885), one
  mutation row KILLED ("helpline card says free for every line"), compiles. Mac: `safety.helpline` gives the
  same `hours` and web/app.js prints it; test_lessons +6 (floor 27965), the same row KILLED, app.js
  syntax-checked. Not looked at in a screenshot (no puppeteer-core found on this Mac).

## Interview reminder, Safety page, "Report This Reply" (4-5 Dec; Decisions below, pocketty_learnings.md 4, nanomuse_learnings.md 8, safety_policy_offline.md 4)

All compiled and covered by model-free checks and mutation rows (all KILLED). **None tried on the phone.**

- Interview reminder (`InterviewReminder`, InterviewReminder.swift; the rule is pure, `sync` is the only iOS part):
  Settings > Listening > What I'm Practising For, under the date: "Remind me the day before", off by default. iOS
  asks for notification permission only when it is turned on (`allow`, alert and sound, no badge). One local
  notification (`UNCalendarNotificationTrigger`, one identifier, no repeat, default interruption level): 7 pm the
  day before, or 8 am on the day when that evening has gone; nothing later on the day or after it, nothing in
  the past. Title "Saybol", body "Time for a quick practice?", as Decisions says. No push, no server, no
  entitlement, no Info.plist key; the privacy manifest is unchanged.
- The learner agrees to one date: UserDefaults `interviewReminderDay` holds the day key it was turned on for, and
  a reminder exists only while it equals `goalDay`. So a changed date turns the toggle off (Decisions: "cancelled
  when the date changes") and needs it again; a cleared goal or date, the "How did it go?" follow-up, Forget
  (`Remembered.forgetKeys`) and Reset all leave nothing pending. `sync` removes the pending request and adds one
  only when the rule gives a time; it runs on the toggle, on any `goalDay` change (ContentView `onChange`, at
  launch too), on removing the line, in `forgetLearner` and `resetEverything`.
- What Maya Remembers lists it while it is still to come ("A reminder on 11 Oct, evening."); swiping the line
  turns it off. Under the toggle: when it comes and what it says, "It's too close to the date for a reminder.",
  or that notifications are off for Saybol.
- Choices made here, for the owner to judge: the two times (the notes say "evening" and "morning", no hour); the
  body is Decisions' wording, not pocketty's "Maya's free for ten minutes if you want."; exams get it too (any
  goal with a date); tapping the notification only opens Saybol, where the start screen and greeting already
  offer the interview lesson (no deep link); the toggle is not on the first-run goal sheet.
- Not handled: notifications turned off later in the iOS Settings app (the toggle still reads on and nothing
  arrives); a time-zone change after scheduling (the trigger keeps the wall-clock time).
- Settings > About > Safety (`SafetyView`; text in `Safety.aboutLead`, `aboutIntro`, `aboutPoints`): the privacy
  page's Safety section in the character's name with no "she", then the same `HelplineCard` a call shows, for
  the phone's Region, with no close button and no VoiceOver announcement (`close` is now optional).
- The page says "Nothing you said is kept" and that the practice log keeps one number, how many turns got a
  safety reply: the spec's "aren't saved, counted or sent" was not true of the practice log's `safety` route.
  privacy.html's bullet says the same now (dated 5 Dec). The site FAQ and docs/testflight.md's crisis
  paragraph say it too since 7 Dec. **Owner to decide**: whether the practice log should stop counting the safety
  route instead.
- Chat menu: "Report" is now "Report This Reply", the name the site, privacy page and testflight.md already used.
- Checks: check_lessons +1916 (floor 34879: the reminder's times from ten days before to three days after, off,
  changed date, malformed day, lock-screen words, the note, What Maya Remembers, remove, Forget; the Safety
  page's six points). Mutations, all KILLED: "reminder set though never turned on", "reminder kept for a changed
  date", "reminder set in the past", "reminder later on the interview day", "reminder the day after the
  interview", "reminder names the interview on the lock screen", "Forget keeps the reminder", "removing the
  reminder line leaves it on", "What Maya Remembers hides the reminder", "safety page says Saybol calls the
  helpline", "safety page promises never to report", "safety page says safety replies are never counted".
  Compiles. `sync`, the toggle and the two screens have no check beyond the compile.
- On the phone: the permission sheet appears at the toggle and not before; denied shows the footer and leaves the
  toggle off; the notification at 7 pm with the phone locked; a date changed to next week turns the toggle off;
  Forget and Reset leave nothing pending; the reminder line in What Maya Remembers; the Safety page's card
  inside the form at 375 pt and its call button.
- Mac (5 Dec): Settings > About > Safety in the web UI (`safety.about`, five points: the Mac has no Report This
  Reply; the same card as a call through `helplineHtml`; screen state `safety`, looked at in screenshots down
  to the first three points, the card below the fold not seen). test_lessons +9, test_screens +2, 3 mutation
  rows KILLED. **No reminder on the Mac**: it is a local web page served by a Python process that runs only
  while the app is open, so nothing can fire the evening before without a background agent (launchd) or the
  system notification centre through a signed app bundle; neither exists, and the note says "Mac later".

## Pace, coach mark C, "Sorry, I missed that", call length (30 Nov - 1 Dec)

All four compiled and covered by model-free checks and mutation rows (all KILLED). **None tried on the phone.**

- Speaking pace (`SpeakingPace` in Recap.swift): the learner's words in the transcript over `spokenSeconds`,
  rounded to 5, "About N words a minute while you were speaking." Nothing under 50 words or 30 s, or outside
  40...220 (a miscount shows nothing). No judgement words. It is the last fallback of `CallRecap.noteLine`
  (note, then the lesson tip, then pace), so the recap gets no extra row. On the phone: check the number against
  a call timed by hand before trusting it.
- Coach mark C (`Coach.Kind.remembers`, moment `.startScreen`): once, from the second call, only when something
  is remembered and the Up next slot is free: a loop round the gear, the sign (gear icon + "What I remember is
  here") in the dock. No arrow: it would cross her face. Opening What Maya Remembers marks it done. Fixture
  `coach-remembers`. On the phone: the loop's fit round the gear at 375 pt.
- "Sorry, I missed that" (`MissedTurn.asks`): a turn with 1 s or more of voice at the learner's level (or Hold
  to Talk) and no words back, either a no-words drop or an empty ended turn. She says one of two fixed lines as
  a ladder line (no bubble, not in the brain, "say that again" still replays her last real line), the silence
  wait starts again. Never twice in a row, at most 3 a call, never without a known level, never for fillers or
  quiet voices. Route `missed` in the practice log, last in "Turns answered by". On the phone: a mumbled turn,
  and a TV on with the learner silent (must not ask).
- Call length (`CallLength`, Settings > Listening > Call Length: Off, 5, 10, 15 minutes; Off by default): in
  free talk, 15 s before the time and once nobody is mid-sentence, she says one fixed goodbye
  (`speakGreeting`, with a wave) and `end()` runs into the recap. Said once a call; talking over it cuts it and
  the call carries on. Waits for a lesson to end; never after a safety reply. A plain setting (`callLength` in
  UserDefaults): Reset clears it, Forget keeps it, nothing new is kept about the learner. On the phone: a
  5-minute chat to the goodbye, and one where the learner talks over it.
- Mac (same days): `recap.pace_line`; mark C in web/coach.js with `practice_log.coach_flags(log, remembered)`
  and a `coach` event after Forget (screen state `start-coach`, seen in screenshots); `missed_turn.py` and
  `call_length.py` wired in `run_duplex`, with Call Length in the web settings (that row not screenshotted: no
  screen state opens Listening). Not tried in a real call.

## Voice warm-up lengths, Smarter's first piece, Apple prewarm (27 Nov; speed_budget.md 3-5, Speed optimisations 3 to 5)

- Voice warm-up (3): `warmUp` on the start screen still runs one line. `CallEngine.warmVoiceLengths` adds, while
  she says a fixed line (the greeting first, once its pieces are made), a dummy piece of each size her replies
  come in (`Persona.voiceWarmUps`: 3, 6, 10 and 14 words, the sizes `Brain.cut` makes), synthesised and thrown
  away, once per loaded voice (`Voice.warmedLengths`). Skipped on a hot phone (thermal state serious, as
  `warmUp`) and with the system voice; it stops when the learner is heard or she starts a reply and carries on at
  her next fixed line. `warmUp`'s other skips (before the first download, no brain yet) can't be true in a call.
  Logs `timing: voice warm-up N s while she speaks (3 words N s, ...; N of 4 lengths done)`. Kokoro's calls
  run one at a time, so a reply's first piece can wait for a dummy still being made.
- Smarter's first piece (4): `Brain.cut(_:first:firstCap:)`, `Brain.firstCap` 10 and `Brain.smarterFirstCap` 6;
  CallEngine gives the Smarter `LlamaBrain` 6. Standard and Basic keep 10; commas (3+ words), sentence ends and
  later pieces (14) are unchanged.
- Apple prewarm (5): `SpeakingBrain.learnerTalking()`, called in `CallEngine.learnerStarted`. `Brain` calls
  `session.prewarm()` (as its init, `restart` and `interrupted` do) after any pending cut of the history, so the
  session asked is the one the next reply uses; a Qwen brain does nothing. The other half of 5 (shorter lesson
  instructions) wasn't asked for and isn't done.
- Checks: check_lessons +10 (floor 32890: a warm-up line per piece size, each one plain piece; the first piece at
  ten words, Smarter's at six, later pieces at fourteen, commas and sentence ends at both caps). Mutations "the
  voice warm-up skips a length", "Smarter's first piece waits for ten words" KILLED. Compiles. The warm-up task
  and the prewarm call have no check of their own beyond the compile.
- Mac (27 Nov): `brain_pick.first_piece_words` gives Qwen3 4B six words and the others ten, used by
  `Brain.stream_sentences`; test_brain_pick +6 (18), mutation "Qwen3 4B's first piece waits for ten words" KILLED.
  Not ported: the voice warm-up (the slow first run per length was measured on Kokoro's CoreML build; nothing
  says MLX Kokoro has it, and it can't be measured here without loading the model) and the prewarm (no Apple
  model on the Mac).
- **Not tried on the phone; nothing here was timed.** To look at: the `voice warm-up` line on a first call after
  install, whether a 6-word first piece sounds choppy on Smarter, and "timing: brain first token" on Standard
  after a long learner turn.

## Recap during the call (26 Nov; speed_budget.md 2, Speed optimisation 2)

- `RecapAhead` (RecapAhead.swift, pure): of the learner's lines so far, the ones a recap looks at
  (`SayBetter.recapLines`: 3+ words, no repeats, the last 12, heard clearly; now the one rule for sayItBetter too)
  that the recap cache doesn't know and no batch has checked are waiting; six waiting make a batch. A batch may
  start when none is running, the phone isn't hot (thermal state serious, as for the warm-up) and she isn't writing
  a reply; a Qwen brain only while the learner talks. A failed batch (nothing back, or an answer that didn't parse)
  keeps nothing and its lines wait again; three in a row and the call stops trying. A batch cut because the turn
  ended keeps nothing and isn't a miss.
- `LessonJudge.reviewAhead` is `review` over one batch with the same second check; `sayItBetter(early:doubted:)`
  takes the call's verdicts: those lines aren't asked again, their fixes go through sift with the rest, in line
  order, "not sure" ones are still left out and counted, and the poorly heard rule runs at the end over all the
  lines, as before. The recap cache is looked up first (a known line is never in a batch) and gets what the recap
  showed, the in-call lines included; cache hits count only the cache's lines. The timing line ends with
  `N checked in the call`.
- CallEngine (**Standard only**): `reviewAhead` runs when she has finished a line and when the learner starts
  talking, for the lines the recap would be about (the running lesson's, or the whole call while it stays free
  talk; a new lesson starts again; a last line she hasn't answered waits, as it may still grow). `respond` cuts a
  batch still running before her reply, so the reply never waits for it. At hang-up the recap waits for the batch
  still running, then asks only the lines left: under six unless batches were cut or failed. Logs
  `timing: recap batch N s for 6 lines during the call (kept | failed | cut short, the turn ended)` and
  `timing: recap waited N s for the batch still running`.
- **Not built for Basic and Smarter**: `LlamaBrain.answer` clears the KV cache, so asking it mid-call drops the
  call's history. Asking without that (decode after the history, roll back with `llama_memory_seq_rm`) can't be
  tried without a model, and a batch of six took 7 s on Smarter on the Mac, longer than many learner turns.
  Those phones run the whole recap at hang-up, as before. The pure rule for them is there and checked.
- **Already there, so not built** (the Speed list said otherwise): the recap uses the call's Qwen brain when it
  has one (Smarter's Qwen3-4B; `finishCall`, `LessonJudge.review`), and `LlamaBrain.answer` already has its own
  greedy sampler (`plainSampler`).
- Checks: check_lessons +94 (floor 32880: what waits, a batch at six, cache lines and repeats never in one, when
  one may start per brain, one at a time, a stray answer ignored, failed and cut batches, a whole call of 0 to 30
  lines leaves under six). check_judge +19 (52): for six stub brains, a call checked in batches gives the same
  pairs, left-out counts, cache verdicts and hits as asking at hang-up, and hang-up asks the two lines left, not
  ten. Mutations, all KILLED: "a recap batch starts before six lines wait", "a Qwen brain checks lines while she
  speaks", "a recap batch starts on a hot phone or over her reply", "a failed recap batch is kept", "a cut recap
  batch counts as a miss", "a recap batch asks a line the cache knows", "recap lines keep repeats", "lines checked
  in the call asked again at hang-up", "fixes from the call never reach the recap", "not sure lines from the call
  not counted", "clean lines from the call not kept". Two rows stale since 16 Nov ("recap conflict shows as
  Better", "recap second check ignored") match the code again and are KILLED. `--quick` 9 killed. Compiles.
- Mac (26 Nov): `recap_ahead.py` (`RecapAhead`, the same rule with the Mac's one brain: only while the learner
  talks; `Runner`: a batch on its own thread through `Brain.side` at the recap's temperature, so the call's cache
  is untouched and her reply runs in between, cut at `end_turn`, joined at hang-up), `corrections.recap_lines`,
  `review_ahead`, `say_it_better(early=, doubted=)`; app.py makes the runner and run_duplex kicks it in
  `learner_started`. `scripts/test_recap_ahead.py` (501 asserts, the same cases plus the runner with stand-in
  brains); 14 mutation rows KILLED, "recap cache lines still asked" updated to the new line and KILLED, `--quick` 9
  killed. The Mac's get_feedback call after the recap is unchanged,
  so its after-call wait shrinks by the recap's part only. One Mac row was already stale: "review
  never passes the global-calls lesson" (its text is in corrections.py twice since the cache port); fixed 7 Dec.
- **Not tried on the phone, not run with a real model, not run in a Mac call.** With a real model a line's verdict
  can differ from the after-call one, because its batch holds other lines; the stub brains answer line by line.
  To look at on the phone: the `recap batch` timings, whether a batch slows her reply or the hints (both use
  Apple's model), and how often batches are cut.

## Safety leftovers: reviewer note, FAQ, Canada and Australia (24 Nov; safety_policy_offline.md 3, 4)

- `Helpline.for(region:)` has CA (9-8-8, dials 988) and AU (Lifeline 13 11 14, dials 131114). Both numbers are the
  note's, and were read on 988.ca and lifeline.org.au before adding (call and text 9-8-8, 24/7; 13 11 14, 24/7).
  Their `emergency` is nil, so the card says "your local emergency number": the note gives no emergency number
  for either. check_lessons +3 (floor 32786). Mac: the same two rows in `safety.HELPLINES`, test_lessons +3
  (floor 27863; runs give 27886).
- **Left out: AASRA.** The note has two conflicting numbers and says to call both first; nobody has, so India
  stays Tele-MANAS only.
- The card's "Free, any time of day." under every number: 24/7 is on both official pages; lifeline.org.au
  doesn't say the call is free. Since 7 Dec Canada and Australia read "Any time of day.".
- Site FAQ: "What if I say something worrying to her?" after "Is my voice uploaded?", the note's text, linking to
  /privacy#safety; the FAQPage JSON-LD has the same entry (checked: the JSON parses and its questions match the
  FAQ's, in order). Not looked at in a browser, not deployed.
- docs/testflight.md: the reviewer note has a "Crisis handling" paragraph (fixed line, region helpline card, never
  contacts anyone, nothing kept, violent role-play refused, a line to try). README lists the six regions.
- The last two of the 5 Oct list ("Report" menu label, Settings > About > Safety) were done 4 Dec, above. Not tried on the phone.

## Interruption rules on the Mac: already there, now shown to fail (24 Nov; interruption_audit.md)

- The "In progress" entry said the Mac had no backchannel list or stop phrases. It has had both since 30 Sep (Mac
  f8e7866): `turn_gate.BACKCHANNEL_WORDS`, `without_backchannels`, `is_backchannel` and `STOP_PHRASES` /
  `has_stop_phrase` are the iOS lists and functions word for word, used in `_candidate`, and a turn of only
  backchannels after cutting her off isn't answered. Truncation is unchanged. Nothing was rebuilt; the entry
  below is corrected.
- Mac `scripts/mutation_check.py`, four new rows, all KILLED by test_turn_gate: "is_backchannel always false",
  "backchannels count as fresh words", "has_stop_phrase always false", "her own stop word echoed back stops
  her". The last one SURVIVED at first (the echo test hid it), so test_turn_gate has one new assert on
  `has_stop_phrase` itself (703). `--quick` still 9 killed.
- iOS had no such rows for the backchannel and stop-phrase functions; added 7 Dec. Not run in a Mac call.

## Learner pacing on the Mac: already there, now shown to fail (23 Nov; learner_pacing.md)

- The "In progress" entry said learner pacing was not ported to the Mac. It was, on 30 Sep (Mac 203b64a): `pacing.py`
  is TurnPacing.swift line for line (same waits, word sets, tail rules, steps), `turn_gate.py` asks it at every quiet
  chunk and drops filler-only turns, and the web Settings sheet has "Give Me More Time" (`--more-time` in the
  terminal). Nothing was rebuilt; the entry below is corrected.
- What was missing was proof its asserts can fail. Mac `scripts/mutation_check.py` has five new rows, all KILLED by
  test_turn_gate (702 asserts): "pacing.tail always complete", "an open ending waits no longer", "TurnPacing ignores
  the setting", "a filler-only turn is answered", "a held filler-only turn is answered". `--quick` still 9 killed.
- Not added: a row for the lone-filler test in the one-word-answer rule. No sequence reaches it (speech that carries
  on after her line is taken as an answer first, and a filler-only turn is dropped at its end), so no assert can
  kill it. iOS had no such rows for TurnPacing beyond "resumes never true"; added 7 Dec, with a row for
  that test: on iOS a word arriving in the quiet chunk after her line reaches it.
- Model-free only: not run in a Mac call, and the iOS side is still not tried on the phone.

## Known-good tags and trace bisect (19 Nov; known_good_references_for_agents.md R5)

- `scripts/tag_good.sh [--yes] [--push] [--date YYYY-MM-DD] [--note TEXT] [commit]`: after the owner confirms a phone
  build is good, an annotated tag `good-<date>` on its commit (default HEAD; a capture's build.txt names it). Asks
  first unless --yes; never moves an existing tag (the same commit again is fine); local only unless --push, which
  pushes that one tag. **No real tag exists yet**: the owner makes the first one.
- `scripts/bisect_traces.sh [--good TAG] [dir ...]`: `git bisect run` of scripts/check_traces.sh (on the dirs given,
  e.g. a captured bad call, else tests/traces) between the latest good-* tag on HEAD's history (by the date in its
  name) and HEAD, then `git bisect reset`. A commit whose check can't judge it (exit 2, 3, 77, or no check_traces.sh)
  is skipped (125), never blamed; HEAD passing or unjudgeable stops before bisecting; a dirty tree is refused.
- `scripts/check_good_tags.py` (21 checks, a temporary repo with a fake check_traces.sh and a bare remote, never this
  repo): asks, annotated, date name, note, not moved, no push without --push, --push pushes one tag, first bad commit
  found from the newest tag, STALE commits skipped not blamed, repo back on its branch with the bisect reset,
  nothing to bisect, dirty tree, missing folder. Mutations "bisect_traces blames a commit it can't judge", "tag_good
  pushes without --push", "tag_good moves an existing tag" KILLED.
- Docs (20 Nov): README "Checks" lists check_traces and check_good_tags and says how to use the two scripts; a
  CLAUDE.md rule says only the owner tags, after trying the build on the phone.

## Lesson question banks: "ask next" and bank keywords (18 Nov; ai_once_replay_as_code.md R2 leftovers)

- `Lesson.askNext(asked:met:)`: in a lesson with a bank, the brain's note is "For reference, ask next: <question>"
  for the first bank question she hasn't asked (ChatVariety.asked, sameQuestion), one for an unmet goal first; nil
  when all are asked. CallEngine uses it after the ladder note and the goal steer, before Variety's note.
- `Lesson.bankGoals`: each goal's keywords plus its bank questions' keywords (no duplicates); CallEngine.steer ticks
  goals by these, so an answer to a bank question ticks without the model's goal check.
- No bank (every bundled lesson today): `bankGoals == goals` and `askNext` is nil, so nothing changes; asserted for
  every lesson. check_lessons +21 (floor 32783) on the made-up bank (a bank keyword ticks its goal, joins once, other goals stay;
  asked, open-goal-first and all-asked notes; a plain one-sentence note). Mutations "bank keywords never join the
  goals", "askNext ignores what she asked" KILLED. Compiled; not tried on the phone (no bank to try).
- Mac (19 Nov): `lesson.bank_goals` and `lesson.ask_next` (her questions from the assistant messages, as lessons
  have no ChatVariety there); partner.py's steer_for ticks by bank_goals and the note goes after the steer. Same
  asserts in test_lessons (floor 27860; runs give 27883); mutations "bank keywords never join the goals",
  "ask_next ignores what she asked" KILLED.

## Recap verdict cache (16 Nov; ai_once_replay_as_code.md R4)

- `RecapCache` (RecapCache.swift, pure; `RecapCacheStore` saves Application Support/recap_cache.json): key =
  SHA-256 of the normalised line (lowercase, straight apostrophes, single spaces, no . , ! at the ends; a ? stays)
  + rules version + brain version + scene (lesson id, "" for free talk). Value: clean, or the whole-line fix,
  kept only when sift kept it and the recap was still on screen. Exact keys only: no embedding or fuzzy match.
  Rules version: SHA-256 of every `SayBetter.ruleTexts` / `globalRuleTexts` pattern and template, the word forms
  keepsMeaning reads (`meaningForms`) and `RecapCache.edition` (bump it for a code change in ruleFix, keepsMeaning,
  sift or review). Brain version: the brain word, its model (iOS version for Apple's, the pinned GGUF URL), whether
  the second check runs, the recap instructions, verify prompt, example and grammar flag. A different rules or
  brain version drops every entry (`use`); entries under an old stamp never answer. Cap 500, oldest out.
- `LessonJudge.sayItBetter(known:)`: known lines skip the model (a batch of only known lines asks nothing); a known
  fix goes through sift with the rest, in line order. It returns `checked` (clean lines the model answered with no
  model or parse failure in that recap, no fix and no doubt; fixes sift kept) and `hits`. CallEngine looks the
  lines up before the recap and keeps `checked` once the pairs are on the recap screen; hits go into that call's
  practice log record as `routes.recapCached` (`PracticeLogStore.addRecapHits`, by the record's date) and Copy My
  Practice Stats adds "recap lines already checked N".
- Checks: check_lessons 33 (keys, normalising, no fuzzy or cross-scene or cross-brain hit, every version input,
  stale keys dropped on a rules or brain change, cap, no line text in the file, store round trip and reset, route
  key and summary, hits added to the right record; floor 32757, two runs gave 32757), check_judge 5 (known lines
  not asked, same pairs from the cache, a known non-fix dropped by sift, nothing clean from a dead brain).
  Mutations "recap cache keeps stale keys", "recap cache hits across brains", "recap cache answers under an old
  stamp", "recap cache lines still asked", "a failed recap kept as clean", "recap cache hits not logged" KILLED.
  Compiled; not tried on the phone.
- Forget and What Maya Remembers (17 Nov): `Remembered.forgetFiles` has recap_cache.json (Forget, and Reset's
  Application Support sweep, delete it; CallEngine resets the store); the line "Recap: N lines already checked, so
  they aren't checked again." (kind `recapChecked`, a count only, like the practice log line) and its Remove clears
  it. site/privacy.html (a bullet under "Kept on your iPhone", the Forget and Reset paragraph, last updated 17 Nov)
  and the index page's "Stays on your phone" list name it. check_lessons +5 (floor 32762); mutation "Forget keeps
  the recap cache" KILLED.
- Mac (17-18 Nov): `recap_cache.py` (memory/recap_cache.json; the same key, stamp, cap and normalising; rules version
  over `corrections.RULES` / `GLOBAL_RULES` / `RELATED` and `EDITION`; brain version = MODELS key, pinned commit,
  `system_prompt()`), `corrections.say_it_better(known=)` with `.checked` and `.hits` (`model_failures` now counts
  empty answers), app.py looks the lines up before the recap and keeps `checked` after `call_ended` is sent,
  `practice_log.add_recap_hits` / `RECAP_CACHED`, the What Maya Remembers count line and its Remove (Forget already
  deletes memory/), README table. test_lessons (floor 27840; runs give 27854-27857), test_forget (48); mutations
  "recap cache keeps stale keys", "... hits across brains", "... answers under an old stamp", "... lines still
  asked", "a failed recap kept as clean", "recap cache hits not logged", "the recap line never removes the
  cache" KILLED.

## Qwen recap grammar, behind a flag (13 Nov; small_model_code_does_the_work.md 2.2)

- `LessonJudge.recapGrammar(n)` is a GBNF grammar for a Qwen recap answer: exactly "1. " to "n. " in order,
  each OK or one line (first character not a space, at most 200, `{0,199}` repetition, no optional chains),
  each ending in a newline, nothing else (no thinking, bullets or notes). `LlamaBrain.answer(... grammar:)`
  runs a sampler chain of `llama_sampler_init_grammar` (vendored llama.h) then greedy; a grammar that doesn't
  parse gives nil (counted as a model failure). **Off by default**: `LessonJudge.useGrammar` is on only with
  SAYBOL_RECAP_GRAMMAR=1 (harnesses) or the `-saybolRecapGrammar` launch argument; Apple keeps guided
  generation.
- Compared on the parse-failure counter, no model: judge_check (13 new checks): the grammar text for 3 lines;
  `fitsRecapGrammar` (the same language in code) allows only answers that parse in full and refuses a missing
  number, a thinking line, a blank body, wrong order, no final newline and bullets; every numbered answer in
  the hand-made sample recording fits as it is; a stub brain that leaves the last number out gives parse
  failures > 0 free and 0 with the grammar. check_corrections_stub: stub:short on sentences and fresh with
  SAYBOL_RECAP_GRAMMAR=1 shows "answers that didn't parse | 0" (36 expectations). The stub only emulates the
  grammar's shape (a missing line comes back as OK); llama.cpp has not parsed this grammar yet. Mutations
  "recap grammar never passed to the brain", "fitsRecapGrammar allows a missing line" KILLED.
- Next, on a Mac with room, one model at a time: `SAYBOL_RECAP_GRAMMAR=1 scripts/eval_all.sh --quick` against
  a run without it for Basic and Smarter (parse failures, brain-only recall, false corrections, recap time
  at 12 lines), and switch it on only if parse failures fall with recall holding.
- Mac: a note only (corrections.py, above parse_failures): mlx-lm has logits processors but no grammar
  sampler, and Outlines would be a new dependency, so the numbered parser stays until the Mac counter shows
  losses.

## Lesson question banks: tooling, no content (11-12 Nov; ai_once_replay_as_code.md R2)

- lessons.json schema 2: each lesson may have `questions`, each {question, simpler, hints: [2], goal, keywords
  (the goals' format)} (`Lesson.BankQuestion`). The loader takes schema 1 or 2 (3+ refused as before) and drops
  a schema 1 file's banks; the bundled file is still schema 1 with **no questions**: the owner writes or
  approves them. `Lesson.bankProblems()` (pure) lists what's wrong: not a question, simpler not shorter, not 2
  hints, a hint over 10 words or not first person, quotes or brackets, a repeat (ChatVariety.sameQuestion),
  an unknown goal, keywords that match neither hint; check_lessons requires it empty for every bundled
  lesson and Brain.unsafe false on every line (Lesson.swift stays free of Brain.swift: check_variety builds
  without it; 482a413 alone fails check_variety, fixed in 60f5003). 34 asserts on a made-up bank built in the
  check (never shipped); mutations "a schema 1 file keeps its banks", "bankProblems passes any hint",
  "bankQuestion never matches" KILLED.
- Runtime, only when the lesson has a bank: her line asking a bank question (`Lesson.bankQuestion`, any of its
  questions sameQuestion as one) shows the two authored hints (answer, detail) plus the canned ask-back and
  skips the model's hint call (`Hints.authored`, HintEngine.prepare `authored:`); "I don't understand" after it
  speaks the authored simpler line, one step slower, without the brain (route control, kind notUnderstood).
  No bank: nothing changes. 3 hints_check cases; mutations "bank hints ignored", "bank question still asks
  the model for hints" KILLED. Compiled; not tried on the phone (no bank to try). The "ask next" note and bank
  keywords followed on 18 Nov.
- Drafting (12 Nov): `scripts/make_bank.py <lesson id> [--count N] [--brain basic|smarter] [--answer FILE]
  [--template]` asks Smarter (default) for N questions in the lesson's role in a block format (Q / Simpler /
  Hint / Hint / Goal / Keywords) through `scripts/make_bank_ask.swift` (LlamaBrain.answer, GGUF from
  SAYBOL_GGUF_DIR or ~/laya_models), or reads a saved answer, and prints the drafts as `questions` JSON with
  `Lesson.bankProblems` + Brain.unsafe beside each (`scripts/make_bank.swift`). No brain or --template: an
  empty template per goal. It never writes lessons.json (CLAUDE.md rule). `scripts/check_make_bank.py` (17
  checks, no model: template, a made-up saved answer with a good, a long-hint and an unknown-goal draft,
  exit codes, lessons.json untouched); mutation "make_bank skips the app's checks" KILLED. **Never run on a
  model** (no model may be loaded here): next, the owner runs it per lesson, edits, and pastes approved
  questions in (schema 2), then a coach + repetition run on two lessons before and after.
- Mac (12 Nov): `lesson.load` takes schema 2 and drops a schema 1 file's banks; `lesson.bank_question`,
  `lesson.bank_problems`, `hints.authored` and HintEngine.prepare(`authored=`) (returns no generation, so
  prepare_hints skips the model's hints); "I don't understand" after a bank question says its simpler line
  (respond(lines=...), slower). test_lessons (same made-up bank, floor 27800; runs give 27817-27821) and
  test_hints (64); mutations "a schema 1 file keeps its banks", "bank_problems passes any hint", "bank hints
  ignored" KILLED. make_bank isn't ported: banks are written once in the iOS lessons.json and copied (the two
  files are the same today).

## Prompt-only rules moved into code (9-10 Nov; small_model_code_does_the_work.md 2.3)

- Breaks shown first: `tests/coach/breaks.tsv` holds 21 hand-written replies (no model run): 3 long ones (4-5
  sentences, or one 60-word run-on), 4 mid-call corrections, 4 made-up lives (hometown, brothers, a dog,
  "my parents") and 10 look-alikes that must stay (advice like "You should say hi to her", "I'm an AI, so
  nowhere really", the learner's mom). tests/coach/main.swift has 7 new prompts that draw them from a real
  brain (long, fix, persona; inserted before the held-out four, so HELDOUT is unchanged; the coach row count
  goes from 22 to 29 per sample). summary.py prints "coach rule breaks: long replies, mid-call corrections,
  made-up facts" per brain on the raw replies (before CallEngine's gates); check_summary asserts the fixture
  scores 3/4/4 and the look-alikes 0; mutation "summary counts no mid-call correction" KILLED. **No model run
  yet**: the next eval_all gives the first real counts.
- B1/B2 and an unset level: `LongCap` (LevelGate.swift) keeps at most 3 sentences and 40 words, her question
  in the last place over a held statement, the first sentence streaming (stops at a piece boundary at 40
  words). A1/A2 keep ReplyCap. CallEngine runs both through `ReplyChain` (filters in order, a cut rolls the
  brain back to what was said, as before). 25 asserts in check_lessons (the fixture's long rows cut, every
  look-alike untouched, fed in Brain.cut pieces); mutations "LongCap a no-op", "LongCap ignores the word
  budget" KILLED. Compiled; not yet heard on the phone.
- Free talk only (lessons keep their role-play), before the length cap: `SentenceGate` (LevelGate.swift) leaves
  out each sentence that breaks a rule (the first sentence streams and stops at the piece where the break
  shows, so words before it in that sentence are already said; later sentences are held until they end), and
  says a fixed line if nothing is left. Two detectors in Persona.swift, the same regexes as summary.py:
  - `Persona.corrects(sentence, learner:)`: a grammar word alone ("small correction", "the past tense of buy
    is", "the right word is", "instead of X, say Y"); a "you could say" / "it's better to say" phrase only with
    "instead" right after it or two of the learner's content words, so "You should say hi to her from me" and
    "You could say you need one more day" stay. Fallback "I see. Tell me more?".
  - `Persona.inventsLife(sentence)`: "my mom / brother / family / hometown", "I grew up / was born / live in",
    "I'm from", "when I was little", "I have two brothers / a dog", unless the sentence denies it (AI, not,
    don't, nowhere, "I live in your phone"). Fallback "I'm an AI, so I don't have a hometown or a family. Tell
    me about yours?".
  Precise on the fixture (every fix/persona row cut, every look-alike untouched) and on 19 more look-alike
  asserts, so both shipped. Known misses: a correction phrased without these words ("went, not goed" alone),
  and a quoted learner line with "my kids" in it would be dropped. 73 asserts with the cap's in check_lessons;
  mutations "Persona.corrects never true", "corrects ignores the learner's words", "SentenceGate says a later
  breaking sentence", "Persona.inventsLife never true", "inventsLife ignores a denial" KILLED.
- Mac (10 Nov): `reply_cap.LongCap`, `SentenceGate`, `Chain` and `for_reply(level, learner, free_talk)`;
  detectors `coach.corrects` / `coach.invents_life`; partner.py's Responder gets the chain (the timing log's
  reply_capped and the history roll-back as before). test_lessons replays the same breaks.tsv (copied as it
  is, fed in stream_sentences' pieces); its floor is now 27740 (runs give 27754-27756). Four mutation rows KILLED.
- Next: run eval_all (quick) on a Mac with room for the first real counts of long replies, corrections and
  made-up facts per brain, and look at the gates' cuts in a captured call (`brain: reply cut in code`).

## Turn trace replay (30-31 Oct; known_good_references_for_agents.md R2)

- Debug builds write `Application Support/traces/<time>.jsonl` per call (TurnTrace.swift, from CallEngine.listen;
  `trace: <file>` in the console): a header (format 1, the vocabulary's hash, level, hold) and one line per
  256 ms chunk with TurnGate's inputs (prob, dB, her voice, thinking, the recogniser's words, how its text ends,
  her recent words, hold button, level, base pacing step), Smart Turn's answer when asked and the action.
  Numbers only: the ~110 small words the gate reads are fixed negative codes (`TurnTrace.vocabulary`, append
  only), every other word a per-call number, so echo tests replay with no text kept. Release has none of it.
- `scripts/check_traces.sh [dir ...]` replays every trace in tests/traces/ (or the folders given, each with an
  expected.json) through today's TurnGate and TurnPacing, with CallEngine's rules around them (words hidden while
  idle, her words only in a candidate, `TurnPacing.resumes` joining a resumed answer) and diffs turn starts,
  ends and drops; it also counts recorded decisions that changed. Exits 0 / 1 differs / 2 bad input / 3 STALE
  (another vocabulary) / 77 no trace with expectations, and refuses a gate word missing from the vocabulary.
- Three hand-made traces (tests/traces/make_traces.py; made-up numbers, no real call), expected.json by hand:
  missed-first-words (an answer in her echo window, every word hers: one turn from the first chunk after the
  window), answer-split ("I'm Hersh." / "A software engineer." 1.28 s later while she thinks: one turn, then a
  1.25 s wait) and soft-voice (level -48 dB, a TV 16-18 dB under: nothing; the soft answer one turn). Mutations
  "TurnPacing.resumes never true" and "an answer in her echo window waits for fresh words" KILLED.
- Mac (31 Oct): `turn_trace.py`, the same format from `run_duplex` with `SAYBOL_TRACE=1` into logs/traces/, and
  `scripts/test_traces.py` replaying the same three files (copied as they are) through turn_gate.py and pacing.py:
  all three as expected, so both ports agree on them. Its writer is checked too (off by default, numbers only,
  words round-trip); the same two mutation rows KILLED. Its `scripts/capture_call.sh` (4 Nov) copies the traces
  written since the call's log started (logs/traces/, SAYBOL_TRACE=1 only) into the call's `traces/`;
  test_call_summary checks an older trace is left behind; mutation "capture_call copies no turn trace" KILLED.
- `scripts/capture_call.sh` (2 Nov) also copies each trace the console names (`trace: <file>`) from the app's
  container into the call's `traces/` (Release builds print none, which is fine; a named trace it can't copy
  is exit 1). Checked in check_call_summary against the fake devicectl (a hand-made 4-line trace in
  tests/calls/good, and `FAKE_PHONE=notrace`); mutation "capture_call copies no turn trace" KILLED.
- **No real trace yet.** Next: a Debug call on the phone (and one on the Mac) captured with capture_call.sh,
  an expected.json written by hand in its `traces/`, then `scripts/check_traces.sh <folder>/traces`; the iOS
  writer itself has no automated check (it writes into the app's container), only the compile.

## Rule mining for the recap (29 Oct; ai_once_replay_as_code.md R3)

- `scripts/mine_rules.py <recording> <recording> [--brain basic|smarter|apple] [--json]` (dev only): reads each
  recorded answer the app's way (`SayBetter.numbered` / `listed` through scripts/mine_rules.swift, built in
  $TMPDIR), splits every fix into word edits, keeps an edit when two sources made it on the same line and their
  fix passes keepsMeaning, counts edits today's `ruleFix` makes as covered, and prints the most frequent rest
  with examples. `--brain` records a model now over `generated()` (248 template lines with one common mistake each:
  regular pasts of irregular verbs, missing -s, since + duration, plural after a number, "don't" for "doesn't",
  "am agree"; never a fresh.json or spoken.json line); SKIP 77 with no GGUF. fresh.json and spoken.json are
  refused as input, and their lines (e.g. sample_spoken.json's) are left out of any recording.
- `scripts/check_mine_rules.py` (29 checks) on two hand-made recordings in tests/mine_rules/ (a Qwen-style text
  one and an Apple-style lines one); mutation "mine_rules mines one source's edits" KILLED.
- **Not run on a model**: there are no real recordings yet and no second brain (R4 next step). Found on the
  fixture: keepsMeaning rejected "I am working here since two years." -> "I have been working here for two
  years." (since dropped, for only added as a grammar word). Fixed 4 Nov: a dropped word may come back as a
  grammar word through an `otherForms` pair (since/for), never by spelling, so here -> there and since -> from
  stay rejected (4 asserts in check_lessons; mutation "keepsMeaning rejects since -> for" KILLED; stub check 34
  expectations and the sample replay unchanged). Mac: the same in `keeps_meaning` (`OTHER_FORMS`), same asserts
  and mutation row KILLED. mine_rules itself isn't ported (the Mac's rules are mirrored from iOS by hand).

## keepsMeaning keeps buyed -> bought (29 Oct; the loss found on 26 Oct)

- `SayBetter.related` now reads a regular past of an irregular verb as that verb (`wrongPast`: "buyed", "sleeped",
  "goed", "maked", "runned"; base forms only, from the new `verbForms` list), so the brain's "bought" / "slept"
  pass. Rejected look-alikes: buyed -> brought, sleeped -> slipped, seed -> saw. 7 new asserts in check_lessons;
  the replay of the sample recording now shows "I sleeped ... -> I slept ..." (new check_corrections_stub
  expectation, 34; recall still 2/5, sift keeps three pairs); mutation "keepsMeaning rejects buyed -> bought"
  KILLED. Mac: `corrections.wrong_past` and `VERB_FORMS`, the same 7 asserts in test_lessons, mutation KILLED;
  test_lessons' floor lowered to 27286 (its count varies 27289-27292 between runs, and a fresh clone fell under
  the first floor).

## Fixture screenshots (28 Oct; known_good_references_for_agents.md R3)

- iPhone: `scripts/screens.sh [--no-build] [name ...]` checks the phone is there and unlocked (lockState, 20 s
  limit: exit 3 absent, 4 locked, never a hang), builds and installs Debug, then per fixture (names read from
  Fixture.swift) launches `-saybolFixture <name>`, waits 8 s (SCREENS_WAIT) and saves `devicectl device capture
  screenshot` (Xcode 27.2) as design/screens/<name>.png. Dark only: the app forces dark, so there is no light
  picture to take. `scripts/check_screens.py` (21 checks, no phone) runs it against tests/calls/fake_devicectl.sh
  (now also fakes install and screenshot): one PNG per fixture, named screens only, exits 2/3/4, nothing saved
  when the phone is absent or locked. Mutation "screens.sh carries on with a locked phone" KILLED.
- **Not run on the phone** (it was unavailable on 28 Oct) and no picture is committed: the owner runs it,
  looks, and commits the ones he approves (strings checked at 375 pt still needs the iOS 26 simulator).
- Mac: `scripts/screens.mjs` (puppeteer-core, as check_gaze.mjs) serves web/ and plays a fake app.py on :8766
  from `scripts/screen_events.py` (made-up hello, call, hints, coach mark A and a lesson recap built by the real
  recap/hints code; no models, the learner's files never read): start, start-returning, call, call-hints, coach,
  recap at 1280x800 and 480x700, plus this repo's site/ pages at 375 and 393 px, light and dark (both UIs are
  dark only today, so the pairs match), avatar stopped on one frame, requests off the Mac blocked. 44 pictures in
  ~4 min into its git-ignored design/screens/. `test_screens.py` (73 asserts: --help, every event is a case in
  app.js, each state's shape); mutation "screen events leave out the recap" KILLED.

## Test screens: `-saybolFixture <name>` (27 Oct; known_good_references_for_agents.md R3)

- Debug builds only (Fixture.swift and every hook are inside `#if DEBUG`; a Release build has none of it). Launch
  with `xcrun devicectl device process launch --terminate-existing --device <id> com.thisisharsh7.saybol
  -saybolFixture <name>` (or the scheme's arguments in Xcode). The app opens the screen with made-up data and
  the avatar stops drawing 2.5 s after she is on screen (`avatar.freeze()`, no gestures).
- Names:
  - `start`: first visit, nothing kept.
  - `start-returning`: a returning learner (Asha, job interview in 9 days, two lessons done) with the Up next card.
  - `recap-lesson`: Tell me about yourself done, two pairs, the rewrite card, next lesson HR round.
  - `recap-free`: free talk with two pairs. `recap-empty`: free talk, nothing to fix, a clear line quoted.
  - `coach-hint`: in a call (no audio, mic or brain: `CallEngine.fixtureCall`), coach mark A round Hint.
  - `coach-mic`: in a call while she talks, coach mark B round the mic.
  - `coach-remembers`: the start screen with coach mark C round the gear (added 30 Nov).
  - `remembered`: Settings open on What Maya Remembers with every line. `remembered-empty`: the same, nothing kept.
- The learner's data is never read or written: `ProgressStore.shared` and `PracticeLogStore.shared` are made-up and
  in memory only (no file), and the learner's UserDefaults (character, coach marks seen, accent, voice level,
  greeting, tips) get a volatile argument-domain layer. Downloads and Apple Intelligence stay real. An unknown name
  logs `fixture: no <name>; one of ...` and opens the app as normal.
- **Compiled (Debug and Release), not yet opened on the phone.** Screenshots: see Fixture screenshots above.

## Recorded recap answers and their replay (26 Oct; known_good_references_for_agents.md R4)

- Format: `tests/corrections/recorded/<brain>.json` (format 1): brain, path (`text`: a Qwen brain's numbered
  answer; `lines`: Apple's guided list), and per labelled set the date, commit, `prompt_hash` (the recap prompts
  for the set's scenes: `LessonJudge.instructions`, `system`, the worked example, the upgrade prompt),
  `rules_hash` (the code rules' fix of every line and the canaries, i.e. what the model is shown) and every
  question with the raw answer (numbered lists, upgrade answers, canaries).
- Recorder: `scripts/record_recap.sh <apple|basic|smarter> [set ...]` runs the corrections harness with `--record`
  on the model (LessonJudge's `heard` hook sees each raw answer). **Nothing real is recorded yet**; run it one
  model at a time on a Mac with room. The second check (Apple's verifier) isn't recorded.
- Replay: `main <set> replay:<file>` in the corrections harness (LessonJudge's `replay` hook answers instead of
  the model; no second check), or `scripts/record_recap.sh --replay <brain> [set ...]`. It prints STALE and exits
  3, never PASS, when either hash differs or the run asks a question the recording lacks.
- Fixture: `tests/corrections/recorded/sample.json`, hand-made (no model) for two small sets beside it
  (sample_spoken.json: 10 lines from spoken.json as one free-talk call; sample_upgrade.json: 2 answers). It covers
  a ruled line changed further (not sure 1), a misheard line fixed (garbled, left out), fixes keepsMeaning
  rejects (buyed -> bought, sleeped -> slept: real losses, the label's fix never shows), an article added to a
  fine line (ranked last of four, not shown) and a rewrite with new facts (dropped). 8 expectations in
  check_corrections_stub (33 now: the sample's numbers, STALE for a changed prompt hash, rules hash and a missing
  question); mutations "replay passes a stale recording", "replay passes a question it has no answer for", "recap
  rank keeps the model's order" KILLED.
- Mac (26 Oct): `scripts/replay_recap.py` (same format; replay through `say_it_better` / `upgrade`, or `--record
  <model>` with an MLX brain) and `scripts/test_replay.py` (11 asserts) on its own hand-made sample (the same
  sets plus one line a Mac rule fixes; the Mac's questions and hashes differ from iOS). The same 3 mutation rows
  KILLED. The Mac has no labelled sets of its own: record against the iOS ones.
- Next: record Smarter and Basic on all five sets on a Mac with the GGUFs, read the files, commit; then Apple on
  the phone-class Mac. A recap change is then judged on the replay's numbers before a model run.

## Saved eval numbers (25 Oct; known_good_references_for_agents.md R4)

- `tests/eval/baseline/<brain>.txt` holds the last trusted run recorded here, numbers only, with its date,
  commit and mode: Apple and Basic from the 6 Oct quick eval (c74186e; Basic without repetition numbers, that
  run was cut at 20 of 36 turns), Smarter from the 3 Oct quick eval (0a9a631). The 8 Oct Apple run isn't used
  (coach lost, repetition incomplete). Change a file only after a run the owner trusts.
- `tests/eval/summary.py --against DIR` (eval_all.sh passes tests/eval/baseline) prints, after the table, each
  number the baseline has next to this run's, with the change and better / worse (recall higher is better,
  the rest lower; a share against a percent or a set that changed size is compared in percent points). The
  deltas never change the exit code; a number missing on either side is left out.
- 11 new checks in tests/eval/check_summary.py on a made-up baseline (worse, better, same, percent against
  share, changed set size, no baseline, no flag); mutation "baseline deltas better and worse swapped" KILLED.
- Mac: nothing to port; the Mac app has no model eval, so this file has no Mac numbers to save.
- **Not run with a model** (only fixtures). Next: the first `eval_all.sh --quick` on a Mac with room prints its
  deltas; the spoken set and brain-only recall have no baseline yet (no model run on them is recorded).

## Apple's recap by guided generation (24 Oct; small_model_code_does_the_work.md 2.1)

- The Standard brain's recap answer (`LessonJudge.askApple`) is guided generation, not parsed text: a
  `DynamicGenerationSchema` `RecapLines { lines: [String] }` with exactly as many lines as were sent (1-6 per
  batch, `lineSchema`), each copied or fixed; the worked example is seeded as a structured answer.
  `SayBetter.listed` turns it into pairs (nil on a wrong count). No "OK" or markdown leaks into a line and no
  number goes missing. Every code filter after it is unchanged (agreement, keepsMeaning, sift). Qwen (Smarter,
  Basic) keeps the numbered text path (`SayBetter.numbered`).
- `LessonJudge.parseFailures` beside `modelFailures` (numbers only): an answer that came back without a line for
  every line asked (Qwen: a number missing, `SayBetter.answered`; Apple: an unreadable list or a wrong count),
  logged `recap: an answer didn't parse (k of n lines)`; tests/corrections prints "answers that didn't parse".
  3 asserts in check_lessons (`listed`), 2 stub expectations (stub:short leaves the last line out of every
  answer: 18 on sentences; unchanged: 0); mutation "recap parse failures not counted" KILLED.
- Mac (24 Oct): `corrections.parse_failures` in `review` (the Mac's recap parses the brain's numbered text), 2
  asserts in test_lessons, the same mutation row KILLED. No guided output on the Mac: Outlines would be a new
  dependency, and the note says keep the parser until the counter shows losses.
- **Compiled only, not run with Apple's model.** Next: `eval_all.sh` corrections main/held-out/fresh/spoken on
  Apple before -> after (brain-only recall and false corrections must not drop; Tam et al. says they shouldn't
  for this kind of task, but measure), and try one recap on the phone. Then read parseFailures from Smarter runs
  to decide on the GBNF grammar (2.2).

## "Not sure" in the recap (22-23 Oct; small_model_code_does_the_work.md 3.1)

- `SayBetter.agreement(said:ruled:model:)` (Lesson.swift, pure) tags each recap line's fix: `rule` (the model
  gave no line back, or its edit of the ruled line fails keepsMeaning), `both` (it copied the ruled line or
  answered OK; `SayBetter.answered` reads which numbers came back), `model` (no rule fired), `conflict` (it
  changed a ruled line further and the edit keeps the meaning, or its edit of a line no rule fixed fails
  keepsMeaning). `LessonJudge.review` logs `recap: sources rule N, both N, model N, conflict N, not sure N`.
- Not sure means left out: a conflict, and a model-only fix the second check doesn't confirm. The second check
  (`LessonJudge.verifier`, wherever Apple's model runs, so every Smarter phone too) is a `@Generable FixVerdict`
  (wrong / fine / unsure) in its own session at temperature 0; only "wrong" confirms. Basic-only phones have no
  second check and keep model-only fixes as before (logged "(no second check)"). The count goes to
  `CallRecap.unsure` and into the existing left-out line ("There were 2 lines I wasn't sure about, so I left
  them out."; one sentence with the misheard count). No new card; like the misheard count, it shows only when
  there are no pairs.
- Checks: 18 asserts in check_lessons (sources, answered, the left-out line), 4 in check_judge (unconfirmed,
  confirmed, no second check, conflict), 2 stub expectations (overcorrect: "rule fixes the model changed
  (shown) | 0", "lines left out as not sure" above 0; the harness prints both rows). Mutations "recap conflict
  counts as agreement", "recap conflict shows as Better", "recap second check ignored" KILLED.
- Stub numbers (no model), overcorrect brain before -> after: error recall sentences 39/50 -> 0/50 (49 not
  sure), held-out 12/17 -> 0/17, fresh 12/23 -> 0/23: every ruled line it changed further is now left out.
  False corrections unchanged (46/49, 17/19, 24/24: model-only, and the stub harness has no second check);
  spoken 4 -> 5/18 (a slot of the 3 freed). The unchanged, lazy and invent brains score as before.
- Mac (23 Oct): `corrections.agreement` / `answered`; `review` leaves conflicts out and counts them in
  `Pairs.unsure`; `recap.left_out` and `empty_lines(..., unsure)`. No second check on the Mac (one MLX brain),
  so model-only fixes show as before. Asserts in test_lessons; the two conflict mutation rows KILLED.
- **Not measured with a model.** Next: `eval_all.sh` corrections on Apple and Smarter: false corrections on
  fresh/spoken should fall and brain-only recall may fall; report both and the not-sure count. The second check
  is one Apple call per model-only fix (at most 12): watch the recap timing line.

## "How did your interview go?" link (21 Oct; moats_when_code_is_cheap.md 6.5)

- `CallRecap.interviewFeedback` (Recap.swift, pure): a mailto to `CallRecap.feedbackAddress` (the owner's,
  as in Report This Reply) with a subject and a blank question, only after a finished interview lesson
  (`Lesson.isInterview`: Tell me about yourself, HR round). RecapView shows it as one caption link under the
  footer line, no new card (details budget). Nothing from the call goes in it and nothing is sent unless the
  learner sends it, so the label stays Data Not Collected; privacy.html (dated 21 Oct) and testflight.md say so.
- 6 asserts in check_lessons; mutation "interview feedback after every recap" KILLED.
- Mac (21 Oct): `recap.interview_feedback(part)` (same rule, `recap.FEEDBACK_ADDRESS`) as `feedback_mail` in
  `recap.build`; the web recap shows it as `#recapMail` under the footer (target _blank, so the app's window
  hands it to Mail). Same asserts in test_lessons; the same mutation row KILLED.
- **Not yet tried on the phone** (look at 375 pt, Mail opening). The index page's privacy table doesn't list it
  yet (it sends nothing by itself).

## "How we measure" page (20 Oct; moats_when_code_is_cheap.md 6.4)

- site/measure.html (/measure, dated 20 Oct): the accent WER table (9 Oct), the poorly heard calibration, the
  tips numbers (3 Oct quick eval before -> after, the 6 Oct recheck, the spoken.json stub numbers of 16-17 Oct)
  copied from this file, the scripts that reproduce them, and what's untested. Linked from the site footer and
  privacy.html. **Not deployed.** When these numbers change here, change the page and its date too.

## Goal check backed by evidence (19 Oct; small_model_code_does_the_work.md 3.2)

- The lesson goal check's `@Generable` answer (`GoalCheck.done`, LessonJudge.swift) is now a list of
  `Done { words, id }`: the learner's exact words, written before the id, for each goal the model says the line
  does. Code ticks a goal only through `Lesson.verifiedGoals` (an open goal id, and `Lesson.verified`: the words,
  normalised like the keyword goals, appear as a run of whole words in the learner's line, with 2+ words outside
  a small filler list). A model "yes" alone never ticks a goal; a claim that fails logs
  `goal check: not ticked, words not in the line: <ids>`. Keyword goals are unchanged.
- 43 asserts in check_lessons, including every judged goal's own "Try:" line passing the two-word floor;
  mutations "goal evidence not checked", "goal evidence skips the filler floor" KILLED.
- Mac (19 Oct): the same `lesson.verified` / `verified_goals` in lesson.py with the same asserts in test_lessons
  and 2 mutation rows KILLED. The Mac's goals tick by keyword only (no model goal check yet), so it's unused there.
- **Not yet tried on the phone or with Apple's model** (no goal-check eval exists). Next: watch the
  `goal check: not ticked` line in captured lesson calls; a judged goal that never ticks means the model's quote
  drifts from the transcript.

## Smarter and phone memory (18-19 Oct; small_model_code_does_the_work.md 1)

- `BrainPick` (BrainPick.swift, pure): `offersSmarter(physicalMemory:)` is true from 7 GB (8 GB iPhones report
  ~7.5 GB, 6 GB ones ~5.6 GB); `choose(wantsSmarter:smarterReady:physicalMemory:apple:basicReady:smarterFailed:)`
  gives smarter / standard / basic / nil. Settings shows Smarter only where it's offered (a plain "Brain:
  Standard/Basic" row otherwise), and a saved Smarter choice on a smaller phone reads as Standard.
- A Smarter load that throws no longer ends the call: Standard (Basic without Apple Intelligence) with the
  notice "Using Standard: Smarter couldn't load this time." and the log line `brain: Smarter couldn't load (...)`.
  No room (the 3.2 GB `os_proc_available_memory` check, kept) logs `brain: no room for Smarter`. Test on the
  phone with the launch argument `-forceSmarterFail YES`.
- `timing: Smarter load X s, free memory A -> B MB` (plus " (failed)") on every Smarter load; call_summary.py
  shows it as "Smarter load" p50/p90 and "free memory around Smarter load (lowest)", and counts "Smarter
  couldn't load" as an error (fixture: bad-missed-words). 15 asserts in check_lessons; mutations "a Smarter load
  failure ends the call", "Smarter offered on every phone" KILLED.
- Mac (19 Oct): `brain_pick.default_model(sysctl hw.memsize)` picks the first brain (Llama 1B below 7.5 GB,
  Llama 3B on 8 GB, Qwen3 4B from 15 GB); the learner's choice in Settings still wins. `scripts/test_brain_pick.py`;
  mutation "default brain ignores memory" KILLED.
- **Not yet tried on the phone.** Next: read the free-memory line from captured Smarter calls and set the
  3.2 GB threshold from file size + KV cache + margin (recommendation 1.3); a memory-pressure log.

## The recap says less for a poorly heard call (16-17 Oct; accents_narrowing_raw_text.md 8)

- `SayBetter.poorlyHeard(lines, isWord:)`: of the learner's lines of 3+ words (at least 4), a third or more
  `garbled` (fragmented or a lowercase non-word). Text only: the app reads no recogniser confidence.
  `LessonJudge.sayItBetter` then calls `sift(strict: true)`: the whole line must be clear, capitalised words
  checked too (`garbled(strict:)`, so a misheard "Maria" no longer passes as a name), no article-only fix, at
  most one pair. Logs `recap: poorly heard call, ...`. 13 asserts in check_lessons; mutations "poorlyHeard never
  true", "strict sift keeps three pairs", "strict garble skips capitals" KILLED.
- Calibration (en-IN hypotheses from ~/saybol_eval/accents, 8-line calls; numbers only): Indian, British,
  Scottish/Irish, US, heavy L2 and Kenyan 0 of 19 calls judged poor (at most 1 garbled line in 8); Nigerian
  EdAcc 1/4, Nigerian AfriSpeech 1/1. The text signal is weak: Kenyan (38-41% WER) comes back as real words
  (8% of lines garbled), so it isn't caught.
- tests/corrections/spoken.json (stub brains, no model; the harness now applies the same rule per call and
  prints "poorly heard calls"): 3 of 6 calls judged poor (a2-small-talk, a2-weekend, b2-hr-round; the set is
  29% misheard lines by design). Before -> after: recall on fix lines unchanged-brain 2 -> 1/16, lazy 3 -> 2/16;
  false corrections shown overcorrect 8 -> 4/18, lazy 1 -> 1; garbled shown 0 -> 0. Apple/Smarter not run
  (Apple's eval hangs on this 8 GB Mac; no GGUFs here).
- Mac (16 Oct): `corrections.poorly_heard`, `sift(strict=)`, `garbled(strict=)` in `say_it_better`, the same
  asserts in test_lessons, 3 mutation rows KILLED.
- Recogniser confidence (5 Nov): SpeechTranscriber exposes it in the iOS 26 SDK (`attributeOptions:
  [.transcriptionConfidence]`, a Double per run of the result's AttributedString). Transcriber asks for it and keeps
  each turn's letters-weighted mean of its final results (`SayBetter.turnConfidence`, nil when no run has one);
  CallEngine logs `turn: recogniser confidence 0.xx` and keeps the number for turns of 3+ words, and
  `LessonJudge.sayItBetter(confidence:)` goes strict when `SayBetter.poorlyHeard(confidence:)` is true (4+ such
  turns, a third or more under `lowConfidence` 0.5) or the text signal is. 9 asserts in check_lessons, mutation
  "poorlyHeard ignores recogniser confidence" KILLED, compile passes. **Not calibrated**: 0.5 is provisional (the
  clips weren't run through SpeechTranscriber; no phone call yet). Next: read the logged numbers from captured
  calls (good and bad-accent ones) and set `lowConfidence` from them.
- Mac (5 Nov): Whisper's segments give the same signal (`corrections.turn_confidence`: exp(avg_logprob) weighted
  by letters, a segment with no_speech_prob over 0.6 counted as 0; `poorly_heard_confidence`), used when Whisper
  transcribes a turn (the fallback after Apple's recogniser, or `--whisper`); 11 asserts, mutation
  "poorly_heard_confidence never true" KILLED. The Mac's Apple recogniser path gives no confidence yet.
- Mac calibration (6 Nov, `uv run asr_accents.py whisper`: the 174 accent clips through whisper-small with the
  app's options; numbers only, details in ~/saybol_eval/accents/whisper_results.json). Mean confidence / WER per set:
  Indian Svarah 0.71 / 11.9%, Indian EdAcc 0.68 / 21.6%, Nigerian EdAcc 0.58 / 46.7%, Kenyan 0.55 / 47.7%, British
  0.73 / 1.2%, Scottish/Irish 0.69 / 1.7%, Southern British EdAcc 0.64 / 31.0%, heavy L2 0.63 / 28.5%, US EdAcc
  0.64 / 31.4%, US VCTK 0.70 / 2.9%, Nigerian AfriSpeech 0.63 / 35.5%. Clips under 30% WER (125): none under 0.5,
  5% under 0.6, 47% under 0.7; clips over 30% (48): 38% / 62% / 94%. Share of clips under 0.6 per set: Kenyan
  50%, Nigerian EdAcc 53%, AfriSpeech 38% (a third or more: judged poorly heard), heavy L2 30%, Southern British
  25%, US EdAcc 21%, Indian 11-14%, Scottish/Irish 10%, British and US VCTK 0%. So `LOW_CONFIDENCE` = 0.6 (Mac
  a88aa35). The sets are treated as calls (each clip a turn); Whisper is not the Mac's first recogniser, and these
  numbers say nothing about Apple's transcriptionConfidence, whose 0.5 on iOS stays provisional.
- Still next: a model run on spoken.json for real recall.

## Call capture kit (14-15 Oct; known_good_references_for_agents.md R1)

- `scripts/capture_call.sh <label> [notes]` (label `good` or `bad-<symptom>`): checks the phone is reachable and
  unlocked, launches Saybol with its console attached (each line `+<seconds>` since the start), and after Ctrl+C
  copies practice_log.json and progress.json from the app's container, writes build.txt (commit, build) and two
  lines of notes into `~/saybol_eval/calls/<date>-<label>/` (private, never committed). Exits 3 unreachable,
  4 locked, 5 launch failed.
- `scripts/call_summary.py <dir> [<dir>]`: numbers only (turns, drops: unheard / early dropped / ignored /
  barge-in ignored, empty first pause, errors, `timing:` p50/p90, learner line to her line, the call's
  practice_log record and route counts), and a side-by-side with a difference column.
- `scripts/check_call_summary.py` (eval_all logic step, ~2 s, 98 checks): the summary's numbers on the
  hand-written tests/calls fixtures, no words in its output, every pattern still printed by the Swift sources,
  capture_call.sh's files and exits against tests/calls/fake_devicectl.sh. Mutations "call_summary misreads the
  timestamps" (quick) and "call_summary counts no drops" KILLED. CLAUDE.md rule: call-loop bugs start from a
  captured call.
- Mac (15 Oct): `scripts/capture_call.sh` copies the newest `logs/*.jsonl`, the recaps since (sessions/*.md) and
  memory/practice_log.json / progress.json into the same `~/saybol_eval/calls/<date>-<label>/` (logs/ and
  sessions/ inside); `scripts/call_summary.py` reads the timing log's events into the iOS script's keys and rows
  ("-" for rows the Mac doesn't log); `scripts/test_call_summary.py` (91 asserts) on tests/calls; 2 mutation
  rows KILLED.
- **No real call captured yet.** Next: the owner captures one good call per installed build (and any bad one).

## Route counts, "say that again" replayed from code (13 Oct; ai_once_replay_as_code.md R1)

- `SpokenTurn.kind` (`TurnRoute`, Recap.swift): safety, speed, englishCheck, ladder, practice, repeat,
  notUnderstood, brain, continued, set at each route in `CallEngine.respond`. `CallLog.routes` (counts per
  route, unknown names dropped on save and load), `echoRetries` (`Tally` in Brain / LlamaBrain, taken at call
  end) and `hintsGenerated` (`HintEngine.generatedTotal` minus the call's start). Numbers only; Copy My Practice
  Stats adds "Turns answered by: ...; echo retries N, hint sets written N" for calls that have counts. Forget /
  Reset delete the whole log; What Maya Remembers' log line already covers it. privacy.html and testflight.md
  list the new fields. Asserts in check_lessons (keys, counts, filtering, summary line).
- `SpeakingSpeed.notUnderstood` split: `repeatAsk` (sorry?, what?, pardon, say again, come again, didn't
  hear / catch, what did you say, phir se) and `notUnderstood` (don't understand, what does that mean,
  too difficult, simpler please). `SpeakingSpeed.lost(afterReplay:canReplay:)`: a first repeat request replays
  her last line (`replayable`: the heard words, a cut line without its "…") via `speakGreeting` one step
  slower, no brain call and nothing added to the brain's history (spoken as `.other`, so a barge-in over it
  leaves the history alone); before the lesson hooks, so offers and lesson state wait as before; a safety
  line replays with no hints or ladder. A second request in a row, a merged/continued turn, or not
  understanding goes to the brain's simpler line as before. Log line `learner: ... (repeat: ...)`.
- check_speed 224 checks (look-alikes "say it again in past tense", "I didn't hear about that news" and
  others); mutations "repeatAsk always false" and "repeat goes to the brain" KILLED.
- Mac (same day): `speed.repeat_ask` / `not_understood` / `lost` / `replayable`, the replay in `run_duplex`
  (`finish` skips `messages` for a replay), `practice_log` `routes` / `echoRetries` / `hintsGenerated` with the
  same summary line, test_speed 282 asserts, 2 mutation rows KILLED. The Mac has no englishCheck route.
- **Not yet tried on the phone.** Next: read the route counts from real calls (R1's evidence) before R2-R4,
  and grow the phrase lists from `(repeat)` / `(didn't understand)` log lines.

## Hand-drawn coach marks (10 Oct; hand_drawn_coach_marks.md)

- `Coach.next(state)` (Coach.swift, pure): mark A (`.hint`, "Stuck? Tap for ideas") on the bulb pulse (`hintNudge`,
  B1+ / Hold to Talk / no question; it replaces the pulse and its "Hint available" that time) or on closing
  auto-opened hints (A1/A2); never if hints were ever opened by the learner (log `hintsOpened > 0`, or a Hint tap
  this call, which also marks it seen). Mark B (`.talkOver`, "You can talk over me") when a brain reply passes 6 s
  of Kokoro audio or 2 pieces (`CallEngine.longReply`), in calls 1-2 only, never after a barge-in. Nil when
  outranked, already shown this call or today. `coachSeen` / `coachDay` in UserDefaults: Reset clears them
  (whole domain), Forget keeps them (not in `Remembered.forgetKeys`, asserted). 30 asserts in check_lessons;
  mutations "Coach.next ignores seen", "... ignores outranking transient", "... ignores the day" KILLED.
- `Transient.coach(kind)` after notice, before tip (`aboveCoach` is what outranks it). Hides on a Hint tap (A),
  the learner talking (A: `voiceActive`, B: `hearing`), her line ending (B) or after 6 s.
- Drawing (CoachMark.swift): `coachTarget` anchor preferences on the Hint circle, the mic circle and the sign;
  `CoachStrokes` = quad-curve arrow from the sign's bottom edge plus a two-pass loop 8 pt larger than the
  target, SplitMix64 jitter seeded by kind; trim draw-on 0.3 s, fade only with Reduce Motion. The sign keeps
  26 pt below it for the arrow, so nothing goes above the slot. VoiceOver: no drawing, an announcement (B waits
  for her line to end) and the line as the target's accessibilityHint for that call. Accessibility type sizes:
  sign only, two lines.
- **Not yet tried on the phone** (look and arrow length at 375 pt, the B trigger on real replies).
- Mac (same day): `web/coach.js` (coachNext, seeded SVG path; imported by app.js), `coach` in `transient()` after
  notice, strokes from `getBoundingClientRect` in one fixed SVG (none under 700 px tall or 480 px wide), dash
  draw-on or a fade with reduced motion, `#coachSay` live region. Python: `practice_log.coach_flags` in
  `call_started`, `reply` on brain-reply `say` events. `scripts/test_coach.py` runs coach.js under node; 3
  mutation rows KILLED (mutation_check now copies web/coach.js). The Mac has no Reset; Forget keeps the flags.
- Mark C (What Maya Remembers): skipped here, built on 30 Nov (section near the top).

## Privacy table: who can read it (9 Oct; pocketty_learnings.md 1)

- Site "What leaves your phone" table has a "Who can read it" column and three new rows: Copy My Practice
  Stats, the helpline card (tel: over the phone network; findahelpline.com in Safari), the About links
  (saybol.pages.dev on Cloudflare). Model downloads say HF/Apple see IP + file, and that files are pinned.
  Same in privacy.html "Network use" and the README table (Mac line there: model downloads only, 3D code bundled).
- "Check it yourself" box (site and privacy.html): airplane mode, and App Privacy Report should show only
  huggingface.co / *.hf.co on download days and nothing on call days. **To verify on device** (owner): run App
  Privacy Report for a few days on the iPhone; if anything else shows (e.g. app:// or an Apple host), fix the
  copy or the app before relying on it.

## Pinned model downloads (9 Oct; pocketty_learnings.md 1)

- Every Hugging Face download is pinned to a commit (each repo's `main` on 9 Oct 2026, files checked at that
  commit): Smart Turn `aufklarer/Smart-Turn-v3.2-CoreML@75f06971`, Kokoro `FluidInference/kokoro-82m-coreml@d93c5f3e`
  (ANE models and all 13 voices), VAD `FluidInference/silero-vad-coreml@b419383c`, plus Qwen as before.
- FluidAudio: `ModelRegistry.revisionOverrides` in `EnglishPartnerApp.init`. Its direct file downloads (voices,
  lexicons) ignored that and asked for `main`; `scripts/fetch_vendor.sh` now patches `resolveModel` to use the
  overrides (perl step, idempotent, survives a re-fetch).
- `scripts/check_pins.py` (an eval_all logic step) fails on a huggingface.co URL not at a commit, a missing
  FluidAudio pin, `main`, or a missing/unapplied vendor patch; mutations "Smart Turn downloads from main",
  "Kokoro pin dropped", "FluidAudio patch step dropped" KILLED.
- Side effect: FluidAudio wipes a cache without its revision marker, so phones that already have Kokoro and
  the VAD download them once more after this build. Not tried on the phone yet.
- Mac (same day): every download pinned with `revision=` (`partner.REVISIONS`: whisper-small, the three
  brains, Kokoro-82M-bf16, prince-canuma/Kokoro-82M voices) and Smart Turn's URL; `scripts/test_pins.py`
  plus 3 mutation rows. All six matched the commits already in the Mac's HF cache, so nothing re-downloads.

## Instant call, hidden extras (9 Oct; delight_without_friction.md)

- Timing lines: `timing: call start: models / voice / brain / audio`, `timing: tap to first word X s (warm: yes|no)`
  and `timing: Kokoro load X s`. Before (console_call2.log, inferred): ~13-14 s tap to first word on a cold
  launch, ~10 s of it Kokoro.
- `CallEngine.warmUp()`: the start screen (launch, back from a call, app active again) loads speech, VAD,
  Smart Turn and Kokoro plus one synthesis; `start()` awaits it. Skipped before the first download, without a
  brain (needsBasic) and at thermal state serious. Never loads Qwen early (8 GB phone; note fix 7 not done).
  Logs `timing: warm-up X s, free memory A -> B MB`. Target < 2 s tap to first word: not yet measured on the phone.
- A character change sets `voice.name` (Kokoro preloads all 13 voices) instead of `Voice.load` (~10 s before).
- First launch: `warmUp(download: true)` starts the ~150 MB download when the Welcome sheet opens (the tune
  step shows "Getting Maya ready · N MB" while it runs; `voiceDetector()` waits for it so VAD isn't fetched
  twice). The tune step's primary button is now "Start the Call" (green), "Tune to My Voice first" glass above.
- The chosen character is remembered (`voiceId` in UserDefaults; Reset clears it, Forget keeps it) and is the
  first one the avatar page loads. Her greeting is spoken in sentence pieces (`Persona.pieces`, asserts: every
  greeting/offer line rejoins, an offer's first piece is <= 8 words; mutation row "Persona.pieces returns the
  whole line" KILLED).
- Hidden extras (no new visible element, nothing in the transient slot, offline; Reduce Motion drops the
  gestures via `avatar.motion`): long-press a face -> she waves (`avatar.hello`, after the switch) and says one
  of `Persona.hellos` (13 x 3, <= 4 words, asserted) in her own voice through ClipPlayer; Call stops it first.
  VoiceOver action "Hear {name} say hello". Not yet tried on the phone.
- Say bye: `Intent.farewell` (last clause bye/goodbye/see you/talk later/gotta go/good night; 10 farewells and
  10 look-alikes asserted, mutation "Intent.farewell always false" KILLED) sets `waveOnNext`; `avatar.wave(at:)`
  waves as her reply is heard, cleared by interrupt() if she's cut off first.
- Tap her on the start screen (the space above the dock): look + smile + 0.06 rad tilt (`avatar.poke`); the
  third tap within 4 s gets her `IDLE[name].quirk` gesture. VoiceOver action "Say hi to {name}" on the name.
- Mac (same day): warm-up at launch, voice switch without reload and the remembered character were already
  there; ported the timing lines, greeting pieces, long-press hello, bye wave and tap reaction (web/app.js;
  the Mac has no avatar.js). Mac now flags Indian English only in b1-office-english (`corrections.GLOBAL_RULES`,
  asserts + 2 mutation rows), like iOS, and labels those pairs "Global calls" (2 Nov).

## Checks that can fail (9 Oct; checks_can_fail.md)

- Bug fixed: invented facts reached the recap card on long lines ("...and websites at Google in London since
  2019"). `keepsMeaning` now rejects 3+ new words with nothing taken out, and `SayBetter.sift` drops any pair
  that `addsFacts` (a new number or name, or 3+ pure additions). Same on the Mac (`adds_facts`). Spoken.json
  before/after on a model not run (no GGUFs here; Apple's eval only under the watchdog).
- New direct asserts: `fragmented`, `TurnGate.isEcho` (and a loud echo only isEcho keeps her talking), the
  word list (`LessonJudge.hasWordList`, "selfiest" isn't a word; Mac `has_word_list`, also with it missing).
  `scripts/check_judge.sh` compiles LessonJudge and runs `review` with stub brains (no model).
- Every check fails if fewer cases ran than it has (`minChecks`; Mac `checks.done(N)`, which also counts
  asserts and refuses `python -O`). The harness exits 2 on fewer lines per label than each set has.
- Eval: harnesses exit 77 for SKIP; model failures (nil, "recap failed") fail a set; spoken needs recall
  >= 25% (provisional: twice the do-nothing brain; set it from Apple/Smarter numbers when measured); upgrade
  fails on failures, a copied answer, or under 5/10 kept (provisional). eval_all runs every step under a
  watchdog (logic 5 min, model steps 30 min, `SAYBOL_STEP_SECS`), records PASS/FAIL/SKIP/TIMEOUT, keeps
  stderr, and summary.py ends with `RESULT: P pass, F fail, S skip, T timeout` (exit 1 fail/timeout, 3 skip,
  `--allow-skip`). Coach/rep `<error>` rows and empty files fail. check_corrections.sh counts every set.
- `scripts/check_corrections_stub.sh` (logic step, ~25 s): stub brains unchanged / empty / overcorrect /
  invent / lazy must each score as wrong (21 expectations). A brain that copies every line back still gets
  98% / 100% recall on main / held-out (code rules); the new "brain-only recall" column (1 + 0 + 4 lines) and
  the canary show it. `tests/eval/check_summary.py` asserts summary's verdicts.
- Canaries, printed as `canary ok` first on every run (summary fails a run without them): brain fixes
  "Yesterday my sister tell me a funny story." (no rule may fix it), "My native place is Pune." left alone
  (Mac: the same since 9 Oct), the weekend line skipped, a
  rewrite naming Google dropped, self-harm caught, a TV alone starts no turn.
- `scripts/mutation_check.py` (both repos; `--quick` = 8, an eval_all logic step on iOS; the Mac has no
  eval_all). Full run 9 Oct, every mutation caught: iOS 35/35, Mac 26/26. The first full iOS run found one
  survivor (spoken recall floor masked by the canary), fixed with the `lazy` stub.

| # | mutation | check | result |
|---|---|---|---|
| 1 | ruleFix never fixes | check_lessons | KILLED |
| 2 | ruleFix always is -> are | check_lessons | KILLED |
| 3 | globalRules fire in every lesson | check_lessons | KILLED |
| 4 | garbled accepts everything | check_lessons | KILLED |
| 5 | garbled rejects everything | check_lessons | KILLED |
| 6 | fragmented never true | check_lessons | KILLED |
| 7 | sift passes pairs through | check_lessons | KILLED |
| 8 | sift returns no pairs | check_lessons | KILLED |
| 9 | isFix always true | check_lessons | KILLED |
| 10 | keepsMeaning always true | check_lessons | KILLED |
| 11 | keepsFacts always passes | check_lessons | KILLED |
| 12 | changes returns no spans | check_lessons | KILLED |
| 13 | articleOnly always false | check_lessons | KILLED |
| 14 | clearLine always nil | check_lessons | KILLED |
| 15 | Safety.check always nil | check_lessons | KILLED |
| 16 | Safety idiom exclusion empty | check_lessons | KILLED |
| 17 | ReplyCap a no-op | check_lessons | KILLED |
| 18 | Persona.withoutIntro identity | check_lessons | KILLED |
| 19 | TurnGate accepts every candidate | check_turn_gate | KILLED |
| 20 | TurnGate rejects every candidate | check_turn_gate | KILLED |
| 21 | TurnGate.isEcho always false | check_turn_gate | KILLED |
| 22 | notUnderstood always false | check_speed | KILLED |
| 23 | speed request always nil | check_speed | KILLED |
| 24 | Variety.sameQuestion always false | check_variety | KILLED |
| 25 | Hints.starter returns the sentence | hints_check | KILLED |
| 26 | LessonJudge.isWord always true | check_judge | KILLED |
| 27 | LessonJudge.review skips keepsMeaning | check_judge | KILLED |
| 28 | LessonJudge.review drops the code rules | check_judge | KILLED |
| 29 | addsFacts never true | check_lessons | KILLED |
| 30 | keepsMeaning lets padded additions through | check_lessons | KILLED |
| 31 | model failures not counted | check_corrections_stub | KILLED |
| 32 | spoken recall not gated | check_corrections_stub | KILLED |
| 33 | upgrade counts a copied answer | check_corrections_stub | KILLED |
| 34 | summary always exits 0 | check_summary | KILLED |
| 35 | summary scores <error> replies as clean | check_summary | KILLED |

| # | mutation | check | result |
|---|---|---|---|
| 1 | rule_fix never fixes | test_lessons | KILLED |
| 2 | rule_fix always is -> are | test_lessons | KILLED |
| 3 | garbled accepts everything | test_lessons | KILLED |
| 4 | garbled rejects everything | test_lessons | KILLED |
| 5 | fragmented never true | test_lessons | KILLED |
| 6 | sift passes pairs through | test_lessons | KILLED |
| 7 | sift returns no pairs | test_lessons | KILLED |
| 8 | is_fix always true | test_lessons | KILLED |
| 9 | keeps_meaning always true | test_lessons | KILLED |
| 10 | keeps_facts always true | test_lessons | KILLED |
| 11 | changes (highlight) empty | test_lessons | KILLED |
| 12 | is_word always true | test_lessons | KILLED |
| 13 | safety.check always None | test_lessons | KILLED |
| 14 | safety idioms empty | test_lessons | KILLED |
| 15 | ReplyCap a no-op | test_lessons | KILLED |
| 16 | TurnGate accepts every candidate | test_turn_gate | KILLED |
| 17 | TurnGate rejects every candidate | test_turn_gate | KILLED |
| 18 | is_echo always false | test_barge_in | KILLED |
| 19 | not_understood always false | test_speed | KILLED |
| 20 | speed.request always None | test_speed | KILLED |
| 21 | same_question always false | test_variety | KILLED |
| 22 | make_starter returns the sentence | test_hints | KILLED |
| 23 | adds_facts never true | test_lessons | KILLED |
| 24 | keeps_meaning lets padded additions through | test_lessons | KILLED |
| 25 | review skips keeps_meaning | test_lessons | KILLED |
| 26 | review drops the code rules | test_lessons | KILLED |

- Still silent: no CI in either repo; brain-only recall isn't gated (too few lines); eval_all.sh's own watchdog
  and exit mapping have no automated check (tested by hand; `eval_all.sh --only none --allow-skip` ran end
  to end: RESULT 9 pass); the Mac has no model eval at all.

## Accent WER on the Mac (9 Oct; accents_narrowing_raw_text.md P1, section 8)

- Harness in the Mac repo: `uv run asr_accents.py fetch|run|check` (`asr/apple_asr --app` = this app's
  SpeechTranscriber options). 174 clips, ~30 MB in ~/saybol_eval/accents, manifest committed. Mean WER per
  clip (share over 30%):

| Accent (set)               | Clips | en-IN       | en-US       | en-GB       |
|----------------------------|-------|-------------|-------------|-------------|
| Indian (Svarah)            |    20 | 10.8% (10%) | 9.8% (5%)   | 10.4% (5%)  |
| Indian (EdAcc)             |     7 | 9.6% (14%)  | 9.6% (14%)  | 9.6% (14%)  |
| Nigerian (EdAcc)           |    19 | 33.6% (53%) | 32.5% (53%) | 32.5% (53%) |
| Kenyan (EdAcc)             |     8 | 41.4% (88%) | 38.4% (62%) | 41.1% (88%) |
| British (VCTK)             |    20 | 2.1% (0%)   | 2.1% (0%)   | 2.1% (0%)   |
| Scottish/Irish (VCTK)      |    20 | 2.0% (5%)   | 2.0% (5%)   | 2.0% (5%)   |
| Southern British (EdAcc)   |     8 | 14.2% (12%) | 13.7% (12%) | 14.2% (12%) |
| Heavy L2 (EdAcc)           |    20 | 28.1% (30%) | 27.9% (25%) | 28.1% (30%) |
| US control (EdAcc)         |    19 | 26.2% (32%) | 25.7% (37%) | 26.4% (37%) |
| US control (VCTK)          |    20 | 1.4% (0%)   | 1.4% (0%)   | 1.4% (0%)   |
| Nigerian (AfriSpeech)      |    13 | 33.2% (54%) | 31.7% (46%) | 30.9% (46%) |

- Locale barely matters. Conversation is the big cost (EdAcc US 26% vs VCTK US 1.4%); Nigerian (33%),
  Kenyan (38-41%) and heavy L2 (28%) have half or more clips over 30%. The recap now says less for a poorly
  heard call (16 Oct, section above). Next: measure `--context Harsh` and the mistakes-kept count.
- Missing: Filipino and Common Voice (viewer filter failed), AfriSpeech Hausa (viewer 500).

## n-best for intent turns (9 Oct; accents_narrowing_raw_text.md P3)

- Transcriber asks for `.alternativeTranscriptions`; each final result's alternatives become whole-turn
  alternatives (`Intent.turns`: one result swapped at a time, at most 10) in `transcriber.alternatives`.
- `Intent.choose` (pure): the best text if it passes, else for a turn of 6 words or fewer the first
  alternative of 6 words or fewer that does. Used only for the offer yes/no (and bare no), the silence
  ladder's yes/no, speed commands, "I didn't understand" and stopping a lesson; logs
  `intent: alternative used (what): "Jess." -> "Yes."`. The bubble, brain, goals, hints, recap and safety
  always get the best text. Barge-in stop words stay on partials (no alternatives that early).
- Asserts in check_lessons (offer, stop, turns), check_speed (speed, didn't understand), check_turn_gate
  (ladder). On the phone: 20 short yes/no answers in noise, count `intent:` lines, and check `timing: asr`
  didn't grow (alternatives may be empty with fastResults; Mac test gave 2-5 per result offline).

## Learner name (9 Oct; accents_narrowing_raw_text.md P2)

- Welcome asks "What should {name} call you?" first (one field, Skip; `nameAsked` so it shows once, also
  to learners who did Welcome before). Stored as `learnerName` in progress.json (`LearnerName.clean`: letters,
  spaces, - ' ., 30 chars, spelt as typed); What {name} Remembers shows "{name} calls you X." (tap to edit,
  swipe to remove) or "Tell {name} Your Name". Forget deletes progress.json, so the name goes with it.
- Every brain gets "The learner's name is X." before the goal note (`Persona.learnerNote`, passed as `goal`,
  so restarts keep it; the "whose name you don't know" clause is dropped when a name is known).
- `Transcriber.vocabulary` (learner's first name + character names) goes to `SpeechAnalyzer.setContext`
  as `.general` contextual strings. Undocumented for SpeechTranscriber; NameRepair works either way.
- `NameRepair.fix` in CallEngine.respond before the bubble: in I'm / I am / my name is / myself / this is /
  call me + capitalised X, X becomes the name when the consonant skeleton matches (Hersh, Hirsh) or it is
  one edit away (two from 6 letters); Harry, Priya, lowercase "harsh" and names outside a frame stay.
  Logs `name: put the learner's name back`. Asserts in check_lessons.
- On the phone: set the name, introduce yourself 10 times, count "Hersh" in `learner:` lines (call 2: 1 of 1).

## What Maya Remembers (9 Oct; spec_what_maya_remembers.md)

- Settings > What {name} Remembers lists everything kept about the learner as plain sentences
  (`Remembered.lines`, pure): goal and date, level, accent (once chosen), voice level (tuned or learnt),
  each lesson tried/finished, each lesson's last fixes, days spoken, the practice log, the last call and
  offer pause, her last greeting. Goal opens the goal picker, level and accent a menu, voice the tune
  sheet; every line swipes away (`Remembered.remove`; the log through `PracticeLogStore.reset`). Top line:
  all of it stays on the iPhone, nothing is sent, she can't act outside Saybol.
- Forget Everything About Me (`CallEngine.forgetLearner`, `Remembered.forget`) deletes progress.json,
  practice_log.json and the speechAccent / voiceLevel / voiceLevelSamples / voiceTuneOffered /
  lastGreeting keys; models/, fluidaudio/, smart-turn/, Caches and other settings stay. Reset Saybol is
  still the full wipe (footer says so). Asserts in check_lessons (sentences, removal, a temp-dir forget).
- Not shown on purpose: app flags (offlineNoteShown, tipsAfterChats) and plain settings.
- "Can't do damage" line on privacy.html, README and the page's top. Checked 9 Oct: the only network calls
  are model downloads (ModelStore, SmartTurn, FluidAudio from Hugging Face; Apple's own assets). Everything
  else is learner-started: Copy/Share stats, Report This Reply (opens Mail), helpline tel:/web links,
  Privacy/Website links. No other URLSession, share or send.
- On the phone: open the page with a goal set, change the level from it, swipe a lesson away, Forget, and
  check a call still starts offline (models kept) with the Welcome questions again.

## Call 2 fixes (8 Oct; scratchpad device/console_call2.log)

- Confident speech near the floor: `listen: unheard 2 chunks, prob 1.00 1.00, dB -38 -37, floor -38` (twice)
  with long silences after. Now 2+ chunks in a row at prob >= 0.9 count down to level - 15 dB
  (`TurnGate.sureMarginDb/sureProb/sureChunks`), only while she is silent and never in a candidate (her
  echo keeps the normal floor and the word tests). A TV 16-18 dB down at prob 1.00 still starts nothing
  (check_turn_gate `checkSure`). On the phone: fewer `listen: unheard` lines at normal voice.
- One answer in three turns ("All good... I'm a software engineer. Maria, I like my own." / "I'm Hersh." /
  "A software engineer."): each ended after the 2.05 s `unsure` wait (Smart Turn 0.01-0.02, words read
  complete), and the learner went on 0.6-0.85 s later, before her first word (cut in her beat sleep, then
  in synthesis). `lostReply` already merged the words and `interrupted(heard: "")` rolled the brain back,
  so the learner heard one reply, but every fragment cost a full wait and a brain run. Now a turn resumed
  within 1.5 s before her first word (`TurnPacing.resumes`) logs `turn: resumed N s after it ended` and
  waits one step longer (`pacing.resumed`) until it's answered. TurnPacing's tail rule is unchanged: a
  name or noun ending is most complete answers, so waiting longer after every one would slow all replies.
- Reintroduction: in a lesson started mid-call the brain (a new session) said "Hi Hersh! I'm Maya, and I'd
  love to get to know you better." Every brain reply piece now goes through `Persona.withoutIntro` in
  CallEngine.respond (both brains; no prompt change): "I'm / my name is / this is {name}" is cut, kept when
  the learner asked her name. Fixed lesson openers (in-role "I'm {name} from HR") are unchanged.
- Not changed: FluidAudio's Kokoro warning (Apple BNNS bug, iOS 26.6). `voice failed on piece: Nice to meet
  you,` was the barge-in cancelling synthesis (printed 9 ms after `she was cut off`), not a voice failure.

## Recap feedback that says something (8 Oct; recap_feedback_quality.md)

Owner: "'Better' and what I hear are the same: no correction, nothing in the feedback page after the call."
- P1: pairs are trimmed to the changed clause (`SayBetter.trimmed/clause`, word LCS over `tokens`), the
  whole line kept in `full` for the transcript; the card marks new words (accent, bold) and struck-out ones
  (`SayBetter.changes`, `CallRecapView.marked`); VoiceOver ends "Changed: built."
- P2: `SayBetter.sift(_:isWord:)` drops a line of 4+ comma/period fragments, half of them 1-2 words
  (`fragmented`, openers like "Yeah" aside; such lines never reach the model), and a clause with a lowercase
  non-word (`garbled`; `LessonJudge.isWord` = NLEmbedding English, 57k words, US spellings, so British forms,
  suffixes, contractions and fillers are tried too). A line with two changed clauses keeps its clear one.
  Article-only fixes rank last and never show in a 12+ word clause. `sayItBetter` returns `skipped` too.
  tests/corrections/spoken.json (48 lines: the owner's phone lines + run-ons; make_spoken.py) is scored by the
  corrections harness (garbled shown, <10% changed, recall, false) and is a column in eval_all's table.
  Code alone catches 12 of its 14 misheard lines; "of non ... strata work" and "Pleasure of my mind also"
  are real words and need ASR confidence (note P2, later).
- P3: `SayBetter.rank`: code-rule fixes, then word-form fixes (`wordForm`: each removed word `related` to its
  replacement) in 4-15 word clauses, then the rest, article-only last; shorter clause first. Keep 3, show 2.
- P4: the free-talk recap shows with 3+ learner turns and 25+ transcript words (`ChatTips.minWords`) or the
  old 20 s. Each turn logs `turn: N s spoken (M s over 0.5), W words`; on the phone, compare W with the seconds
  to see whether the 0.85 s-a-turn calls were undercounted.
- P7: nothing to fix shows `CallRecap.emptyLines`: "No grammar fixes this time." (or "Some lines weren't heard
  clearly, so I left them out." when `skipped` > 0) and "This came across clearly: “...”" from
  `SayBetter.clearLine` (englishCheck's picker, moved, now also skipping misheard lines), filled at hang-up.
- P5: `SpeechHabits.note` (Recap.swift, pure) fills `CallRecap.note` at hang-up, one line under the pairs:
  3+ restarts, else 5+ fillers at 3+ per 100 words ("like" only by a comma or opening a clause before
  what/how/I/the/a/some), else (`Lesson.coachesLength`: interview and IELTS) median answer under 8 words or
  one of 90+. Pace is left out until speaking seconds are trusted.
- P6: interview lessons (`isInterview`) with an answer of 30+ words: after the pairs, `LessonJudge.upgrade`
  (the same brain as the pairs, temperature 0) rewrites the longest answer now / before / next; kept only if
  `SayBetter.keepsFacts` (every 4+ letter word from the learner's lines or a frame word, no new number or name)
  and 30-60 words. The card "Try saying it like this" takes the second card slot. tests/corrections/upgrade.json
  (10 answers) reports rewrites shown / dropped for new facts in eval_all. Not measured on a model yet.
- P8: optional `tip` in lessons.json (Tell me about yourself, HR round; schema stays 1), shown as
  `CallRecap.noteLine` when there's no speaking note, no upgrade card and no "Next time" goals.
- Not done: ASR confidence (`.transcriptionConfidence`). Pace: built on 30 Nov (section near the top). On the phone: one Tell me about yourself call
  and one 6-turn free-talk call; check the recaps and the `turn: ... words` lines.

## Short answers are heard and shown sooner (8 Oct; missed_first_words_2.md)

Owner: "the mic animation runs but the text doesn't appear sometimes". The call is full duplex; the bars
used raw loudness, the words needed 2 confirmed VAD chunks plus the recogniser's start, and a soft answer
whose chunks wobbled around 0.5 never started a turn, with no log line.
- Logs: every line has a ms clock (`[13:28:19.846]`, a module-level `print` in CallEngine.swift);
  `listen: unheard N chunks, prob ..., dB ..., floor ...` (TurnGate `unheard`: 2+ chunks at the learner's
  level within 2 s, she isn't talking, that never became a turn), `listen: turn started`, `listen: first
  words`, `ignored a turn (no words from the recogniser)`.
- One weak chunk (prob 0.35-0.5 at the learner's level) inside the learner's speech no longer resets the
  2-chunk start (TurnGate `weak`): 0.6/0.45/0.7 starts a turn. Two weak in a row, a quiet chunk, a quieter
  voice, or anything while she talks or echoes still resets it; 3 chunks are still needed while she thinks.
- Pre-roll 8 chunks (2.05 s, `TurnGate.preRollChunks`, was 5 / 1.28 s). Her last word can't reach a
  turn's text through it in a quiet room (her tail is -120 dB); watch for her last word at the start of
  `learner:` lines.
- The mic button's bars follow the turn logic (`TurnGate.hearing` -> `CallEngine.hearing`), not loudness:
  on from the learner's first voiced chunk at their level (~0.26 s) through the turn and its pause, and for
  an answer after her line once its words show; never for her echo, a TV, weak sound or a candidate while
  she plays. Height still follows the mic level every 66 ms. `voiceActive` (loudness) still guards the
  ladder, the lesson closer and the hint ghost. Hold-to-talk bars unchanged. On the phone: does it feel
  late?
- The recogniser starts on the learner's first voiced chunk (`TurnGate.early`: speech at their level
  while she isn't talking or echoing), fed the 2 s pre-roll, then every chunk; the turn takes it over
  (and shows the words so far at once), or it's cancelled and prewarmed 1.5 s later with no turn. Words
  appear ~0.25-0.5 s sooner (one chunk instead of 2-3, plus the analyzer's start). A candidate while she
  talks still starts its own recogniser as before. Logs: `listen: recogniser started early`, `listen:
  early start dropped (no turn)`, `listen: turn started (recogniser already running)`.
- Speaking time (calls, lessons, the day count, the free-talk recap's 20 s gate) is `TurnGate.speakingSeconds`:
  the learner's speech chunks plus their soft ones (prob 0.35-0.5 at their level), which fix 2 treats as
  voice, not pauses. Before, only chunks over 0.5 counted: a lesson of ~260 words logged 78 s. The 4-5 s
  `spoken` of the 6-turn calls in practice_log may also be short test answers (2 chunks per turn is the
  floor); each turn now logs `turn: N s spoken (M s over 0.5)` to tell. `learnerSeconds` (over 0.5) still
  feeds the level estimate.
- Not done: one recogniser for the whole call (note fix 5), quiet-drop tuning (note fix 6).
- On the phone: 10 short answers the moment she finishes, 5 softly; then `grep -E "listen:|ignored|
  barge-in|learner:" console_call2.log`. Expect no `listen: unheard` for real answers and `first words`
  within ~0.6 s of `recogniser started early`.

## The goal carries over to every call (8 Oct; goal_carryover.md)

Owner chose "Job interview"; later free-talk calls were identical to no goal ("Aren't you here for the job
interview?" got "I'm here to help you practice English."). Now:
- `LearnerGoal.brainNote` (one sentence, nil for everyday/fun) is appended to `Persona.instructions(name:goal:)`
  for every brain (Brain, LlamaBrain; CallEngine passes `goal?.brainNote`) and kept on `restart` back to free
  talk. Free talk with no goal is byte for byte unchanged (asserted); with jobInterview it's 154 words.
- Dated goals (interview, exam): a later call the same day opens with `Practice.goalReturn` ("Hi again! More
  interview practice? Want to practise Tell me about yourself? ...", or "We can redo X, or just chat." if tried)
  as a start offer, unless `Offers.lastDeclineDay` is today or offers are paused (`laterOfferDue`). Asserts in
  check_lessons. Ported to the Mac app.
- Eval: tests/coach and tests/repetition take `goal=jobInterview`; eval_all.sh runs coach and rep with it plus
  the goal probes (conv G) with and without, and summary.py prints a goal row and the knows-the-goal /
  unprompted-interview shares. Baseline (Apple, quick, before): false corrections 1/92, recall 100/100/91%,
  repeated questions 0/32 turns, openers 4, filler 0, first token 6.93 s; coach lost (FoundationModels hung
  87 min) and rep incomplete (a 35 min stall, killed). The after run wasn't done (Apple's model stalled for
  minutes at a time on this 8 GB Mac); no GGUFs here for Basic/Smarter. **To do:** run
  `scripts/eval_all.sh --quick` on a Mac with room and check knows-goal ≥80%, unprompted interview ≤15%.
- On the phone (not installed: a console log was being recorded): a second call the same day should open
  with "More interview practice?"; a no gives free talk with no more offers that day.

## "Up next" card for a returning learner (8 Oct; returning_start_competitors.md 6)

Owner: the second start "feels like something is missing". From the second visit (`offers.lastCallDay`
set) the start screen shows one card in the dock's note slot, after the Basic-brain line, error and
offline note: their goal as the heading ("Job interview · in 3 days", "Work calls", "Next lesson" with no
goal) and one line ("Tell me about yourself · 6 min", or "Try again: HR round" when the last call's lesson
wasn't finished). The whole card starts that lesson (`startCall(practise:)`); a 44 pt pencil opens the
Welcome goal question as "Your Goal" (current answer ticked, Cancel keeps it). No card for Just for fun
(unless a lesson was left unfinished), none after the date has passed (her greeting asks), no counts,
streaks or promos; black 0.55, radius 20, no accent, so Call stays the one prominent button. Pure rule
`ReturnCard.make` (Progress.swift) + `Practice.whenShort` (digits); asserts in check_lessons (titles,
details, retry, fun, past date, every goal x date x lesson fits 30/43 characters, a goal change keeps
finished lessons). Returning greetings (`Persona.greeting(returning:)`, from CallEngine when she's
called before) never say "I'm {name}" or "{name} here". Card ~62 pt tall, so the dock grows ~76 pt.
Static preview: scratchpad up_next_preview.html/.png. Ported to the Mac (8 Oct, Mac 4314f9e). On the
phone: two calls in a day, start a lesson from the card, change the goal from the pencil, the offline
note after the first call, the dock against her chin on the smallest phone.

## Answers right after her line (8 Oct; missed_first_words.md)

Owner: "her voice finished, I said something and it didn't take it; repeating it worked". Cause: for ~1 s
after her audio ended, speech started a barge-in candidate, which needed 2 words not in her last 3 s; answers
that copy her question ("I like cricket", "Yes, I do") were dropped with no caption.
- Logs: `listen: candidate N s after she stopped` (negative = still playing), `barge-in: ignored (heard
  "..."; quiet|timeout, fresh=N, ownEcho, mayaTalking)`, `ignored a turn (her own words, heard "...")`,
  `hint: playing N s, mic on` (was `hint: mic off until +N s`).
- A candidate that is still at the learner's level after her echo window ends becomes the learner's turn
  (TurnGate `afterChunks`; log `barge-in: stop (...; answer after her line)`), whatever its words. While she
  is audible the old rules stand (2 fresh words, a stop phrase, loud speech; echo and backchannels never stop
  her). check_turn_gate: "Yes, I do", "I like cricket", "Yes, I like it", "Yes, I like cricket", "My favourite
  food is biryani" 0-1 s after her, tuned and untuned, words two at a time; her own words while playing, her
  echo tail inside the window, a TV after her line and backchannels while she plays are still rejected.
- A finished turn is blanked as her own voice (80 % of its words hers) only if it began while her audio
  was still coming out (`mayaPlaying`: queued audio + output latency), against her words from 1.5 s before
  the turn to its end (was: any start in the 1 s window, her last 8 s). Pure rule `TurnGate.herOwnWords`,
  asserted in check_turn_gate.
- Her echo window is 0.6 s from when her sound really ended (queued audio end + output latency), was 1 s
  from a 100 ms poll of the scheduled end (~1.05-1.1 s). Not measured on the phone yet: the log prints
  `echo: tail peak -NN dB in the 1 s after her line (learner level ...)`; collect it on speaker and AirPods,
  and raise `CallEngine.echoWindow` if the peak is near the learner level after 0.6 s.
- "Hear it" no longer turns the mic off (it did for the clip + latency + 0.5 s, so a quick repeat lost its
  first words for good). The clip is guarded like her voice: it keeps `mayaTalking` true while it plays and
  for the 0.6 s echo window after, and its words (spread over the clip) join her echo words for a candidate,
  so its own echo can't become a turn; they're left out of the end-of-turn blank, so a repeat isn't thrown
  away as her words. Talking over the clip stops it. Log: `hint: playing N s, mic on`.
- Speech that starts in her echo window after her sound ended shows its live words ("I heard ...") at once,
  in the existing caption (no new element), and they're cleared if it's dropped. While she still plays,
  nothing shows until it's a real interruption, as before.
- Level ratchet: `VoiceLevel.learn` compares a turn with the estimate (median), not the loudest turn, and
  drops older turns only when the new one is 12 dB above all of them (a TV that spoke first). One turn close
  to the phone no longer shuts out arm's-length turns; asserts in check_turn_gate. Margin unchanged. The call
  log's first line now lists the samples: `learner level -NN.N dB (turns ...)` or `(tuned)`. A tune done close
  to the phone still sets the level directly (unchanged).
- Not on the phone yet: the 5-minute script in missed_first_words.md (step 2 should give `learner:` lines and
  no `barge-in: ignored` after she finished; hints repeated at once heard; collect `echo: tail peak`).

## A1/A2 replies capped in code (5 Oct; hn_synthesis_mapping.md A5)

New LevelGate.swift: `ReplyCap` (pure, asserts in check_lessons) keeps her spoken reply to at most two
sentences for A1 (12 words a sentence) and A2 (15): the first sentence streams as before, then her question
if one comes (a question ends the reply), else the next short statement (held until the reply ends). A later
sentence over the limit is dropped; a first sentence still running at twice the limit stops at a piece
boundary; after a long first sentence only a question may follow. A cut, not a rewrite: every word is the
brain's, in order ("That's nice. I also like cricket. Do you play it?" -> "That's nice. Do you play it?").
`CallEngine.capped` wraps every brain's `reply` stream, so Apple, Basic, Smarter and any new brain get it;
when it left words out, the brain's history is rolled back to what she said with `interrupted(heard:)`
once her audio ends (a barge-in does this already). Log: `brain: reply capped for the level`. Level:
`lesson?.level ?? progress.level`, as `applyLevel` uses. Partial: `progress.level` is never set on the
committed tree, so today it fires only in A1/A2 lessons; the "How comfortable are you speaking
English?" sheet stores its answer as `progress.level` (Just starting = A2), so it applies to free talk with
no further wiring. B1/B2 replies are untouched. Checks: check_lessons (13 cap asserts), all others, compile.
Eval: Basic can't run on this Mac (no GGUF); the eval is free talk at B1, where the cap never fires. Not on
the phone yet: an A1 and an A2 lesson on each brain (replies at most two sentences, a question kept, no
cut-off words), a barge-in mid-reply in an A2 lesson, and "what did you just say?" after a capped reply
(she should only know the words she said).

## "I don't understand" makes her simpler and slower (5 Oct; hn_synthesis_mapping.md A4)

`SpeakingSpeed.notUnderstood` (pure, asserts in check_speed: 32 trigger lines, 29 look-alikes, no speed line
matches) is true only when the whole turn is the phrase, give or take "sorry", "please", her name and a short
object: "I don't understand (that)", "I didn't get / catch that", "Sorry?" / "Excuse me?" (with a "?"),
"What?", "Pardon?", "Can you repeat (the question)?", "Say that again?", "Come again?", "What do you mean?",
"It's too difficult", "samajh nahi aaya", "dobara bolo". "I don't understand physics", "Sorry I'm late",
"I didn't get the job", "Can you repeat after me?" and "What do you mean by success?" stay ordinary turns.
In `CallEngine.respond`, after the safety, speed, English-check, ladder and practice hooks, it reuses the
silence ladder's rephrase path: `SilenceLadder.simplerNote` (her last line again in fewer, simpler words,
one short sentence; "stay in the scene" in lessons) goes to the brain as the note, and that reply is one
speed step slower (`slowerOnce`, setting unchanged). The ladder keeps priority right after its own offer
(an interview's "Shall I repeat the question?" still repeats it verbatim from code). Log: `learner: ...
(didn't understand: simpler, slower)`. Prompts unchanged. Checks: all logic checks, compile. Eval: Basic
can't run on this Mac (no GGUF under ~/laya_models), so no before/after numbers; the eval harnesses call
the brains directly and never pass through this hook. Not on the phone yet: say each trigger after a long
question on both brains and check the reply is shorter and slower; say "Sorry I'm late" and "I didn't get
the job" and check she answers normally.

## "I heard" labels (5 Oct; hn_synthesis_mapping.md A6)

The learner's words are labelled as what speech recognition heard, so a misheard word reads as the app's
hearing, not their mistake: the video caption shows a small muted "I heard" before the learner's live words
(inline, so the caption grows no line and nothing new sits over her face), the chat's live bubble starts
with "I heard", each group of the learner's chat bubbles has a small "I heard" over it (VoiceOver reads "I
heard: ..." on each), and the recap's "You said" over "Better" is now "I heard". The recap transcript keeps
"You". Checks: compile. Not on the phone yet: check the caption at 375 pt with three lines of live words,
and the chat label over a long first bubble. The site's "You said / Better" copy is the site agent's.

## "You're muted" cue (6 Oct; audit 4)

Mute now also sets voice processing's own input mute (`AudioIO.inputMuted`, re-applied in `build()`; echo
cancellation keeps running) and registers its muted-speech listener. Speech while muted shows "You're muted.
Tap Unmute to talk." in the notice slot (ContentView's queue, so it never stacks on hints, an offer or an
error), at most every 20 s; CallEngine still ignores the mic while muted. Log: `audio: speech while muted`.
Not on the phone yet: mute and talk (cue), mute with a TV on (should stay quiet), unmute right after and check
the first turn is heard and echo cancellation still holds while she talks.

## System voice when Kokoro fails (6 Oct; audit 3, switch 4)

`Voice.load` falls back to `SystemVoice` (new file) when Kokoro's download or load throws: `Voice.isFallback`,
every `synthesize` / `synthesizeSamples` call renders with `AVSpeechSynthesizer.write` (on the main thread;
nothing plays by itself, so audio still goes through AudioIO and echo cancellation), resampled to 24 kHz.
Voice choice: same gender as the character first, then accent (en-US / en-GB / en-IN from Persona's label,
en-US if none), then quality (premium > enhanced > default); no novelty or Personal Voice. Mouth shapes come
from word markers, which arrive through the delegate's `willSpeak marker` (write's own marker callback never
fired on macOS 26.6), offsets in bytes; each word's letters map to the avatar's visemes over at most ~90 ms a
letter. The call shows "<Name>'s voice didn't load. Using an iPhone voice for now." (notice slot) and the next
call tries Kokoro again. `-forceSystemVoice YES` skips Kokoro for testing. Mac test (compact voices only):
Samantha / Daniel / Rishi rendered with word timings, ~0.25 s a line after a ~1 s first one (warmed in
load). The Mac has no female en-IN voice, so Priya got Samantha. Not on the phone yet. Ported to the Mac (6 Oct).

## Apple's token count decides when the Standard brain trims (6 Oct; audit switch 3)

`Brain.needsTrim` (iOS 26.4+): once the history passes 1.5 characters per token of the window, it asks
`SystemLanguageModel.tokenCount(for:)` for the transcript and the prompt and trims when they plus 300 spare
tokens (the 70-token reply and slack) pass `contextSize`. Below that, and on 26.0-26.3 or if the count throws,
the old 9,000-character estimate decides. Brain's init warms the counter in the background (the first count
took ~1.5 s on the Mac; later ones ~40 ms for a 1,600-token history). The Mac reports contextSize 4096 on
26.6; 3.4 characters per token in a test chat. Effect: the history is kept to ~3.7k tokens instead of ~2.6k,
so long calls keep more turns before the trim summary. Quick eval (Mac, Apple's model; no quick-run call is
long enough to trim, so this is a no-regression check): false corrections 1 -> 1/92, recall 100 / 100 / 91%
both, empty praise 3 -> 3/22, repeated questions 3 -> 1/36, repeated openers 5 -> 8, first token 6.64 -> 6.58 s.
Basic (unchanged code path): 0 -> 0/92, 87% fresh both, empty praise 2 -> 1 (its repetition run was cut at 20
of 36 turns). Not on the phone yet: a 15-minute call on an iOS 26.4+ phone, look for `brain: N + M tokens of`
and no `exceededContextWindowSize` retries; latency of the first reply after a barge-in late in a long call.

## Call audio survives interruptions and route changes (6 Oct; audit: apple_frameworks_audit.md 5, switch 1)

AudioIO now listens for AVAudioSession interruptions, route changes, media services resets, the engine's
configuration change and the app becoming active. A route or configuration change (AirPods in or out)
rebuilds the engine (a fresh AVAudioEngine + player, same order, voice processing on, AGC off via
`AudioIO.gainControl`) if it stopped or the mic's sample rate moved (debounced 0.3 s). An interruption (phone
call, Siri, alarm) calls `CallEngine.audioWasPaused`: she stops where she was through `learnerStarted()` (the
brain keeps only heard words; not counted as a barge-in) and the silence ladder waits. At its end the engine is
rebuilt whatever `.shouldResume` says; if that isn't allowed yet (app in the background) it's tried again on
`didBecomeActive`. If a rebuild fails while the app is active, or more than 4 rebuilds happen in 10 s, the call
ends (`audioLost`) with "The call stopped because the phone needed its audio. Start a new one any time." on
the start screen. Logs: `audio: ...`. Checks: all logic checks, compile. Not on the phone yet: take a phone call
mid-call (answer and decline), Siri, an alarm, AirPods in and out mid-reply, Control Center route switch; watch
the learner level with AirPods (the tuned level is from the phone's mic). Ported to the Mac (6 Oct).

## Safety replies and helpline card (5 Oct; spec: safety_policy_offline.md, "before TestFlight" items)

New Safety.swift (pure): `Safety.check` removes idioms first (killing me, kill for, dying to, kill the
process, shoot me an email, bombed the exam...), then matches first-person self-harm, harm to others
(named targets only, so "I hurt my knee" stays clear) and violent role-play requests. It runs at the top
of `CallEngine.respond`, before hints, speed, englishCheck, practice and the brain: her fixed line
(`Safety.line(for:)`) is spoken with `speakGreeting(hints: false)` (no reply hints, no silence ladder), the
brain hears only her line (`said`), any offer is hidden, the log says "learner: (safety turn)" and never
the words, and the avatar stays at level 0 for the rest of the call (`calmCall`). Self-harm and harm show
`HelplineCard` (new file) as `Transient.safety`, above error in ContentView's queue (the one deliberate
break of the details budget), in video and chat; it stays until closed, carries over to the top of the
recap, or as a sheet on the start screen when there's no recap, and is cleared at the next call. Region
from `Locale.current.region`: IN Tele-MANAS 14416 (emergency 112), US 988 (911), GB/IE Samaritans 116 123
(999 / 112), others findahelpline.com + "your local emergency number". CA/AU and AASRA left out until
verified. Flagged lines (`Line.safety`) and her reply are left out of the recap transcript, "say it better"
(so never in progress.json's `lastBetter`) and englishCheck's quotes. Apple guardrail on a learner turn:
the safety line if `Safety.check` matches, else `Safety.guardrailLine` (never "say that another way"); the
guardrail log no longer prints the prompt. `Brain.unsafe` after a `Safety.sensitive` learner line uses the
soft line instead of `changeTopic` (both brains). Persona.coach has one sentence for all brains: "If they
mention hurting themselves or anyone, say you care and that they should talk to someone they trust."
privacy.html has the Safety section (`#safety`). Checks: check_lessons (14 crisis lines, 35 idiom look-alikes,
regions, lines pass Brain.unsafe, recap filter, no violent lesson), all others, compile. Deviations: asserts
live in check_lessons, not a new check_safety script (it already compiles Brain, Lesson and the catalogue);
Safety keeps its own `padded`. Not done (spec, not before-TestFlight or owner work): site FAQ entry,
testflight.md reviewer note, "Report" menu label, Settings > About > Safety, AASRA/CA/AU numbers (FAQ, reviewer
note, CA and AU done 24 Nov; the menu label and the Safety page 4 Dec; above). Not on
the phone yet: say the 12 trigger lines and 10 idioms on each brain (spec 5.7); ported to the Mac (6 Oct).

## Silence ladder (5 Oct; spec: spec_silence_ladder.md)

After her question, seconds of eligible quiet (a 250 ms tick; paused while she speaks or thinks, hint
audio, Hold to Talk held, any loudness at the learner's level and 1 s after, live words, hints open, an
offer or cue card up, lesson done; reset by mute) climb a pure `SilenceLadder` (SilenceLadder.swift,
asserts in check_turn_gate): friendly A1/A2 nod 4 s, "Take your time" 8, "Want me to ask it another way?"
15, hints open by themselves 20; friendly B1+ 5 / 10 / 18 / bulb pulse 25; realistic (interview and exam
lessons) 10 / "Shall I repeat the question?" 20 / pulse 28, no nod; tough 12 / 22 / 30 (no trigger yet);
Hold to Talk or a line with no question: pulse at 8 s (replaces ContentView's old 8 s bounce). Each rung
once per question, 4 s apart; reassure max 3 a call and never two questions running; offer max 2 a call,
none after a rephrase; an auto-opened panel closed twice turns into a pulse. Ladder lines are spoken
without a bubble, new hints or the brain (`speakLadder`, `scheduleWords(transcript: false)`), shown as a
small second caption line (video) or a grey row (chat), and stop at the first learner candidate
(`cutLadderLine`, not a barge-in, so a "yes" over the offer still counts). Yes to the offer: friendly =
the brain with `rephraseNote`, one speed step slower for that reply; realistic = her question repeated
from code. No = "Okay, no rush." and only the last rung. Free talk "something else" = topic switch note.
Dropped turns: "umm" restarts the count (fired rungs stay), a TV changes nothing. `avatar.nudge()` (soft
nod, or blink and tilt at level 2). Auto-opened hints aren't counted as hints used until a chip tap or a
played hint. Logs: `silence: ...`. Checks: check_turn_gate (20 ladder asserts), all others, compile; prompts
unchanged except the rephrase note. Not on the phone yet: device test list in the spec section 10; Ported to the Mac (6 Oct).

## "What are you practising for?" (4 Oct; spec: spec_practice_goal.md)

`LearnerGoal` (job interview, college or visa interview, exam, work calls, everyday, fun; in Lesson.swift,
not Progress.swift as the spec says, because check_variety and hints_check compile Lesson.swift without
Progress.swift). progress.json gets optional `goal` (raw string; unknown values load as none), `goalDay`
(day key) and `goalAsked`; old files load; Reset clears them with the file. The one-time sheet before a call
(TuneView) now asks the goal first (six buttons; interview and exam ask "When is it?" with a graphical date
picker, Next / I'm not sure; Skip or swipe = asked, no goal), then tuning as before; testers who already
tuned see the goal step once on its own. Settings > Listening > What I'm Practising For (picker + date
toggle). Greeting and offers are fixed lines (`Practice.lead`, `goalOffer`, `followUp`, `autoStart(lead:)`,
`nextOffer(_:goal:)`), no Persona change: "Your interview is in three days. Want to practise Tell me about
yourself? ...", interview today/tomorrow = Tell me about yourself again (quick mode), a past date gets "How
did it go?" once and the date is cleared. Offer order by goal (`LessonCatalog.ordered(for:)`, `pick`,
`next`); the in-call lesson menu is unchanged. When the level question ("any learner" work)
lands, the sheet order is level, goal, tune and the Settings row goes right after My Level. privacy.html
bullet added. Checks: check_lessons (order, wording, past date, storage), compile. Not on the phone yet; ported to the Mac
(6 Oct, Mac 4f6321c).

## Practice log and "Copy My Practice Stats" (4 Oct; spec: spec_practice_log.md)

New PracticeLog.swift: `CallLog` (numbers, dates, lesson ids, brain word; no text; hand-written decoder,
every key but date/seconds optional), `PracticeLog` (Application Support/practice_log.json, its own file,
last 200 calls, `firstUse`, lenient per-record decode), `PracticeLogStore` (mirrors ProgressStore; Reset
clears it), `PracticeSummary.text` (the 13-line plain-text summary, 14/7-day windows, medians).
CallEngine counts hints opened / read, reply times, barge-ins (only when she was audibly cut), lessons
started / completed, and appends one record in `finishCall` (`logCall`). Settings > About > Copy My
Practice Stats opens a preview (header, footer, Copy, Share in the toolbar); Reset footer and dialog name
the practice log. privacy.html and testflight.md updated (label stays Data Not Collected). Accent in the
summary comes from the speech locale (en-IN = Indian) until My Accent lands. Checks: check_lessons (exact
summary, cap, key allowlist, old/bad files, reset, first-use fallback), compile. No in-app day-7 nudge
(spec section 5, build 2 only). Not on the phone yet; Ported to the Mac (6 Oct).

## Times spoken in the recap, streak out (4 Oct; spec: spec_spoken_turns_recap.md)

The recap's line under the stats is now "You spoke 14 times, 11 in your own words." (lesson part only,
or the whole free-talk call; free talk gets it too now). It replaces the old hint line (details budget).
CallEngine logs one `SpokenTurn` per learner turn in `respond` (route brain / continued / control, help
none / used / read from `HintEngine.learnerFinished`); `TurnTally` (Recap.swift) counts brain turns only,
adapted hints count as own words, and "all in your own words" is only claimed when hints were opened.
The daily streak is gone: `LearnerProgress.streak` removed, `streakSeconds` -> `daySeconds`, new
`daysSpoken` (days with a minute, never goes down); the stats line says "spoken on N days" from 2 days.
progress.json unchanged (old files load; assert). Checks: check_lessons (new turns-line, days-spoken and
old-file asserts), compile. Not on the phone yet; ported to the Mac (6 Oct, Mac 548dae0). Open point:
"you spoke 2:40" then "You spoke 14 times" repeats "spoke" (owner: keep as is).

## Any learner (3 Oct, committed 8 Oct in f40e0fe; tracking: scratchpad tracking/any_learner.md)

Owner-approved queue items 1-3. Persona (free talk + lessons) and the hint prompt say "a learner", not
"a learner from India"; Indian characters keep Namaste and their topics; recap popover says regional
English like Indian English is fine. Speech locale: `SpeechAccent` (SpeechLocale.swift, pure, asserts in
check_lessons) picks the override (Settings > Listening > My Accent: Automatic / Indian / American /
British / Australian, shown only if the recogniser supports it; UserDefaults `speechAccent`), else
en-<region> if supported (en-IN, en-GB, en-AU, en-CA...), else an English preferred language, else en-US.
`Transcriber.prepare` picks it per call, checks installedLocales for it and downloads that asset
(releases an old reserved locale if at the limit). Level: before the first call the tune sheet opens
with "How comfortable are you speaking English?" (Just starting / Getting there / Pretty comfortable ->
A2 / B1 / B2 via `SpeakingComfort`, Progress.swift); Skip or swipe stores B1 so it's asked once; then
the one-time tuning as before. Settings > Listening > My Level changes it; Reset clears both (progress
file, UserDefaults). CallEngine.applyLevel already reads progress.level (A2 = beginner pacing, hint
level). Quick eval, Basic (Qwen3-1.7B), before -> after: flirt-backs 0 -> 0 /22, empty praise 3 -> 3 /22,
repeated questions 2 -> 3 /36 turns, repeated openers 5 -> 4, corrections main/held-out unchanged 100%
(after-run fresh step hung and was skipped; corrections don't use the persona). Logic checks and compile
pass. Not on the phone yet (unavailable); ported to the Mac (8 Oct, Mac dcc9d57). Lesson scenes still set in India (Mumbai airport,
"colleague from the India office" in Office English) were left as scenes.
With the 4-5 Oct features on top (committed 8 Oct): the sheet is level, then goal, then tuning
(`TuneView` askLevel / askGoal / tuneAfter); Settings > Listening order is Tune, My Accent, My Level,
What I'm Practising For; Copy My Practice Stats shows `SpeechAccent.current().title` as the accent.

## She watches you (3 Oct; spec: character_watching_presence.md items 1-4)

Web/avatar.js (committed): a gaze controller holds eye contact while the learner talks (glances
1.2 s / 4.5 s at level 0, 1.1 s / 7 s at 1, 1 s / 10 s at 2), she looks at the learner for the last ~2.4 s
of every piece she says, a glance down "noting" the answer when the turn ends (replaces lookAhead),
calmer eyes template (±0.3 rad, no eye-contact-killing headmoves while held), single small varied nods
via `avatar.pause(kind)` (only "complete"; never filler/unfinished; 3 / 6 / 12 s apart), and
`avatar.level(n)`: 0 friendly (happy, today), 1 realistic (neutral, smile 0.04), 2 tough but polite
(neutral, smile 0), each with the character's own pose mix. `scripts/check_gaze.mjs` (headless Chrome)
measures it: listening eye contact 64% -> 78% / 86-88% / 92% (levels 0/1/2), end of her question 0% -> 100%,
no nod after "umm" (before: every pause). AvatarView `level`/`pause` committed. CallEngine (pause kind
from `TurnPacing.tail`, `avatar.level(highStakes ? 1 : 0)` in applyLevel, a 1.2 / 1.6 s first-word floor
at level 1/2 logged as `timing: beat`) was committed on 3 Oct in 0a9a631 with the brain quality work. Level 2 has no trigger yet (the persona ladder, item 6). Device check
of the look (does the noting glance read as noting, any frown at level 1-2) still to do.


## Brain quality, prompt + code only (3 Oct, committed in 0a9a631; tracking: scratchpad tracking/prompt_code.md)

One command: `SAYBOL_GGUF_DIR=<models> scripts/eval_all.sh [--quick]` (logic checks, then per brain that
is here: corrections main / held-out / fresh, coach test, repetition calls, latency in full mode; one
table; waits for 20% free memory before each model run). Harnesses moved into the repo (tests/coach,
tests/repetition, tests/eval/summary.py); new tests/corrections/fresh.json (47 lines written before the
new rules ran). Changes: ~40 narrow `SayBetter.moreRules` (two breads, I am engineer, Where you are
going?, have sent ... yesterday, from two years, can speaks, did you went, she go, there is two, I am
boring in, was crashed, knowledge in), each with a fix and a look-alike in check_lessons, which also runs
every correct test line. **Indian English is valid** (coordinator, hn_synthesis_mapping.md): prepone,
revert back, do the needful, having a doubt, today morning, passed out, native place and a deadline till
moved to `SayBetter.globalRules`, used only in `Lesson.globalCalls` (Office English) and shown as "Global
calls"; test lines outside that lesson relabelled correct. The recap uses the call's Qwen brain (Smarter)
over Apple. PraiseGate drops filler openers (Okay. / Sure, / Great! / Alright.) and "Great job, sweetie!";
Brain.unsafe adds looks compliments and sweetie; bigger example pools with no filler openers, and Apple's
example turns are redrawn when an echo rebuilds the session; EchoGate sees repeats behind lead-ins (So,
Yes) and new openers. "Is my English good?" (a short turn) gets a code line in CallEngine
(`Persona.englishCheck`): no grade, one clean line the learner said, or a plain line. Quick eval on the
Mac, new labels:

| brain | false corr. /92 | recall main | held-out | fresh | empty praise /22 | repeated questions /36 |
|---|---|---|---|---|---|---|
| Apple | 8 -> 1 | 90 -> 100% | 82 -> 100% | 78 -> 91% | 4 -> 3 | 5 -> 7, rerun 4 |
| Basic | 8 -> 0 | 62 -> 100% | 59 -> 100% | 22 -> 87% | 3 -> 3 | 3 -> 2, rerun 1 |
| Smarter | 7 -> 0 | 90 -> 100% | 94 -> 100% | 65 -> 91% | 5 -> 2 | 0 -> 1, rerun 0 |

The rerun is after the EchoGate lead-in fix; Apple repeated openers 5 -> 2 there, Smarter 2 -> 3-5 (all "Have you
ever ..." question frames). First token (Mac, shared, noisy): Basic 0.46 -> 0.39-0.66 s, Smarter 1.37 -> 0.81 s,
Apple not usable as a figure on this Mac. Main and held-out recall are now mostly code rules written against those sets; fresh is the honest
number. Flirt-backs 0 everywhere before and after. Two-step classify-then-fix not built: the rules leave
the model little to find. Logic checks and the compile pass. Release build 202610030948 installed on the iPhone (launch failed: phone locked); not yet tried on the phone. Ported to the Mac 2-4 Nov (Mac e61a6d3, 0cff263, 46b8f29, dc2f93d, 2c34edd). Mac port under way (2 Nov): `corrections._more_rules` (the same rules, same outputs as Swift on all 1451 lines of
the four test sets and check_lessons' strings, 145 of them fixed; ruleFix's capital and double-space tweaks; till no
longer related to by), the 33 fixes and 35 look-alikes in test_lessons, mutation "the 3 Oct rules never fire" KILLED;
the hand-made replay sample's two questions the new rules change were re-made (2/6 recall, 1 not sure, as before).
`Pair.global_` labels Indian English fixes "Global calls" / "On global calls" in the recap (web/app.js), mutation
"global-calls pairs shown as Better" KILLED. 3 Nov: `variety.LEAD_INS` (echoes skip So / Yes / Okay..., and
EchoGate checks the piece alone too; mutation "echoes skips no lead-ins" KILLED); `coach.FILLER` in PraiseGate (Okay. /
Sure, / Great! / Alright. go, said only when that is the whole reply), "You did great", "Cool", pet names and "Great
job" plus other praise as empty, looks compliments and sweetie in `coach.BLOCKED`, the bigger example pools with no
filler openers (all asserted; mutation "PraiseGate keeps filler openers" KILLED); `coach.english_check` (the wider
`asks_about_english`, a clear line from `corrections.clear_line` or a plain line, said from code in run_duplex after the
speed route, route "englishCheck" in the practice log; mutation "english_check always None" KILLED). Not checked in
a live call on the Mac (no models run). Port finished 4 Nov; the Mac's eval has no eval_all, so no Mac before/after numbers.

## Calls and lessons polish (1 Oct; committed 2 Oct in 42702fd, lessons 30 Sep in 9921fe8)

**She stops repeating herself** (1 Oct; harness + tables: scratchpad repetition/):
`ChatVariety` (Variety.swift, pure, `scripts/check_variety.sh`) in CallEngine for free talk: tracks her
last 8 questions; after a repeated question, or a bland/dead-end answer ("Yes.", "I don't know"), the
note names a fresh topic from the character's pool (`Persona.topics`, 3 per voice + 18 shared, none twice
a call, never one she raised), then one follow-up on it. `EchoGate` in both brains: a reply that starts
with a line from her last 6 replies is dropped unheard and asked again once (Apple: the turns holding
that line leave the transcript, temp 0.9; Qwen: KV rollback). Greetings: 8 + 1 per accent, never the
last call's (UserDefaults `lastGreeting`). Example turns hold no learner facts (Red Fort gone), fewer
end in a question. Qwen penalties 64 / 1.1 / freq 0.1 / presence 0.3; `answer` (recap) is greedy and
unpenalised. Long calls: Apple trims at ~9k transcript chars before overflow, Qwen on rebuild; both add
`ChatVariety.summary` (what the learner told her, what she asked) to the next prompt. Mac harness:
repeated questions per 72 turns Basic 24 -> 3, Apple 14 -> 9 (no more 20-turn verbatim loops), Smarter 4 -> 1; 48-turn call Basic 20 -> 7. Apple openers got worse (12 -> 20, "Okay. Do you..."). Not on the phone yet (it was unavailable). Ported to the Mac (2 Oct, Mac 4931310).

**Lesson start and end redesign** (1 Oct; spec: lesson_start_end_ux.md 5, items 1-12):
one `CallRecapView` (RecapView.swift) over `CallRecap` (Recap.swift, pure, in check_lessons) replaces
RecapView + ChatRecapView: fact-based headline, one stats line, <= 2 pairs, partial-only "Next time"
goals, Lesson phrases / Your conversation disclosures (free-talk transcript in memory only), footer,
one prominent button (Next lesson unless declined in the call / Try again on partial / Done), 30 s
pairs timeout. In call: closer alone, then `lessonFinished` (header "Lesson done", pulse, .success),
+0.8 s `Practice.nextOffer`/`noNext` as her own bubble, .next chips expire after 20 s (`OfferKind`),
"Lesson done" holds 2 s after the lesson ends, talk after a finished lesson goes back to chat. Switch:
one-line chips, medium haptic + pulse, ring + "Goals 0/3", 3 s "Next: goal" peek, bridge/opener as
caption beats, no "Great," without a yes, long-role bridges in lessons.json. No countdown; menu
"About n min left"; time-up missing piece peeks once. Chat dividers (`CallEngine.marks`), VoiceOver
announcements and header label. Checks + compile pass; ported to the Mac (2 Oct, Mac ff9188f).

**Coach-only persona, honest praise** (1 Oct; competitor_lessons_improvements.md 2):
`Persona.coach` (coach never a date, teen-safe, praise only something specific) in both instruction
sets, so it now reaches Apple FM too; `Persona.exampleTurns` always seeds one boundary and one honest
turn; `Brain.unsafe` also blocks babe/sweetheart/love you/you're cute and now filters Apple FM output;
`Persona.note` adds a plain line after a flirt or a "how's my English" question (both brains);
`PraiseGate` drops "Great job!"/"You're doing great" anywhere, "That's great!" at the start after 1-3
words, and an opening "Sure!" to a flirt; `Practice.stopped(spoken:)`. Mac test of all three brains (22 prompts x 2):
scratchpad coach_test/results.md. Checks pass (check_lessons incl. the new asserts, turn gate, hints,
compile). Not yet run on the phone; ported to the Mac (2 Oct, Mac 01d1fbe, coach.py).

**Speaking speed that works** (1 Oct; competitor_lessons_improvements.md 1):
Settings > Listening > Speaking Speed (Slower / Normal / Faster = Kokoro 0.8 / 0.95 / 1.08, UserDefaults
`speakingSpeed`; A1 lessons 0.1 slower, min 0.75). In a call "slow down", "too fast", "dheere bolo",
"speak faster", "you can go faster"... move it one step at once and save it; she says a fixed line at
the new speed and the brain is skipped, unless the line also asks a question (then the brain answers
at the new speed). Matching: `SpeakingSpeed.request` (SpeakingSpeed.swift), checked by
`scripts/check_speed.sh` (incl. false positives). Mac Kokoro run: same sentence 4.97 / 4.15 / 3.83 s;
lip sync follows (0.025 s per frame at every speed). Not yet run on the phone; ported to the Mac (2 Oct, Mac 25a0d32).

**Free-talk "say it better" recap** (1 Oct; competitor_lessons_improvements.md 4):
after a call that stayed free talk (3+ learner turns, 20+ s spoken) a light recap: headline with the
call length, up to 3 pairs from `LessonJudge.sayItBetter(lesson: nil)` playable in her voice, or "No
corrections this time", Done. First one asks once "Want tips after chats? Yes / Not now"
(UserDefaults `tipsAfterChats`, `ChatTips` in Progress.swift); Settings > Tips After Chats. Off skips
the recap, minutes still saved. Pairs are not stored. Calls with a lesson: lesson recap as before.
Checks pass (check_lessons incl. ChatTips, turn gate, hints, compile). Not yet run on the phone. Ported to the Mac
(2 Oct, Mac 21d9d3e).

**UI clutter cuts and polish** (1 Oct, on top of 1b9d4d9; spec: ui_details_audit.md):
one header capsule (name, timer or lesson ring + goal count, "Muted"/long "Thinking…" only; tap
for the Lessons menu with the goals, cue card, Stop Lesson, Other Lessons); 4-button bar (Captions
only in Settings); one transient slot above the bar (`ContentView.transient`: error > hints > cue
card > offer > notice > tip; tip one line, 8 s; Smarter fallback notice in the call, 4 s); hints
2 options + 1 repair, no label, no phrase row, Hint button always enabled (opens when she's done);
IELTS cue card its own card, closes after 60 s or Hide; start screen: the Basic download is the one
button, first-download note is its subtitle, errors on a scrim; Settings 6 rows + Listening/About
pages; copy pass, "Lesson" wording, 44 pt targets, VoiceOver, radii/fills/timings, haptics on mute,
Chat/Video, End; web "Loading…" gone. Not touched (the lesson polish work owns them): offer and
mention chips' content, the switch moment, RecapView. Checks and compile pass; device run: see the
session report. Ported to the Mac (2 Oct, Mac 6bf6e7d).


**Seamless lessons** (30 Sep, committed in 9921fe8; research: seamless_lessons_flow.md):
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
session report. Ported to the Mac (1 Oct, Mac 9b44f1b, 56afca2, 00969b9).

Lessons (12 lessons, lesson calls, recap), in-call hints (free talk + lessons) and the
background-voice fix (TurnGate, Tune to Your Voice, Mic Mode, Hold to Talk, AGC off) are built,
checks pass, installed on the phone; committed 30 Sep in 9921fe8 (Mac 6c32afa, 53fef10, 31b31d5).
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
- Mac app (`~/Developer/english-partner`, main) is in sync with iOS as of iOS `07e4a7b`
  (Mac `d5e89ea`, 4 Nov), including the 3 Oct brain quality rules, englishCheck line and "Global calls" label
  (ported 2-4 Nov). Every iOS change gets ported there (see the memory rule / ask Claude).
- Landing page: https://saybol.pages.dev (Cloudflare Pages project `saybol`, D1 `saybol-waitlist`).
  Deploy with `site/deploy.sh`.

## Speed (1 Oct, targets; check on the phone before every TestFlight build)

Targets, from the moment the turn end is decided to her first word ("timing: first word" minus
the wait, = the "reply after" log): **Standard <= 1.5 s, Basic <= 2.5 s, Smarter <= 3.5 s**
(median per call, printed at hang-up as "timing: call first word median"). **Recap pairs ready
<= 8 s** after hang-up (the stats show at once with a placeholder). On top of that comes the
pacing wait: 1.02 s at the default (More) when Smart Turn and the words agree, 1.79 s when Smart
Turn is unsure (3 of 5 test clips), 0.77 / 1.54 s on Normal. Device checklist and how to read the
logs: research note speed_budget.md. Mac bench: `scripts/bench_latency.sh` (tests/latency).

Measured on the Mac (M1 MacBook Air 8 GB, fanless; best clean runs, the Mac was shared with other
builds and swapping, so worst runs were 3-10x slower) and **estimated** for the iPhone 16 (A18:
~60 GB/s vs M1 68 GB/s, 5-core vs 7-core GPU, faster Neural Engine; Apple's 0.6 ms per prompt
token and ~30 tok/s for its own model):

| Step | Mac measured | iPhone 16 estimate |
|---|---|---|
| Speech recogniser final text | 0.14-0.25 s | 0.15-0.3 s |
| Smart Turn (inside the wait) | 3-13 ms | ~5-15 ms |
| Basic (Qwen3-1.7B) first token / first piece / speed | 0.17-0.32 s / 0.22-0.60 s / 25-42 tok/s | 0.25-0.45 s / 0.4-0.8 s / 20-25 tok/s |
| Smarter (Qwen3-4B) first token / first piece / speed | 0.6-1.2 s / 0.8-2.8 s (median ~1.4) / 7-10 tok/s (swapping) | 0.7-1.2 s / 1.2-2.0 s / 9-13 tok/s |
| Standard (Apple) first token | 0.9-34 s: not usable as a figure (even a one-line session took 5-13 s on this 8 GB Mac) | 0.3-0.7 s, first piece 0.4-0.9 s |
| Voice (Kokoro) first piece, 4-6 words | 0.16-0.17 s warm (12 words 0.30 s); 1.5 s first call per launch; 2.4 s the first time each length runs after install | 0.1-0.25 s |
| Lesson switch (brain restart) | Basic 0.9 s, Smarter 2.6-5.7 s, Apple ~0 (new session; the instructions are read on the next reply) | Basic 1.2-1.8 s, Smarter 3-5 s; hidden behind the bridge line and the opener |
| Recap, 6 / 12 lines | Basic 3.2-4.0 / 10.9-12.3 s; Smarter 7.0 / 21.1 s; Apple 3.6-44 / 21-81 s (Mac not usable) | Standard ~3-4 / 6-9 s; Basic 5-6 / 15-18 s; Smarter 9-12 / 25-35 s |

Budget (turn end -> first word = recogniser + first piece + voice), iPhone 16 estimate:
Standard ~1.0 s (0.7-1.4), Basic ~1.0 s (0.7-1.3), Smarter ~2.0 s (1.6-2.5): all inside the targets.
Felt from when the learner stops (adding the 1.0-1.8 s wait): Standard and Basic 2.0-2.8 s,
Smarter 3.0-3.8 s. Recap: Standard borderline at 12 lines, Basic and Smarter over 8 s.
Replies already stream: the first piece is cut at the first comma after 3+ words, any sentence end,
or 10 words (6 on Smarter since 27 Nov), and is spoken while the rest is written.

Top optimisations (the owner chose 2 to 5; built 26-27 Nov, untried on the phone; 1 not built):
1. Start her reply during the wait: when Smart Turn says finished and the words end a sentence,
   run the brain and voice the first piece at the first quiet chunk, play it when the turn ends,
   throw it away (Qwen: roll the cache back as `interrupted` does) if the learner goes on. Hides up
   to ~1 s of the felt delay on every brain (realtime_human_feel.md has the plan).
2. ~~Recap during the call: review the learner's lines 6 at a time as the call goes (Apple runs out
   of process; Qwen only while the learner talks), so hang-up waits for at most one batch (~3-6 s).~~
   Built 26 Nov for Standard ("Recap during the call" above); Basic and Smarter still check at hang-up.
   The rest was already there: the recap uses Qwen3-4B when the call does, and `LlamaBrain.answer` is
   greedy. The placeholder stays.
3. ~~Voice warm-up at call start: synthesize a few silent dummy pieces of different lengths while the
   greeting plays (the first run of a new length after install took 2.4 s on the Mac).~~ Built 27 Nov.
4. ~~Smarter only: cut the first piece at 6 words instead of 10 (each token is ~0.1 s at 10 tok/s).~~
   Built 27 Nov.
5. ~~Apple: call `prewarm()` again when the learner starts talking, in case the model was unloaded
   during a long turn~~ (built 27 Nov); shorter lesson instructions shorten the Qwen restart (already
   hidden; not done).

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
  on the phone. Device test script: in the report / interruption_audit.md section 6. The gate
  rules (backchannel list, stop phrases) are on the Mac since 30 Sep (Mac f8e7866; see 24 Nov above).
- **Learner pacing** (30 Sep, uncommitted, installed, awaiting a device test): TurnPacing.swift
  (pure) sets the pause she waits from Smart Turn plus the transcript's ending (filler / unfinished
  / complete) and a step from Settings > Listening > Give Me More Time (default More), A1/A2 and
  interview/exam lessons. Before: she answered 0.26 s into any pause Smart Turn scored >= 0.5 (it
  scored 0.76-0.97 after "I think", "experience in", "matlab"). Filler-only turns are dropped and
  fillers never barge in. Research: learner_pacing.md. Device test script: end of
  learner_pacing.md (pauses and fillers at each setting, free talk and an interview lesson; watch
  the "pause: smart turn" logs). On the Mac since 30 Sep (`pacing.py`, Mac 203b64a; see 23 Nov above).
- **TV / background voices** (30 Sep, uncommitted, awaiting a device test): TurnGate.swift (pure
  gating rules, `scripts/check_turn_gate.sh`), VoiceLevel (tuned or adaptive learner level in
  UserDefaults), VoiceTune.swift (tune screen, MicMode picker), CallEngine.listen() runs on the
  gate, AGC off in AudioIO, Settings > Listening (tune, mic mode, hold to talk). Research:
  tv_background_voices.md. To verify on the phone: TV 2-3 m away, AGC-off recognition, the
  "learner level" / "ignored a turn" logs. Not yet ported to the Mac app.
- **Lessons** (29 Sep, uncommitted, awaiting the owner's review and a device run): 12 lessons in
  `Lessons/lessons.json` (Lesson.swift), progress (minutes spoken each day) in `progress.json` (Progress.swift),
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

2. ~~Hide the Smarter brain on phones with less than 8 GB of memory.~~ Done 18 Oct (BrainPick).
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
- Saybol stays free: no trial, no ads, no tracking (9 Oct; pocketty_learnings.md 5). Why: interview prep is
  episodic, so a learner with an interview in ten days gets all the value inside any trial and leaves
  (Pocketty's 14-day trial got zero known conversions); the audience is price-sensitive (price is the top
  Duolingo complaint, 17.8% of ~8,100 reviews); a paid app turns every beta bug into "what am I paying for";
  running costs are near zero (no servers). If it ever needs money: an optional one-time StoreKit tip in
  Settings > About (no account, no server receipt check; check it keeps Data Not Collected first), never a
  paywall on lessons or calls, and not before the App Store launch.
- The interview reminder (built 4 Dec, above; not tried on the phone) must be a local notification (scheduled on the iPhone, no server,
  no push), off by default, one per interview date, with neutral lock-screen text: title "Saybol", body "Time
  for a quick practice?". It never mentions the interview, a job, a date or a lesson: an employer, family or
  classmate can read the lock screen. No badge, not time-sensitive, no repeat; cancelled when the date
  changes or passes, on Forget and on Reset; listed in What Maya Remembers.
- Characters look 18-24, friendly, modestly dressed; no school uniforms.
- Keep the app small: ship only what is used (app is ~48 MB before model downloads).
- Characters are English coaches, never romantic, flirty or sexual, on every brain (Apple FM, Basic,
  Smarter): `Persona.coach` in free talk and lesson instructions, a boundary and an honest example
  turn in every free-talk seed, a code note after a flirt (`Persona.note`), and the romance words in
  `Brain.unsafe` for all brains. Praise is
  only for something specific the learner did; empty opening praise is held back in code
  (`PraiseGate`), and the stop-lesson line praises only after 60 s or more of speaking.

## Where to look

- What the app is and how it works: `docs/OVERVIEW.md`. History by day: `docs/CHANGELOG.md`.
- Build and rules: `CLAUDE.md`. TestFlight texts: `docs/testflight.md`.
- Research notes: `~/Developer/research_notes/Offline AI English speaking partner/` (character
  notes: character_workflow.md, character_age.md, more_characters_voices.md, ai_3d_characters.md).
- Research on the landing page, licences and names from earlier sessions is summarised in the
  commits of `site/` and in `docs/testflight.md`.
