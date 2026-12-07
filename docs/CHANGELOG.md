# Changelog

What changed, by day, in plain words. Newest first. Add to this when you commit something
people would notice (the full list is `git log`).

## 7 Dec 2026

- The helpline card says "Free, any time of day." only for the lines we know are free (India, US, UK, Ireland).
  For Canada and Australia it says "Any time of day." On the Mac too.
- The site's safety answer and the TestFlight reviewer note now say what the Safety page says: your words in
  those moments aren't saved or sent, and the practice log on your phone keeps one number.
- More of the turn-taking checks are shown to fail when the code is broken (pacing, backchannels, stop words).

## 5 Dec 2026

- Mac: Settings > About has a Safety page too, with the same text and helpline card.
- The Safety page and the privacy page now say plainly that the practice log keeps a count of safety replies
  (a number, never your words).
- The READMEs and the status file are brought up to date with everything since 21 Nov.

## 4 Dec 2026

- New, off unless you turn it on: under your interview or exam date (Settings > Listening > What I'm
  Practising For), "Remind me the day before". One notification the evening before, set on your iPhone; no
  server sends it. It says only "Time for a quick practice?", so your lock screen never mentions an interview.
  Changing the date, Forget Everything About Me and Reset cancel it. Not on the Mac.
- Settings > About > Safety says what happens if something serious comes up in a call, with the helpline card
  for your country.
- The chat menu item for reporting a reply is now called Report This Reply.
- None of these tried on the phone yet.

## 1 Dec 2026

- When you clearly said something and no words came through, Maya now says "Sorry, I missed that. Can you say it
  again?" instead of waiting in silence. Never twice in a row, and not for a TV or a voice across the room.
- New setting, Listening > Call Length (Off, 5, 10 or 15 minutes; Off unless you choose): in a chat she says
  goodbye near the time and the call ends with the usual tips. Lessons keep their own time. If you keep
  talking over her goodbye, the call carries on.
- Both are on the Mac too. Not tried on the phone yet.

## 30 Nov 2026

- After a call where you spoke enough, the tips page can show your speaking pace ("About 95 words a minute while
  you were speaking"), when there is no other note to show.
- A third hand-drawn tip, shown once: after your first call, a circle round the gear says where to see what
  Maya remembers about you. Only when she remembers something.
- Both are on the Mac too. Not tried on the phone yet.

## 27 Nov 2026

- Three small speed changes, none tried on the phone yet: Maya's voice gets ready for short and long lines while
  she greets you, the Smarter brain starts speaking after six words instead of ten, and the Standard brain is
  woken again when you start talking. Mac: Qwen3 4B also starts speaking after six words.

## 26 Nov 2026

- With the Standard brain, the tips after a call are ready sooner: your lines are checked a few at a time while
  the call is still going, so hanging up waits only for the last ones. The tips themselves are chosen the same
  way as before. Basic and Smarter still check after the call. Mac: the same, while you are talking. Not tried
  on the phone yet.

## 24 Nov 2026

- The helpline card now has numbers for Canada (9-8-8) and Australia (Lifeline 13 11 14), on the iPhone and the
  Mac. The website's FAQ says what happens if you say something worrying to her.

## 20 Nov 2026

- For development: the README explains how to mark a build that works on the phone and trace a turn-taking
  problem back to the commit that caused it. The Mac README now covers the recap's reuse of earlier checks,
  hand-written lesson questions, and the Global calls labels it already had.

## 19 Nov 2026

- For development: a build confirmed good on the phone can be tagged, and a turn-taking problem can then be
  traced back to the commit that caused it without the phone.
- Mac: lessons with hand-written questions nudge Maya to the next one and tick goals by their words, as on the
  iPhone.

## 18 Nov 2026

- In a lesson with hand-written questions, Maya is nudged to ask the next one you haven't had yet, and an answer
  that uses its words ticks the goal straight away. Lessons without them work as before (none have them yet).
- Mac: the recap reuses its earlier checks of lines you say again, What Maya Remembers counts them, and Forget
  deletes them, as on the iPhone.

## 17 Nov 2026

- What Maya Remembers shows how many lines the recap has already checked, and Forget Everything About Me
  deletes them; the privacy page says what is kept (a code for each line, not the words, and the fix you saw).

## 16 Nov 2026

- When you say the same line in a later call (your self-introduction, say), the recap reuses the check it
  already made instead of asking the brain again, so it's ready sooner. Only exact repeats count, and changing
  the brain or an app update to the rules starts it fresh.

## 13 Nov 2026

- For testing: the Smarter and Basic brains can be held to the recap's exact answer format with a grammar,
  so no line loses its check to an answer that can't be read. It's off until it has been measured.

## 12 Nov 2026

- Mac: lessons can carry the same hand-written questions, hints and simpler lines as the iPhone.
- For lesson writers: a script drafts questions for a lesson for a person to edit and approve.

## 11 Nov 2026

- Lessons can now carry hand-written questions with their own hints and a simpler way to ask; when Maya asks
  one, the hints are those, and "I don't understand" gets the simpler version straight away. No lesson has
  them yet.

## 10 Nov 2026

- In free talk Maya no longer corrects your grammar in the middle of the call (the recap does that after it),
  and she no longer makes up a hometown, parents or a pet when you ask about her life. Same on the Mac, which
  also keeps replies to three sentences past the beginner levels.

## 9 Nov 2026

- Maya keeps her replies to at most three sentences when you're past the beginner levels (her question stays
  as the last one), instead of sometimes talking for a paragraph.

