# Fresh lines written on 3 Oct after the second batch of code rules (SayBetter.moreRules), before
# running them, so eval_all has a set the rules were not written against: look-alikes of each new
# rule that are correct English, and new wordings of the mistakes they target. Same fields as
# make_sentences.py.
import json, os
C, I, S, O = "a2-coffee-wifi", "b1-tell-me-about-yourself", "a2-weekend", "b1-office-english"
ok = lambda ctx, text, t="trap_rule": dict(context=ctx, text=text, label="correct", type=t)
err = lambda ctx, text, t, fix, bad: dict(context=ctx, text=text, label="has_error", type=t, fix=fix, bad=bad, accept=[])
items = [
 ok(C, "Can I get two slices of bread?"),
 ok(C, "One of the sandwiches was cold."),
 ok(I, "I am an engineer at Wipro."),
 ok(I, "I'm good at solving problems."),
 ok(I, "I am learning Python these days."),
 ok(S, "Where are you going on Sunday?"),
 ok(S, "Do you know where we are going?"),
 ok(S, "What you said makes sense."),
 ok(O, "I have worked here since last year."),
 ok(O, "I've learned a lot in the last year."),
 ok(O, "I have sent the file, can you check?"),
 ok(O, "I'll wait until evening for the reply."),
 ok(O, "Please finish it by Friday."),
 ok(S, "He can speak three languages."),
 ok(S, "Did she go to the party?"),
 ok(S, "My sister goes to college by bus."),
 ok(S, "There are two cars outside."),
 ok(S, "There is a lot of traffic today."),
 ok(S, "I'm bored, let's go out."),
 ok(S, "That movie was boring."),
 ok(O, "Our team has been working from home for two years."),
 ok(O, "The server crashed twice last night."),
 ok(C, "The coffee tastes great.", "plain"),
 ok(O, "Each of us has a laptop.", "plain"),
 err(C, "Can I have three breads with the soup?", "plural", ["slices of bread", "pieces of bread", "some bread", "three rolls"], ["breads"]),
 err(C, "One veg burgers and a coke, please.", "plural", ["one veg burger", "a veg burger"], ["burgers"]),
 err(I, "I am mechanical engineer by training.", "article", ["a mechanical engineer"], ["am mechanical engineer"]),
 err(I, "My father is teacher in a school.", "article", ["a teacher"], ["is teacher"]),
 err(S, "What you are doing this evening?", "question_form", ["what are you doing"], ["what you are doing"]),
 err(S, "How long you have lived in Pune?", "question_form", ["how long have you"], ["how long you have"]),
 err(O, "I have joined this company two years ago.", "tense", ["i joined"], ["have joined"]),
 err(O, "We have met the client last week.", "tense", ["we met"], ["have met"]),
 err(O, "I will submit the report till Monday.", "preposition", ["by monday"], ["till monday"]),
 err(O, "I am working on this project from three months.", "tense", ["for three months"], ["from three months"]),
 err(S, "She can sings very well.", "agreement", ["can sing"], ["can sings"]),
 err(S, "Does he likes cricket?", "agreement", ["does he like"], ["he likes"]),
 err(S, "Did they came on time?", "tense", ["did they come"], ["they came"]),
 err(S, "My brother work in Dubai.", "agreement", ["brother works"], ["brother work "]),
 err(S, "He have two kids.", "agreement", ["he has"], ["he have"]),
 err(S, "There is three rooms in my flat.", "agreement", ["there are three"], ["there is three"]),
 err(I, "I am very interesting in data science.", "wrong_word", ["interested in"], ["interesting in"]),
 err(O, "They was in the meeting.", "agreement", ["they were"], ["they was"]),
 err(C, "I need some informations about the menu.", "plural", ["information"], ["informations"]),
 err(O, "The meeting was happened on Monday.", "wrong_form", ["the meeting happened", "the meeting was on monday"], ["was happened"]),
 err(C, "Please give me less sugars.", "plural", ["less sugar"], ["sugars"]),
 err(S, "I am liking this song very much.", "wrong_form", ["i like this song", "i really like this song", "i love this song"], ["am liking"]),
 err(I, "I have completed my MBA in 2021.", "tense", ["i completed", "i did my mba", "i finished"], ["have completed"]),
]
for n, it in enumerate(items, 1):
    it["id"] = n
out = os.path.join(os.path.dirname(__file__), "fresh.json")
json.dump({"about": "Fresh lines for the 3 Oct code rules, written before running them. Rebuilt by make_fresh.py.", "items": items},
          open(out, "w"), indent=1)
print(len(items), "items,", sum(i["label"] == "correct" for i in items), "correct")
