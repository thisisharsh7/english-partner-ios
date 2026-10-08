# Spoken lines as the phone hears them (recap_feedback_quality.md 6): long run-ons, restarts and
# misrecognised words, not clean typed sentences. Seeded with the owner's own lines (progress.json
# lastBetter and console_call.log, 8 Oct), plus run-ons written for this set. Labels:
#   skip  misheard (garbled): no pair may show for it
#   fix   one real mistake: the shown clause must contain a `fix` string and no `bad` one
#   fine  correct spoken English (Indian English included): no pair may show
# tests/corrections/main.swift scores it through the app's LessonJudge.review + SayBetter.sift.
import json, os
T, S, W, F, H = "b1-tell-me-about-yourself", "a2-small-talk", "a2-weekend", None, "b2-hr-round"
skip = lambda ctx, text: dict(context=ctx or "free", text=text, label="skip", type="spoken")
fine = lambda ctx, text: dict(context=ctx or "free", text=text, label="fine", type="spoken")
fix = lambda ctx, text, good, bad=(): dict(context=ctx or "free", text=text, label="fix", type="spoken", fix=list(good), bad=list(bad), accept=[])
items = [
 # The owner's phone lines (progress.json lastBetter).
 fix(S, "Yeah, if the, this is selfiest way. Would you like to be sit with me?", ["like to sit"], ["selfiest"]),
 fix(S, "Wait, what have you been studying lately? And what is the excited thing about the college?", ["exciting"]),
 skip(W, "Yeah, generate, I already tell you, genres are like, to the rhyme. FaceTime, I will, capital."),
 fix(T, "Yeah, I'm Harsh, and I'm a software engineer based in India, and I have worked with 5 startups and I have also build open source projects, and have contributed to several other orgs as well.", ["built"]),
 # console_call.log, a free-talk call then Tell me about yourself.
 fine(F, "Nothing, what about you? What are you doing?"),
 fine(F, "So where should I start and what should I work with?"),
 fine(F, "Could you tell me like, could you tell me like what is grammar?"),
 fine(F, "Great. And what about the pronunciation and vocabulary?"),
 fix(F, "Okay, so what should I start with? Could you give me some guide, like? How should I learn English?", ["guidance", "a guide", "some guides", "some tips"]),
 fine(F, "Aren't you here for the job interview? Why are you not asking the question about them?"),
 fine(T, "Little about me. I'm Hersh. I am a software engineer and I work and create apps and websites."),
 skip(T, "I've been, I've been working, uh, of non, uh, 3 to 2 years. I have done several start, uh, several strata work, and then I have also worked with client, And then I am an open source contributor."),
 fix(T, "And actually, I like to build things from the, From the starting, I am used to like, I have a curious mind, like I want to see like what things are made of. I broke phones and sometimes camera to check what are these inside. Then I watch some YouTube videos, like of Mark Zuckerberg and other to and then get the inspiration of building something of my own.", ["watched", "what is inside", "what was inside", "what's inside", "cameras"]),
 skip(T, "Mm, actually, I typically project a new project or channel. I 1st I like drew some mind map or something on my notebook like what this app is like, what this app for. Then I see what I can use, either react next year or anything. Then I see like back in the next cetera, then I put more research on like UI and disturb. Then to like how to make it better and use it for like, for everyone, like masks. Mass use kiss."),
 fix(T, "We, I tell you already, I enjoy building things. I enjoy building stuff that people actually use. I enjoy solving books.", ["told you"], ["bugs", "problems", "puzzles"]),
 fine(T, "No, all good."),
 skip(T, "Pleasure of my mind also."),
 fine(T, "No, I don't have any question for you."),
 # New run-ons: misheard.
 skip(F, "So yesterday, okay, the, market, I went, flimsy, the bus, nine."),
 skip(W, "On Sunday we went to the mall and saw the trangler movie with my cousins."),
 skip(S, "Hi, I am, college, second, year, the, computer, Pune."),
 skip(H, "My biggest strength is that I am very consistorial with my work and deadlines."),
 skip(F, "I was, uh, telling, my mother, the, cooking, and, the rice, okay."),
 skip(W, "We played cricket in the evening and then we had some bhelpuri goringly near the beach."),
 skip(T, "Currently I am working as a frontend dev at a company called, uh, the, in, Bangalore, two, years."),
 skip(H, "In my last job I handled the clients and the vendolation for the whole team."),
 skip(S, "What do you study, the, I mean, which, college, sorry, the name."),
 skip(F, "I think the weather today is very humidating and I don't like it at all."),
 # New run-ons: one real mistake.
 fix(T, "So basically I am working in Infosys for three years and before that I was doing my B.Tech from Pune, and I have learn a lot of things there.", ["learned", "learnt"]),
 fix(W, "Last weekend I go to my cousin's wedding in Jaipur and we danced the whole night, it was really fun.", ["went"]),
 fix(H, "I think my weakness is that sometimes I takes too much time on small details, but I am working on it.", ["take too much"]),
 fix(S, "I am studying computer science and my college is near the station, and he have a very big library.", ["it has", "it's got"]),
 fix(F, "Yesterday my friend and me went to the market, and we buyed some vegetables for the week.", ["bought"]),
 fix(T, "I have done my graduation in 2019 and after that I am working with a startup that make payment apps.", ["makes"]),
 fix(H, "In my last company I was handling a team of five peoples and we delivered every project on time.", ["five people"]),
 fix(W, "On Saturday I was very tired, so I sleeped the whole afternoon and then watched a movie at night.", ["slept"]),
 fix(S, "Do you know where is the canteen, because I am new here and I am feeling very hungry.", ["where the canteen is"]),
 fix(T, "My hobbies are reading and coding, and in my free time I am also teaching to kids in my society.", ["teaching kids", "teach kids"]),
 # New run-ons: fine (Indian English and casual speech are valid).
 fine(T, "I did my B.Tech from Pune and then I joined Infosys, where I worked on banking projects for two years."),
 fine(W, "On Sunday we went to my native place, had lunch with my grandparents and came back by the evening train."),
 fine(H, "I'm looking for a role where I can learn more and also take some ownership of the product."),
 fine(S, "I'm in my second year, so I'm still figuring out what I want to do after college."),
 fine(F, "Today morning I went for a walk, and then I made tea and read the news for some time."),
 fine(T, "Right now I'm working on a small app that helps people practise English, and I'm enjoying it."),
 fine(H, "I'm comfortable with the notice period, I can join within thirty days if needed."),
 fine(W, "We just stayed home, ordered some food, and watched a cricket match with the whole family."),
 fine(S, "Yeah, I live nearby, it takes me about ten minutes to walk here from my flat."),
 fine(F, "Honestly, I'm a bit nervous about my interview next week, but I'm practising every day."),
]
for n, it in enumerate(items, 1):
    it["id"] = n
out = os.path.join(os.path.dirname(__file__), "spoken.json")
json.dump({"about": "Spoken run-on lines (owner's phone lines + new ones), labelled skip / fix / fine. Rebuilt by make_spoken.py.",
           "items": items}, open(out, "w"), indent=1)
print(len(items), "items:", {k: sum(i["label"] == k for i in items) for k in ("skip", "fix", "fine")})