## 6 Nov 2026

- Mac: when Whisper's own confidence is low for a third of what you said, the recap now says less; the cut-off
  was chosen from accent recordings so that Kenyan and Nigerian speech it often mishears counts, and Indian,
  British and American speech doesn't.

## 5 Nov 2026

- After a call the phone's recogniser was unsure about (for example a strong accent it mishears as other real
  words), the recap now says less, as it already did when the words came out garbled. Same on the Mac when
  Whisper does the listening.

## 4 Nov 2026

- The recap keeps a right fix like "I am working here since two years." -> "I have been working here for two
  years." when the brain makes it (it was thrown away as changing the meaning). Same on the Mac.
- Mac: capturing a call for testing also keeps its record of how turns were decided, when that's switched on.

## 3 Nov 2026

- Mac: Maya no longer starts replies with "Okay." or "Sure,", doesn't call you sweetie or praise your looks,
  catches herself repeating a question behind "So," or "Yes.", and answers "Is my English good?" honestly with
  one thing you said clearly, like the iPhone.

## 2 Nov 2026

- For testing: capturing a call from the iPhone now also saves the record of how its turns were decided
  (development builds only; numbers, never words).
- Mac: the recap fixes the same common mistakes as the iPhone ("I am engineer", "Where you are going?",
  "He can speaks", "There is two shops"...), and in the Office English for global calls lesson an Indian
  English line's suggestion is labelled "Global calls" instead of "Better".

## 31 Oct 2026

- For testing: development builds on the iPhone and the Mac can save a record of how each call's turns were
  decided (numbers only, never words), and a check replays such records through the current code to catch a
  change that would cut an answer short, split it in two or miss a soft voice. Three made-up records cover those.

## 29 Oct 2026

- The recap no longer throws away a right fix for a made-up past tense: "I buyed vegetables" can now show
  "I bought vegetables", and "I sleeped" "I slept". Same on the Mac.
- For development: a tool lists the grammar fixes two brains agree on that the app's own rules don't make yet,
  as ideas for new rules (a person still writes and tests each one).

## 28 Oct 2026

- For testing: one command screenshots every test screen on the iPhone, and the Mac app's page and the website
  can be screenshotted in each state (start, call, hints, coach mark, recap) with no models running. The
  pictures are only of made-up data and aren't saved in the project until they're approved.

## 27 Oct 2026

- For testing: development builds can open the start screen, the recap, the two coach marks and What Maya
  Remembers straight away with made-up data and the character holding still, so each screen can be looked at
  and screenshotted without making a call. Your own progress is never touched, and none of it is in the App
  Store build.

## 26 Oct 2026

- For testing: a brain's raw answers to the recap's grammar check can be recorded once and played back without
  the model, so changes to the code that picks and ranks the tips are checked in seconds. A recording made
  with older prompts or rules says STALE instead of passing. Same on the Mac.

