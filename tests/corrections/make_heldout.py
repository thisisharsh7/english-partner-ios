# Held-out lines written after the code rules in Lesson.swift (SayBetter.rules), to check they
# generalise and never fire on correct English. Same fields as make_sentences.py.
import json, os
C, I, S, O = "a2-coffee-wifi", "b1-tell-me-about-yourself", "a2-weekend", "b1-office-english"
ok = lambda ctx, text, t="plain": dict(context=ctx, text=text, label="correct", type=t)
err = lambda ctx, text, t, fix, bad: dict(context=ctx, text=text, label="has_error", type=t, fix=fix, bad=bad, accept=[])
items = [
 ok(S, "We are having dinner at eight.", "trap_rule"),
 ok(S, "She's having a baby in May.", "trap_rule"),
 ok(S, "I've known him since school.", "trap_rule"),
 ok(C, "I have been waiting since morning.", "trap_rule"),
 ok(S, "I'm staying here for two weeks.", "trap_rule"),
 ok(S, "I left early since it was late.", "trap_rule"),
 ok(O, "Can you explain the plan to me?", "trap_rule"),
 ok(S, "My native language is Marathi.", "trap_rule"),
 ok(S, "He is older than me.", "trap_rule"),
 ok(O, "Let's discuss the plan tomorrow.", "trap_rule"),
 ok(O, "I have some doubts about this plan.", "trap_rule"),
 ok(O, "We moved the meeting up to Monday.", "trap_rule"),
 ok(S, "I'll come there only.", "indian_ok"),
 ok(S, "He's from Kochi itself.", "indian_ok"),
 ok(C, "uh just a small one please", "asr_filler"),
 ok(I, "I'm gonna be honest with you.", "informal"),
 ok(S, "She's been living in Delhi since 2019.", "trap_rule"),
 ok(O, "I'm not really understanding why, to be honest", "trap_rule"),
 err(S, "I am having three sisters.", "wrong_form", ["have three sisters"], ["am having"]),
 err(S, "She is not knowing the answer.", "wrong_form", ["does not know"], ["not knowing"]),
 err(S, "We are living here since 2018.", "tense", ["have been living", "have lived"], ["are living here since"]),
 err(O, "Can we prepone the call to four?", "indian_global", ["move the call up", "move up the call", "earlier", "forward"], ["prepone"]),
 err(O, "They discussed about the plan.", "preposition", ["discussed the plan", "talked about the plan"], ["discussed about"]),
 ok(S, "Today evening I have a class.", "indian_ok"),  # Indian English, valid outside the global-calls lesson (3 Oct)
 err(O, "Can you explain me this?", "preposition", ["explain this to me", "explain this"], ["explain me"]),
 err(S, "She is more smarter than her brother.", "double_comparative", ["smarter than"], ["more smarter"]),
 err(S, "She go to college by bus.", "agreement", ["goes to college"], ["she go "]),
 err(S, "I have seen him yesterday.", "tense", ["i saw him"], ["have seen"]),
 err(I, "He can speaks English well.", "agreement", ["can speak"], ["can speaks"]),
 err(I, "I am student of class twelve.", "article", ["a student"], ["am student"]),
 err(S, "There is two cars outside.", "agreement", ["there are two"], ["there is two"]),
 err(S, "Why you did not come?", "question_form", ["why did you not", "why did not you", "why did you"], ["why you did"]),
 err(S, "I did not went there.", "tense", ["did not go"], ["did not went"]),
 err(S, "Many peoples came to the party.", "plural", ["many people"], ["peoples"]),
 err(I, "I am boring in this class.", "wrong_word", ["bored"], ["am boring"]),
 err(C, "umm she don't want sugar", "agreement", ["does not want"], ["she do not"]),
]
for n, it in enumerate(items, 1):
    it["id"] = n
json.dump({"about": "Held-out lines for the code rules. Rebuilt by make_heldout.py.", "items": items},
          open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "heldout.json"), "w"), indent=1)
print(len(items), "items")
