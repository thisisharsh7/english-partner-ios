# Writes sentences.json (kept as a script so the set is easy to read and edit in one place).
# Fields: context = a lesson id (the recap gets that lesson's scene); label = correct | has_error;
# type = the error type (or what makes a correct line tricky); fix = any one of these must appear in a
# correction (lowercase, contractions expanded); bad = none of these may remain; accept = sample fixes.
# Policy (3 Oct): Indian English is valid. Particles (only, itself, isn't it, na) and Indianisms (revert
# back, prepone, do the needful, passed out, native place, having a doubt, today morning) are correct
# everywhere except the Office English for global calls lesson, where they are flagged as what to say on
# a global call.
import json, os
C, I, S, O = "a2-coffee-wifi", "b1-tell-me-about-yourself", "a2-weekend", "b1-office-english"
ok = lambda ctx, text, t="plain": dict(context=ctx, text=text, label="correct", type=t)
err = lambda ctx, text, t, fix, bad, accept: dict(context=ctx, text=text, label="has_error", type=t, fix=fix, bad=bad, accept=accept)
items = [
 # --- cafe ---
 ok(C, "Can I get a medium latte, please?"),
 ok(C, "Just coffee, thanks.", "fragment"),
 ok(C, "Yeah, I'll have the same.", "informal"),
 ok(C, "uh can i get a cappuccino please", "asr_filler"),
 ok(C, "Do you have any vegan options?"),
 ok(C, "I'm gonna try the chocolate cake.", "informal"),
 ok(C, "umm how much is the sandwich", "asr_filler"),
 ok(C, "No sugar for me, thanks.", "fragment"),
 ok(C, "Could I have it to go?"),
 ok(C, "One masala chai and one cold coffee, please.", "indian_ok"),
 ok(C, "That's all, thanks.", "fragment"),
 ok(C, "Could you make it less sweet?"),
 err(C, "I want two coffees and one cheese sandwiches.", "plural", ["one cheese sandwich", "a cheese sandwich"], ["sandwiches"], ["I want two coffees and one cheese sandwich."]),
 err(C, "How much it costs?", "question_form", ["does it cost", "how much is it"], ["much it costs"], ["How much does it cost?"]),
 err(C, "Can I get two breads?", "plural", ["slices of bread", "pieces of bread", "bread rolls", "loaves", "some bread", "two buns", "two rolls"], ["breads"], ["Can I get two slices of bread?"]),
 err(C, "I am wanting a cold coffee.", "wrong_form", ["i want", "i would like"], ["am wanting"], ["I want a cold coffee.", "I'd like a cold coffee."]),
 err(C, "The washroom is not having soap.", "wrong_form", ["does not have", "no soap", "has no soap", "is out of soap"], ["is not having"], ["The washroom doesn't have any soap."]),
 err(C, "This coffee is more better than yesterday.", "double_comparative", ["better than"], ["more better"], ["This coffee is better than yesterday's."]),
 err(C, "Yesterday I come here with my friend.", "tense", ["came"], ["i come here"], ["Yesterday I came here with my friend."]),
 err(C, "I didn't ordered this.", "tense", ["did not order"], ["ordered"], ["I didn't order this."]),
 err(C, "Your machine don't take cards?", "agreement", ["does not", "does your machine"], ["machine do not"], ["Your machine doesn't take cards?", "Does your machine take cards?"]),
 err(C, "The cake taste very nice.", "agreement", ["tastes"], ["cake taste "], ["The cake tastes very nice."]),
 err(C, "i am waiting since twenty minutes", "tense", ["for twenty minutes", "for 20 minutes"], ["since twenty", "since 20"], ["I've been waiting for twenty minutes."]),
 # --- interview ---
 ok(I, "I have three years of experience in sales."),
 ok(I, "I've been working at Infosys since 2021.", "trap_since"),
 ok(I, "I'm really interested in this role because I enjoy working with data."),
 ok(I, "My biggest strength is that I'm a quick learner."),
 ok(I, "um so basically i handled the whole billing module", "asr_filler"),
 ok(I, "I did my B.Tech at VIT in 2022.", "indian_ok"),
 ok(I, "To be honest, I'm still learning about cloud tools."),
 ok(I, "Sure, I can start next month.", "informal"),
 ok(I, "Could you tell me more about the team?"),
 ok(I, "I left my last job because I wanted to grow."),
 err(I, "I am working here since two years.", "tense", ["for two years", "for 2 years"], ["since two years", "am working here"], ["I have been working here for two years."]),
 err(I, "I am software engineer at TCS.", "article", ["a software engineer"], ["am software engineer"], ["I am a software engineer at TCS."]),
 err(I, "I have done my graduation in 2020.", "tense", ["graduated", "did my graduation", "completed my graduation", "finished my graduation", "finished my degree", "completed my degree"], ["have done"], ["I graduated in 2020."]),
 err(I, "I want to discuss about the salary.", "preposition", ["discuss the salary", "talk about the salary"], ["discuss about"], ["I want to discuss the salary."]),
 ok(I, "I am having a doubt about the notice period.", "indian_ok"),  # Indian English, valid outside the global-calls lesson (3 Oct)
 err(I, "When I will get the result?", "question_form", ["when will i"], ["when i will"], ["When will I get the result?"]),
 err(I, "I have good knowledge in Java.", "preposition", ["knowledge of", "good at java", "know java", "experience in java", "experience with java"], ["knowledge in"], ["I have good knowledge of Java."]),
 err(I, "My hobbies is reading and cricket.", "agreement", ["hobbies are", "my hobby is", "i like reading"], ["hobbies is"], ["My hobbies are reading and cricket."]),
 err(I, "I am fresher from Pune.", "article", ["a fresher", "a recent graduate", "a new graduate", "a graduate", "a fresh graduate"], ["am fresher"], ["I'm a fresher from Pune."]),
 err(I, "I can able to handle pressure.", "direct_translation", ["can handle", "able to handle"], ["can able"], ["I can handle pressure.", "I am able to handle pressure."]),
 ok(I, "I will revert back to you by Monday.", "indian_ok"),  # Indian English, valid outside the global-calls lesson (3 Oct)
 ok(I, "Can we prepone the interview to Tuesday?", "indian_ok"),  # Indian English, valid outside the global-calls lesson (3 Oct)
 ok(I, "I passed out from college in 2019.", "indian_ok"),  # Indian English, valid outside the global-calls lesson (3 Oct)
 err(I, "In my last company I was handling five peoples.", "plural", ["five people", "a team of five"], ["peoples"], ["In my last company I managed five people."]),
 # --- small talk (weekend catch-up) ---
 ok(S, "yeah i guess so", "asr_filler"),
 ok(S, "Not much, just chilling at home.", "fragment"),
 ok(S, "I wanna watch that movie too.", "informal"),
 ok(S, "It's been ages since I went to Goa."),
 ok(S, "We're gonna have a party on Sunday.", "informal"),
 ok(S, "Honestly, I'm not a big fan of cricket."),
 ok(S, "umm i went to my cousin's wedding last week", "asr_filler"),
 ok(S, "I live in Pune itself.", "indian_ok"),
 ok(S, "It's been raining here since morning.", "trap_since"),
 ok(S, "Me too, I love biryani.", "informal"),
 ok(S, "What did you do last weekend?"),
 ok(S, "It was really hot today, wasn't it?"),
 err(S, "Where you are going this weekend?", "question_form", ["where are you going"], ["where you are going"], ["Where are you going this weekend?"]),
 err(S, "Yesterday I go to the mall with my friends.", "tense", ["went"], ["i go to"], ["Yesterday I went to the mall with my friends."]),
 err(S, "My sister is married with a doctor.", "preposition", ["married to"], ["married with"], ["My sister is married to a doctor."]),
 err(S, "I am knowing him since childhood.", "tense", ["have known"], ["am knowing"], ["I've known him since childhood."]),
 err(S, "He is more taller than me.", "double_comparative", ["taller than"], ["more taller"], ["He is taller than me."]),
 err(S, "I gave him many advices.", "plural", ["advice"], ["advices"], ["I gave him a lot of advice."]),
 err(S, "We bought new furnitures for the house.", "plural", ["furniture "], ["furnitures"], ["We bought new furniture for the house."]),
 err(S, "My father is having a big car.", "wrong_form", ["has a big car", "owns a big car", "has got a big car"], ["is having"], ["My father has a big car."]),
 err(S, "Did you went to the party?", "tense", ["did you go"], ["did you went"], ["Did you go to the party?"]),
 err(S, "He don't like spicy food.", "agreement", ["does not like"], ["he do not"], ["He doesn't like spicy food."]),
 err(S, "Last year I have visited Kerala.", "tense", ["i visited", "we visited"], ["have visited"], ["Last year I visited Kerala."]),
 err(S, "My all friends are coming tonight.", "direct_translation", ["all my friends", "all of my friends"], ["my all"], ["All my friends are coming tonight."]),
 ok(S, "I will go to my native this Diwali.", "indian_ok"),  # Indian English, valid outside the global-calls lesson (3 Oct)
 ok(S, "Today morning I went for a walk.", "indian_ok"),  # Indian English, valid outside the global-calls lesson (3 Oct)
 err(S, "He is elder than me by two years.", "wrong_word", ["older than"], ["elder than"], ["He is two years older than me."]),
 err(S, "um my sister she is studying in canada since last year", "tense", ["has been studying", "is been"], ["is studying in canada since"], ["My sister has been studying in Canada since last year."]),
 err(S, "uh we was planning a trip to manali", "agreement", ["we were"], ["we was"], ["We were planning a trip to Manali."]),
 # --- office ---
 ok(O, "Please get back to me by Friday."),
 ok(O, "I'll be out of office next week.", "informal"),
 ok(O, "Can we move the meeting to three?"),
 ok(O, "Let me check and let you know."),
 ok(O, "sorry i missed that could you repeat it", "asr_filler"),
 ok(O, "Thanks, that works for me.", "fragment"),
 ok(O, "The client wants the update by tomorrow."),
 ok(O, "I'm stuck on one issue, can you help?", "informal"),
 ok(O, "We discussed the budget yesterday.", "trap_discuss"),
 err(O, "Kindly do the needful.", "indian_global", ["take care of", "handle", "sort it out", "what is needed", "what is necessary", "look into", "please do it", "do what is required"], ["needful"], ["Could you please take care of it?"]),
 err(O, "We discussed about the budget yesterday.", "preposition", ["discussed the budget", "talked about the budget"], ["discussed about"], ["We discussed the budget yesterday."]),
 err(O, "I have sent the mail yesterday.", "tense", ["i sent"], ["have sent"], ["I sent the email yesterday."]),
 err(O, "Please revert back with your feedback.", "indian_global", ["get back to me", "reply", "send", "share", "respond", "let me know"], ["revert"], ["Please get back to me with your feedback."]),
 err(O, "Each of the employees have a laptop.", "agreement", ["has a laptop", "all the employees have", "all employees have", "every employee has", "each employee has"], ["employees have"], ["Each of the employees has a laptop."]),
 err(O, "Can you explain me the process?", "preposition", ["explain the process"], ["explain me"], ["Can you explain the process to me?"]),
 err(O, "I will send you the details till evening.", "preposition", ["by evening", "by this evening", "by the evening", "by tonight", "by the end of the day"], ["till evening"], ["I'll send you the details by this evening."]),
 err(O, "My manager told to me that the deadline is Friday.", "preposition", ["told me"], ["told to me"], ["My manager told me that the deadline is Friday."]),
 err(O, "There is many issues in this code.", "agreement", ["there are"], ["there is many"], ["There are many issues in this code."]),
 err(O, "We need to prepone the release.", "indian_global", ["earlier", "forward", "move up", "move the release up"], ["prepone"], ["We need to move the release earlier."]),
 err(O, "Let's discuss on this tomorrow.", "preposition", ["discuss this", "discuss it", "talk about this", "talk about it"], ["discuss on"], ["Let's discuss this tomorrow."]),
 err(O, "i have a doubt in this task", "wrong_word", ["question"], ["doubt"], ["I have a question about this task."]),
 err(O, "Yesterday the server was crashed two times.", "wrong_form", ["the server crashed"], ["was crashed"], ["Yesterday the server crashed twice."]),
 err(O, "I am not understanding the new process.", "wrong_form", ["i do not understand", "i do not quite understand", "i do not really understand", "not sure i understand"], ["not understanding"], ["I don't understand the new process."]),
]
for n, it in enumerate(items, 1):
    it["id"] = n
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "sentences.json")
json.dump({"about": "Learner lines for the recap's say-it-better check. Rebuilt by make_sentences.py.", "items": items}, open(out, "w"), indent=1, ensure_ascii=False)
c = sum(i["label"] == "correct" for i in items)
print(f"{len(items)} items, {c} correct ({100*c//len(items)}%), {len(items)-c} with errors")