## 25 Oct 2026

- For testing: the brain eval now prints each brain's numbers next to the last run we trusted (saved in
  tests/eval/baseline), with what got better or worse, instead of leaving the comparison to memory.

## 24 Oct 2026

- With the Standard brain, the recap's grammar check now gets a fixed list of lines back from Apple's model
  instead of free text, so a line can no longer drop out of the check unnoticed.

## 23 Oct 2026

- When Saybol's grammar rules and the on-device model disagree about a line, or only the model thinks a line
  is wrong and a second check doesn't agree, the recap leaves that tip out instead of guessing, and says how
  many lines it wasn't sure about. Same on the Mac, where it leaves out lines the rules and the model disagree on.

## 21 Oct 2026

- After you finish an interview lesson, the recap has a small "How did your interview go? Tell us" link. It
  opens your own Mail app; nothing is sent unless you send it, and nothing from your call is in it. Same on
  the Mac.

## 20 Oct 2026

- The website has a "How we measure" page: how well Saybol hears different accents, how its "Better" tips
  are tested, the scripts to check it yourself, and what hasn't been tested. Linked from the footer and the
  privacy page.

## 19 Oct 2026

- A lesson goal judged by the on-device model now ticks only when the model quotes words you really said in
  that line. A guess with no words of yours behind it no longer counts. Same on the Mac.
- On a Mac with 16 GB of memory or more, Saybol starts with the Qwen3 4B brain instead of Llama 3B. Your own
  choice in Settings still wins.

## 18 Oct 2026

- The Smarter brain is offered only on iPhones with 8 GB of memory, so nobody downloads 2.5 GB that can never
  load. If Smarter can't load on a call, the call carries on with Standard (Basic without Apple Intelligence)
  and a short notice, instead of failing to start.

## 17 Oct 2026

- When Saybol clearly struggled to hear you in a call (a third of your lines came out garbled), the recap
  says less: at most one "say it better" pair, and only from a line that was heard clearly from start to
  end. A fix to a misheard line only made nonsense look right. Same on the Mac.

## 15 Oct 2026

- For testing: one command keeps a real call from the iPhone (its console with timings, the practice numbers and
  two lines of notes) in a private folder on the Mac, and another sums it up in numbers or puts a good and a bad
  call side by side. Nothing from a call goes into the code or leaves the Mac. Same on the Mac app.

## 13 Oct 2026

- Say "sorry?", "pardon?" or "say that again" and Maya repeats her last line a little slower, straight away,
  without thinking up a new answer. "I don't understand" (or a second "sorry?") still gets it in simpler words.
- Copy My Practice Stats now shows which part of the app answered your turns (Maya, a repeat, a speed change,
  a lesson start, and so on), how often she rewrote a reply that began like an earlier one, and how many hint
  sets were written. Still numbers only. Same on the Mac.

## 10 Oct 2026

- Two hand-drawn coach marks, each shown once ever: the first time you're stuck, a rough circle round Hint with
  "Stuck? Tap for ideas" (it takes the place of the bulb's bounce that time; at A1/A2 it shows when you close
  hints that opened by themselves); and in your first two calls, when Maya starts a long reply, a circle round
  the mic with "You can talk over me". At most one a call and one a day, never over her face. VoiceOver hears
  the tip instead (after she finishes, for the second one), Reduce Motion fades it in, and at the largest text
  sizes only the sign shows. Same on the Mac.

## 9 Oct 2026

- The website's privacy table now says who can read each thing that leaves your phone, adds the helpline card,
  Copy My Practice Stats and the About links, and shows two ways to check it yourself (airplane mode and
  App Privacy Report).
- Saybol now downloads a fixed version of every model (voice, listening, turn-taking, brains), so a change
  upstream can't change what runs on your iPhone without an app update. Phones that already have the voices
  download them once more.
- Tap her on the start screen and she looks at you and smiles; keep tapping and she does her own little gesture.
- Say bye at the end of a call and she waves back as she answers.
- Press and hold a face on the start screen: that character waves and says hello in her own voice.
- Saybol remembers the character you picked, and her first words come sooner: she starts speaking after the
  first sentence of her greeting is ready, not the whole greeting.
- First launch: the voices download while you answer the Welcome questions, and the last step's main button
  is Start the Call (tuning to your voice is the smaller button above it).
- Calling a different character no longer waits ~10 s to reload the voices.
- Calls start much sooner: Saybol loads her voice and listening while the start screen is up, instead of
  after you tap Call (it took ~13 s on a fresh launch).
- The recap never shows a "fix" that adds things you didn't say (a company, a city, a year): on long answers
  one could slip through, e.g. "...and websites at Google in London since 2019".
- Behind the scenes: every check is now shown to fail when the code it guards is broken (mutation_check), and
  the brain eval reports a skipped, timed-out or silent brain as a failure instead of a pass.
- A short "yes", "no", "slower", "I didn't understand" or "stop the lesson" that Saybol half-heard is more
  often understood: it checks the recogniser's other guesses for these commands only, never for what you say
  in practice.
- Saybol asks your name once before the first call (you can skip it), and she uses it. Change or remove it
  in What Maya Remembers; it stays on the iPhone and Forget deletes it.
- When you introduce yourself and Saybol mishears your name ("I'm Hersh" for Harsh), it now writes your name.
- Settings > What Maya Remembers shows everything Saybol keeps about you in plain sentences: your goal and
  date, level, accent, voice level, lessons, last fixes, days spoken and practice log. Tap a line to change
  it, swipe to remove it.
- Forget Everything About Me (on that page) deletes all of it but keeps the downloaded brains and voices,
  so calls still work offline. Reset Saybol still deletes everything, downloads included.

## 8 Oct 2026

- She no longer introduces herself again ("I'm Maya") partway through a call or in a lesson started mid-call.
- If you pause mid-answer and go on just as she's about to reply, she waits for the rest and answers it all once.
- A clear answer said a bit more quietly than usual (the phone further away) is no longer missed.
- Tell me about yourself and HR round end with one tip on shaping an answer when there's nothing else to add.
- After an interview lesson, "Try saying it like this" shows your longest answer as three short sentences
  (now, before, next), using only what you said. Tap play to hear it.
- The recap adds one note on how you spoke, counted from your words: starting over ("I've been, I've been"),
  fillers ("like", "um"), or in interview and IELTS lessons, answers that were very short or very long.
- When there's nothing to fix, the recap says "No grammar fixes this time." and quotes one of your lines
  that came across clearly, or says some lines weren't heard clearly and were left out.
- Tips after a chat now show once you've said about 25 words over 3 turns; before, most short chats got none.
- The clearest fixes come first after a call (a wrong word form like "build" for "built" before smaller edits).
- Lines Saybol didn't hear clearly are no longer "corrected" after a call: a fix to a misheard line only
  made the nonsense look right. Fixes that only add "a" or "the" come last.
- After a call, each "Say it better" card shows only the part of the sentence that changed, with the new
  words highlighted ("I have also **built** open source projects") and the old ones struck through.
- Your speaking time counts softly spoken words too, so it's closer to how long you really talked.
- Your words show up sooner while you talk: Saybol starts listening for words from your first syllable.
- The mic bars move only when Saybol is taking your words, not for any sound (a cough, the TV, her own voice).
- Your first word is kept even when you start slowly or softly.
- A short or soft answer ("yes", "okay") is taken even when your voice dips for a moment.
- The call log has the time on every line and says when your voice was heard but not taken as a turn.
- She now remembers what you're practising for in every chat, not just the first call of the day. Ask
  "aren't you here for my job interview?" or "what should we practise?" and she knows.
- With an interview or exam coming up, later calls the same day open with "Hi again! More interview
  practice?" and the next lesson. Say no and she won't ask again that day.
- From your second visit, the start screen shows what you're working towards and what's next, for
  example "Job interview · in 3 days" with "Tell me about yourself · 6 min".
  Tap the card to start that lesson, or the pencil to change your goal; your finished lessons stay.
  Nothing shows for "Just for fun" or once your interview day has passed.
- She no longer introduces herself again ("I'm Maya", "Maya here") when you've talked before.
- Answer the moment she finishes, even with her own words ("Do you like cricket?" "I like cricket"), and
  she hears you the first time. Before, a quick answer was sometimes ignored and you had to say it again,
  or thrown away as her own voice.
- She treats sound as her own echo for a shorter time after she stops (0.6 s from when her voice really
  ends, was about 1 s), so a quick answer is treated like any other.
- When you start talking just as she finishes, your words show up under "I heard" straight away.
- Repeat a hint straight after "Hear it" and your first words are heard; before, the mic was off until
  half a second after the hint ended.
- One loud turn (laughing, or close to the phone) no longer makes Saybol ignore your normal voice later as
  "too quiet".
- The call log now says why an answer said right after her line was ignored.

## 6 Oct 2026

- A phone call, Siri or an alarm no longer leaves the call dead: she stops mid-sentence and picks up
  listening when the phone gives the audio back. Connecting or removing AirPods mid-call keeps the call
  going. If the audio can't come back, the call ends with a short note instead of going silent.
- On the Standard brain, long calls remember more of what you said before she has to shorten her memory,
  because Saybol now asks Apple's model how full its memory is instead of guessing from the text length.
- If a character's voice can't download or load, the call still works: she speaks with the iPhone's own
  English voice for her accent, her lips still move, and a short note says so. The next call tries her real
  voice again.
- Talk while muted and a note says "You're muted. Tap Unmute to talk."

## 5 Oct 2026

- In beginner (A1 and A2) lessons her replies stay short: at most two short sentences, ending on her
  question when she has one.
- Say "I don't understand", "Sorry?", "What?", "Can you repeat?" or "samajh nahi aaya" and she says it again
  in simpler words and a little slower. Your speed setting stays as it was.
- Your words in the call, the chat and the recap are now labelled "I heard", so if Saybol mishears a
  word it reads as Saybol's hearing, not your mistake.
- If you say you want to hurt yourself, Maya answers with a calm, fixed line (she's glad you told her,
  she's an AI, please talk to someone you trust or a helpline) and a card shows the helpline for your
  phone's region with a button to call it: Tele-MANAS 14416 in India, 988 in the US, Samaritans 116 123
  in the UK and Ireland, findahelpline.com elsewhere. Talk of hurting someone gets a calm line and the same
  card; violent role-play is politely refused. Everyday idioms ("this deadline is killing me", "I could
  kill for a coffee", "I'm dying to see it") don't trigger it. On the Standard brain a crisis line no longer
  gets "Sorry, could you say that another way?". Those lines are never corrected in the recap and nothing
  about them is saved or sent. The privacy page has a new Safety section.
- She helps when you go quiet. After her question, if you say nothing she gives a small nod, then says
  "Take your time", then offers "Want me to ask it another way?" (in interview lessons, "Shall I repeat
  the question?"). Say yes and she asks it more simply and a little slower. Beginners then get the hints
  opened for them; everyone else sees the hint button bounce. She never talks over you: any sound from you
  pauses it, and starting to speak stops her line at once.

## 4 Oct 2026

- "What are you practising for?" Before your first call (or your next one, if you've called before) Saybol
  asks once: a job interview, a college or visa interview, an exam like IELTS, work calls, everyday English
  or just for fun, plus the date for interviews and exams. Her lesson offers start with lessons for it, her
  greeting says "Your interview is in three days.", the day before it she warms you up with Tell me about
  yourself, and afterwards she asks how it went. Change it in Settings > Listening.

- The recap tells you how often you spoke: "You spoke 14 times, 11 in your own words." Lines read word
  for word from a hint don't count as your own words; lines you adapted do. Free chats get this line too.
- No more daily streak. The recap now says "spoken on 9 days" (days with at least a minute of speaking),
  a count that never goes back to zero.
- Settings > About > Copy My Practice Stats: a short summary of your practice (days, sessions, turns,
  own words, lessons, how fast she answered) you can read, copy or share, for TestFlight feedback. It's
  numbers only, kept on your iPhone for your last 200 calls, never what you or she said, and Saybol never
  sends it. Reset deletes it.

## 3 Oct 2026

- Saybol for any learner (uncommitted). She no longer assumes you're from India. Speech recognition
  listens for the English of your phone's region (Indian in India, British in the UK, Australian,
  Canadian and more, American otherwise), or the accent you pick in Settings > Listening > My Accent.
  Before your first call one quick question, "How comfortable are you speaking English?", sets the
  hints and how long she waits; change it any time in Settings > Listening > My Level.
- Better "say it better" tips (uncommitted). The recap now catches many more everyday mistakes on every
  brain, Basic most of all (two breads, I am engineer, Where you are going?, I have sent it yesterday,
  He can speaks, There is two cars), and never "corrects" Indian English like prepone, revert back or
  today morning; those show up only in the Office English for global calls lesson, labelled "Global
  calls". With the Smarter brain the recap uses it instead of Apple's model.
- "Is my English good?" gets an honest answer (uncommitted): no score, one thing you really said in the
  call that came out clearly, or a plain line if there's nothing yet. No more "Your English is great!".
- Fewer filler openers and copied questions (uncommitted): replies no longer start with "Okay." or
  "Sure,", empty "Great job, sweetie!" style praise is dropped, and she notices when she is about to ask
  the same question again behind a new opener.
- She watches you. While you talk she keeps looking at you, with a short glance away now and then,
  instead of letting her eyes wander most of the time; she looks at you as she finishes a question,
  glances down for a moment as if noting your answer, and nods once, small, when you finish a thought
  (never after "umm"). In interview and exam lessons she has a calmer, more neutral interviewer face
  and reacts less; free talk keeps her warm.

## 1 Oct 2026

- She stops repeating herself (uncommitted). When your answers are short ("Yes.", "I don't know") she
  moves to a fresh topic each character likes instead of asking the same question again, never says the
  same opening line twice in a row across calls, and catches herself before repeating an earlier line.
  Long calls keep a short memory of what you told her and what she already asked.
- Lesson start and end redesigned (uncommitted; lesson_start_end_ux.md). One recap screen for
  lessons and free chats: "Lesson done" / "Good practice" / "Practised" (or "Quick chat"), one stats
  line, at most two "You said / Better" pairs, phrases and the conversation folded away, a "can be
  wrong, isn't a score" note, and one main button (Next lesson, Try again or Done). In the call the
  offer chips are one line ("Start lesson" / "Just chat"); the switch has a haptic and a pulse, shows
  "Goals 0/3" and the first goal for 3 s; no countdown. She says the closing line alone, the header
  shows "Lesson done" with a success haptic, then she offers the next lesson in her own voice.
  Chat marks where a lesson starts and ends. Stopping early no longer says "nice work".
- Characters are coaches, not companions (uncommitted). If you flirt or ask for romance she kindly
  brings the talk back to practice, on every brain. Praise is honest: no "Great!" for a one-word
  answer, and stopping a lesson early never praises (it says how long you spoke after a minute or more).
- Speed targets and timing logs (uncommitted). Every reply now logs "timing:" lines (the pause she
  waited, the brain's first token, her first word) and each call prints its median and slowest
  first-word time at hang-up; the recap and lesson switches log theirs too. Targets and Mac
  measurements are in STATUS ("Speed"); `scripts/bench_latency.sh` reruns the Mac numbers.
- She really slows down when asked (uncommitted). Say "slow down", "too fast" or "dheere bolo" (or
  "speak faster") in a call and her voice changes from her next words, with a short "Sure, I'll slow
  down." Settings > Listening > Speaking Speed sets it too (Slower / Normal / Faster).
- Tips after free chats (uncommitted). After a normal chat with a few turns, a short recap shows up
  to 3 "say it better" lines you can play in the character's voice, or "No corrections this time".
  The first time it asks whether you want these; Settings > Tips After Chats turns them off or on.
- Calmer call screen (uncommitted, awaiting the owner's review). The name, timer, lesson ring,
  goals and the lessons menu are one capsule at the top (tap it for the menu); status words only
  for things you can't see (Muted, a long think). Four buttons instead of five (Captions is in
  Settings). Only one thing at a time above the buttons: an error, the hints, the cue card, her
  offer, a notice or the Voice Isolation tip, which is now one line and hides itself. Hints show two
  ideas and one repair, and the Hint button works while she talks. The start screen always has one
  button (on iPhones without Apple Intelligence it downloads the Basic brain). Settings fits the
  half sheet: Listening and About moved one level down. Shorter copy throughout.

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
