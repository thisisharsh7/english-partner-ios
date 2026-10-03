// Saybol landing page. Vanilla ES module, no build step.

// ─── Email endpoint ──────────────────────────────────────────────────────────────────────────
// Leave empty until there's a backend: sign-ups are then kept only in this browser's
// localStorage (enough for a demo, not a real waitlist). Set it to start collecting emails:
//   • Formspree:          "https://formspree.io/f/<form-id>"               (JSON POST)
//   • Google Apps Script: "https://script.google.com/macros/s/<id>/exec"   (form POST, no-cors)
//   • Anything else that accepts a JSON POST of { email, source, ref, joinedAt }.
// See site/README.md for step-by-step setup.
const FORM_ENDPOINT = "/api/join";  // Cloudflare Pages Function saving to D1 (functions/api/join.js)

// ─── Page content: edit here ─────────────────────────────────────────────────────────────────
// Keep it true to the app: no made-up numbers, quotes or ratings.
const SITE = {
  shareText: "Saybol is a free iPhone app for practising your job interview in English, out loud, with a friendly interviewer on a video call. Private, and it works offline. TestFlight beta coming soon:",
  // Same order as Persona.voices in the app (the start screen's face row).
  characters: [
    { name: "Maya", accent: "American", portrait: "af_heart" },
    { name: "Michael", accent: "American", portrait: "am_michael" },
    { name: "Emma", accent: "British", portrait: "bf_emma" },
    { name: "Zoe", accent: "American", portrait: "af_kore" },
    { name: "Ethan", accent: "American", portrait: "am_puck" },
    { name: "Priya", accent: "Indian", portrait: "hf_alpha" },
    { name: "Bella", accent: "American", portrait: "af_bella" },
    { name: "George", accent: "British", portrait: "bm_george" },
    { name: "Holly", accent: "British", portrait: "bf_isabella" },
    { name: "Ananya", accent: "Indian", portrait: "hf_beta" },
    { name: "Arjun", accent: "Indian", portrait: "hm_omega" },
    { name: "Mia", accent: "American", portrait: "af_sarah" },
    { name: "Chloe", accent: "American", portrait: "af_aoede" },
  ],
  // The hero "Try it" chat, one script per round. Taken from the app's Lessons/lessons.json: the
  // title, minutes, opener and closer, the goals and their "Try:" lines are copied word for word
  // ({name} is Maya), and the hint ideas are the lesson's phrases plus the app's repair line
  // (Hints.swift). Her replies are scripted in the lesson's style: a short acknowledgement, then one
  // question at a time. She never corrects grammar during a call, so these replies don't either.
  // `ticks`: goals the answer meets (the lesson's keywords, or its model judge for judge goals).
  // `better`: exactly what the app's code rules (SayBetter.ruleFix in Lesson.swift) turn the answer
  // into; checked by running those rules on every answer here (correct answers get none).
  // `next`: the step that follows; null ends the call and shows the recap.
  demos: {
    "b1-tell-me-about-yourself": {
      title: "Tell me about yourself", minutes: 6,
      goals: [
        { id: "intro", text: "Talk about your studies and experience", hint: "Try: I recently graduated in ... and I did an internship at ..." },
        { id: "example", text: "Answer with an example", hint: "Try: For example, in my final project I ..." },
        { id: "question", text: "Ask a question at the end", hint: "Try: Could you tell me more about the team?" },
      ],
      opener: "Thanks for joining. To start, could you tell me a bit about yourself?",
      steps: {
        s1: {
          hint: ["I recently graduated in ... from ...", "Currently, I'm ..."],
          simpler: "Sure. What did you study, and what are you doing now?",
          skip: { maya: "Of course. Then tell me about a project you worked on.", next: "s2" },
          options: [
            { you: "I passed out from college last year, in computer science.", better: "I graduated from college last year, in computer science.", ticks: ["intro"], maya: "Okay. Can you tell me about a project you worked on?", next: "s2" },
            { you: "I did an internship at a bank. I am having experience in Java.", better: "I did an internship at a bank. I have experience in Java.", ticks: ["intro"], maya: "Good. Can you give me one example of what you did there?", next: "s2" },
            { you: "Sorry, I'm a bit nervous.", maya: "That's okay, take your time. Maybe tell me about one project you worked on?", next: "s2" },
          ],
        },
        s2: {
          hint: ["One thing I'm proud of is ...", "For example, in my final project I ..."],
          simpler: "Sure. What is one thing you made at college or at work?",
          skip: { maya: "No problem. Before we finish, do you have any questions for me?", next: "s3" },
          options: [
            { you: "In my final year project, I built an app for our college library.", ticks: ["intro", "example"], maya: "Nice, that's a clear example. Before we finish, do you have any questions for me?", next: "s3" },
            { you: "For example, I made a website for a small shop, and I am knowing HTML well.", better: "For example, I made a website for a small shop, and I know HTML well.", ticks: ["example"], maya: "Good. Before we finish, do you have any questions for me?", next: "s3" },
            { you: "Um, I don't know what to say.", maya: "No rush, we can come back to it. Before we finish, do you have any questions for me?", next: "s3" },
          ],
        },
        s3: {
          hint: ["I'm looking for a role where ...", "Could you tell me more about ...?"],
          simpler: "Is there anything you want to ask me?",
          skip: { maya: "That's all from my side. Thank you, it was good to talk to you, and we'll be in touch soon.", next: null },
          options: [
            { you: "Yes. Could you tell me more about the team?", ticks: ["question"], maya: "It's a small team, and you'd have a mentor. That's all from my side. Thank you, it was good to talk to you, and we'll be in touch soon.", next: null },
            { you: "What are the next steps?", ticks: ["question"], maya: "We'll email you within a week. That's all from my side. Thank you, it was good to talk to you, and we'll be in touch soon.", next: null },
            { you: "No, I don't have any questions.", maya: "That's all from my side. Thank you, it was good to talk to you, and we'll be in touch soon.", next: null },
          ],
        },
      },
    },
    "b2-hr-round": {
      title: "HR round", minutes: 8,
      goals: [
        { id: "strength", text: "Back a strength with an example", hint: "Try: My greatest strength is ..., for example ..." },
        { id: "weakness", text: "Share a weakness and how you're fixing it", hint: "Try: Something I'm working on is ..." },
        { id: "salary", text: "Answer salary and notice period clearly", hint: "Try: My expected CTC is ..., and I can join within 30 days." },
      ],
      opener: "Hello, I'm Maya from HR. This round is just to get to know you. Shall we begin?",
      steps: {
        s1: {
          hint: ["Yes, let's begin.", "Sure, I'm ready."],
          options: [
            { you: "Yes, let's begin.", maya: "Great. What would you say is your greatest strength?", next: "s2" },
            { you: "Yes. I'm a little nervous, sorry.", maya: "No problem, it's just a conversation. What would you say is your greatest strength?", next: "s2" },
            { you: "Sure. How long will it take?", maya: "Just a few minutes. So, what would you say is your greatest strength?", next: "s2" },
          ],
        },
        s2: {
          hint: ["My greatest strength is ..., for example ...", "I'm good at ..."],
          simpler: "What are you good at? Give me one example.",
          skip: { maya: "Sure. Then what's one weakness you're working on?", next: "s3" },
          options: [
            { you: "I'm a quick learner. For example, I learned Flutter in two weeks for my project.", ticks: ["strength"], maya: "That's a good example. And what's one weakness you're working on?", next: "s3" },
            { you: "Teamwork. I can able to work with anyone, for example in our college fest team.", better: "Teamwork. I can work with anyone, for example in our college fest team.", ticks: ["strength"], maya: "Good. And what's one weakness you're working on?", next: "s3" },
            { you: "I'm a hard worker.", maya: "Okay. Can you give me an example of that?", next: "s2b" },
          ],
        },
        s2b: {
          hint: ["For example, in my final project I ...", "One time, I ..."],
          simpler: "Tell me about one time you worked very hard.",
          skip: { maya: "That's fine. Let's move on. What's one weakness you're working on?", next: "s3" },
          options: [
            { you: "In my final project, I stayed late every day until the demo worked.", ticks: ["strength"], maya: "That shows it well. And what's one weakness you're working on?", next: "s3" },
            { you: "Sorry, I can't think of one right now.", maya: "That's fine. Let's move on. What's one weakness you're working on?", next: "s3" },
          ],
        },
        s3: {
          hint: ["Something I'm working on is ...", "I'm trying to ..."],
          simpler: "What is one thing you want to get better at?",
          skip: { maya: "Thank you, that covers everything from HR. We'll share the next steps by email soon.", next: null },
          options: [
            { you: "Something I'm working on is public speaking. I joined a club to practise.", ticks: ["weakness"], maya: "That's a good way to work on it. Thank you, that covers everything from HR. We'll share the next steps by email soon.", next: null },
            { you: "My weakness is that I discuss about every small detail. I'm learning to focus on what matters.", better: "My weakness is that I discuss every small detail. I'm learning to focus on what matters.", ticks: ["weakness"], maya: "Thanks for being honest. Thank you, that covers everything from HR. We'll share the next steps by email soon.", next: null },
            { you: "I don't have any weakness.", maya: "Everyone has something, and that's okay. Thank you, that covers everything from HR. We'll share the next steps by email soon.", next: null },
          ],
        },
      },
    },
    "b1-office-english": {
      title: "Office English for global calls", minutes: 3,
      goals: [
        { id: "needful", text: "Say plainly what you need", hint: "Try: Could you please send me the report?" },
        { id: "reply", text: "Ask for a reply, not revert back", hint: "Try: Please get back to me by Friday." },
        { id: "earlier", text: "Ask to meet earlier, not prepone", hint: "Try: Can we move the meeting earlier?" },
        { id: "away", text: "Say you'll be away, not out of station", hint: "Try: I'll be out of town next week." },
      ],
      opener: "Quick thing, I'm reading your email and I'm not sure what do the needful means. What do you need from me?",
      steps: {
        s1: {
          hint: ["Could you please take care of this?", "I need ... by ..."],
          simpler: "What do you want me to do?",
          skip: { maya: "Sure. You also wrote please revert back. What did you mean?", next: "s2" },
          options: [
            { you: "Could you please send me the updated report by Friday?", ticks: ["needful"], maya: "Sure, that's clear. You also wrote please revert back. What did you mean?", next: "s2" },
            { you: "I need the file today, so please do the needful.", better: "I need the file today, so please take care of it.", ticks: ["needful"], maya: "Ah, you need the file today. Got it. You also wrote please revert back. What did you mean?", next: "s2" },
            { you: "Sorry, I'm not sure how to say it.", maya: "No problem. Let's try another one: you wrote please revert back. What did you mean?", next: "s2" },
          ],
        },
        s2: {
          hint: ["Please get back to me by ...", "Let me know by ..."],
          simpler: "What should I do after I read your email?",
          skip: { maya: "Okay. And what does prepone the meeting mean?", next: "s3" },
          options: [
            { you: "I meant, please get back to me by Friday.", ticks: ["reply"], maya: "That's much clearer. And what does prepone the meeting mean?", next: "s3" },
            { you: "Please revert back to me with the numbers.", better: "Please get back to me with the numbers.", maya: "Ah, so you want me to reply with the numbers. And what does prepone the meeting mean?", next: "s3" },
            { you: "Please reply when you can.", ticks: ["reply"], maya: "Got it. And what does prepone the meeting mean?", next: "s3" },
          ],
        },
        s3: {
          hint: ["Can we move it earlier?", "Could we meet on ... instead?"],
          simpler: "What do you want to do with the meeting?",
          skip: { maya: "Got it, that's really clear now. Thanks, this helps a lot!", next: null },
          options: [
            { you: "Can we move the meeting earlier, to ten o'clock?", ticks: ["earlier"], maya: "Got it, that's really clear now. Thanks, this helps a lot!", next: null },
            { you: "I want to prepone the meeting to Monday.", better: "I want to move up the meeting to Monday.", maya: "Oh, you want to move it earlier, to Monday. Got it, that's really clear now. Thanks, this helps a lot!", next: null },
            { you: "Sorry, I don't know another word for it.", maya: "You could say, move it earlier. Got it, that's really clear now. Thanks, this helps a lot!", next: null },
          ],
        },
      },
    },
    "a2-small-talk": {
      title: "Small talk with someone new", minutes: 4,
      goals: [
        { id: "share", text: "Tell Maya something about yourself", hint: "Try: I'm studying ..., and I love ..." },
        { id: "followup", text: "Ask a follow-up question", hint: "Try: Oh really? How come?" },
        { id: "common", text: "Find one thing in common", hint: "Try: Me too! I love that." },
      ],
      opener: "Hi! I don't think we've met. I'm Maya. Is this seat free?",
      steps: {
        s1: {
          hint: ["Yes, please sit. I'm ...", "I'm studying ..."],
          simpler: "Can I sit here?",
          options: [
            { you: "Yes, please sit. I'm Ravi, I'm studying mechanical engineering.", ticks: ["share"], maya: "Nice to meet you, Ravi! I'm new here. How's your week going?", next: "s2" },
            { you: "Yes, sure. I am not knowing anyone here yet.", better: "Yes, sure. I don't know anyone here yet.", ticks: ["share"], maya: "Me neither, I'm new here too! How's your week going?", next: "s2" },
            { you: "Yes, it's free.", maya: "Thanks! I'm new here. How's your week going?", next: "s2" },
          ],
        },
        s2: {
          hint: ["How's your week going?", "Oh really? How come?"],
          simpler: "Is your week good, or busy?",
          skip: { maya: "Sure! I'm still finding my way. I usually play cricket to relax. What about you?", next: "s3" },
          options: [
            { you: "Busy, we have exams! Oh really, you're new? How come?", ticks: ["followup"], maya: "My family just moved here. I love cricket, so I'm looking for people to play with.", next: "s3" },
            { you: "Good. I am playing cricket every evening since college started.", better: "Good. I have been playing cricket every evening since college started.", ticks: ["share"], maya: "Oh nice, I love cricket! I usually play on weekends.", next: "s3" },
            { you: "It's okay, a bit tiring.", maya: "Same here, it's been a long week. I usually play cricket to relax. What about you?", next: "s3" },
          ],
        },
        s3: {
          hint: ["Me too!", "What do you do for fun?"],
          simpler: "Do you like cricket?",
          skip: { maya: "Oh, that's the bell! It was so nice chatting. Let's have lunch again sometime!", next: null },
          options: [
            { you: "Me too! Let's play together sometime.", ticks: ["common"], maya: "Yes, let's! Oh, that's the bell! It was so nice chatting. Let's have lunch again sometime!", next: null },
            { you: "I like watching movies more. Which ones do you like?", ticks: ["share", "followup"], maya: "Funny ones, mostly! Oh, that's the bell! It was so nice chatting. Let's have lunch again sometime!", next: null },
            { you: "Not really.", maya: "That's okay! Oh, that's the bell! It was so nice chatting. Let's have lunch again sometime!", next: null },
          ],
        },
      },
    },
    "b1-ielts-part1": {
      title: "IELTS Speaking Part 1", minutes: 5,
      note: "Not an official IELTS test. We don't predict bands.",
      goals: [
        { id: "home", text: "Talk about your home or town", hint: "Try: I live in ..., and what I like most is ..." },
        { id: "work", text: "Talk about your work or studies", hint: "Try: I'm studying ... at ..." },
        { id: "reason", text: "Give reasons in your answers", hint: "Try: The main reason is ..." },
      ],
      opener: "Good morning. My name is Maya. Can you tell me your full name, please?",
      steps: {
        s1: {
          hint: ["My full name is ...", "Well, actually ..."],
          options: [
            { you: "My full name is Ravi Kumar.", maya: "Thank you. Now, let's talk about where you live. Do you live in a house or a flat?", next: "s2" },
            { you: "Ravi Kumar. Most people call me Ravi.", maya: "Thank you. Now, let's talk about where you live. Do you live in a house or a flat?", next: "s2" },
            { you: "It's Ravi. Ravi Kumar.", maya: "Thank you. Now, let's talk about where you live. Do you live in a house or a flat?", next: "s2" },
          ],
        },
        s2: {
          hint: ["I'd say ...", "The main reason is ..."],
          simpler: "Is your home a house or a flat?",
          skip: { maya: "All right. Let's talk about work or study. Do you work, or are you a student?", next: "s3" },
          options: [
            { you: "I live in a flat with my family. I like it because it's near the market.", ticks: ["home", "reason"], maya: "Thank you. Let's talk about work or study. Do you work, or are you a student?", next: "s3" },
            { you: "I live in a flat. I am living there since 2019.", better: "I live in a flat. I have been living there since 2019.", ticks: ["home"], maya: "Thank you. Let's talk about work or study. Do you work, or are you a student?", next: "s3" },
            { you: "A flat.", maya: "Thank you. Let's talk about work or study. Do you work, or are you a student?", next: "s3" },
          ],
        },
        s3: {
          hint: ["It depends, but usually ...", "The main reason is ..."],
          simpler: "Do you have a job, or do you study?",
          skip: { maya: "Thank you. That's the end of Part 1 of the test.", next: null },
          options: [
            { you: "I'm a student. I'm studying commerce because I want to work in a bank.", ticks: ["work", "reason"], maya: "Thank you. That's the end of Part 1 of the test.", next: null },
            { you: "I am working in a call centre since two years.", better: "I have been working in a call centre for two years.", ticks: ["work"], maya: "Thank you. That's the end of Part 1 of the test.", next: null },
            { you: "I'm a student.", ticks: ["work"], maya: "Thank you. That's the end of Part 1 of the test.", next: null },
          ],
        },
      },
    },
  },
  // Round picker order: interviews first (as in the app), then the others.
  rounds: ["b1-tell-me-about-yourself", "b2-hr-round", "b1-office-english", "a2-small-talk", "b1-ielts-part1"],
  // The app's repair line under every hint (Hints.swift).
  repair: "Could you say that again?",
  // The chat screen shown in "How it works".
  sampleChat: [
    { me: false, text: "Hi, I'm Maya! How's your day going?" },
    { me: true, text: "It was good. I cooked for my family in the morning." },
    { me: false, text: "That sounds lovely! What did you cook?" },
    { me: true, text: "Poha and some chai. My mother liked it very much." },
    { me: false, text: "Poha is so good for breakfast. Did she ask you to cook again tomorrow?" },
  ],
  sampleLive: "Haha, yes, she said I should make it every",
};

// Shown the moment a character card appears, before its still loads: the card's own colours (top and
// bottom of the still) and the still shrunk to 18×24 (about 250 bytes). Made from assets/characters/<voice>.webp;
// remake them when a still changes.
const PREVIEWS = {
  af_heart: ["#fe849b", "#be4b46", "data:image/webp;base64,UklGRpgAAABXRUJQVlA4IIwAAAAQBQCdASoSABgAPu1iq1AppSOisBgIATAdiWoAnTLogakzuyCCDFgXgNCcmidqwTVAAP5Q60yeiNcAns8bd9NYQKygPYV9IVkd+okIORvpN+ypE/JKyYqHmYHj26ZJ9MdCKXgs7NAN4OmWYcg64SrltaaNYtGf3NzO1yNlSjGddnguRpMKAZOzxQAAAA=="],
  am_michael: ["#68b1fe", "#747f7c", "data:image/webp;base64,UklGRrgAAABXRUJQVlA4IKwAAACwBQCdASoSABgAPu1orlCppaQiqAqpMB2JbACxHxyEUL60EBnQlapgdvFEErrIkAyqtwUM/TAA/cogzuUYGwnVML3fi21qs8fDAD+ZP1ex6G+/EuuCXGUh0Bbn1xpfCehwgF8XxfXPJYCn4NEXLenEBcvQGyzMPfm7j1dP7UUCYoFLah3LNXzwLW8KSYseh7X0Fo1lbCHn63Z27ZBtKFDdaMHJww5DbedbOgAA"],
  bf_emma: ["#fec169", "#c1a683", "data:image/webp;base64,UklGRpIAAABXRUJQVlA4IIYAAABwBACdASoSABgAPu1kqU2ppaOsMAgBgB2JbACdMoRwACnH9JOqT35kcdelwAD+0vRR5/n0m9dfTVb8sZ5+KuyNLtYIfyCNDOU5I2zH9UOGHg8SFuvkbgc9jPxpCNjpkmZ4AKpKq5evktcPKVsdGtCQDovn6LEBGHlnAPrB5CP86UXq8T/AAA=="],
  af_kore: ["#87de9e", "#699c91", "data:image/webp;base64,UklGRq4AAABXRUJQVlA4IKIAAABQBQCdASoSABgAPu1cqk4ppK0iMBgMAaAdiWwAnTKEfuAVGdyU3yTNTeY4jXPTjytTPAAA/q6qLta44ZWeiS6ZaFOmMwybCBq6oMJwQr7JxTaYIJn70lxEx63GNMgDb1q/izNG1TYk69YJVy35r1cPNaCQO1QgXU3ecDkDtnrEcLb50t9mkp8UIbVaHrPhAIojXvpd+DX7ibTPiAoSfAYAAAA="],
  am_puck: ["#c8b59e", "#333f58", "data:image/webp;base64,UklGRoAAAABXRUJQVlA4IHQAAABQBACdASoSABgAPu1krE4ppaSiKA1RMB2JYgCxH2QBqUD0/SsxmrnvLC/IAP6uoZNMYrxJZsGjzkBs45Ku13pV1XQnWkAaJ07QvhypPXA6EKdrCjdpDxD1zmh+7WDAA0OLAuKj1l/BdKB2k58AI3ApRTAAAA=="],
  hf_alpha: ["#69c1b8", "#186b6c", "data:image/webp;base64,UklGRpAAAABXRUJQVlA4IIQAAACwBACdASoSABgAPu1qrVCppaQiqAqpMB2JZgC06BEYxjel6I3YhB0+vMlR7NGAAP5QrX5szd1ScLIMqHs7lw3ybO6VJ0AlMG9moSgPvuSmzAKJAKngvwv+vs86LceiWDYbIFNXAkYadsdaJy6XoYvEe89HM5nfRru4SYRMoatuOLR4AAA="],
  af_bella: ["#c895dd", "#ce9fb3", "data:image/webp;base64,UklGRrQAAABXRUJQVlA4IKgAAAAwBQCdASoSABgAPu1qsFAppaSiqAqpMB2JYgCxHzL6ACRjOYZlZ6jYRmt+EfMs01dlgAD+i5UKFg+cTaGtYuMGq9JDZTvIddfGfoiCrvilMh5oaYamTV9/3HUAevX1UTTzLvwMSddTP4e3gX2c8N/ZdJvHKOVIvQoEP5L+mOfYypYGhYpNzk2kZCVpH8qyMAOT8aSgzD3ZApofcRXJlLa1HQaMz4qAAAA="],
  bm_george: ["#85d1de", "#819184", "data:image/webp;base64,UklGRrgAAABXRUJQVlA4IKwAAAAQBQCdASoSABgAPu1kq06ppaQiKA1RMB2JbAB4HhAAM6rxQuDyI3jHnTcEyr2/fW88AP6uZq0MNx65Vyg5uaaFR+lqdgeSPdHS7r5b950Cr0Otrv/rs/7iidgeXWTijuGefyhtcLo5lxhTKe9leesaQ8QcNkMcvzdvhSEbj4S50XmpB1UKrY1TtLwKjmAlGI9S7isVlMAwMuirh/yaDFQnXbL1eJABJrCYAAAA"],
  bf_isabella: ["#9edffb", "#bcd4d6", "data:image/webp;base64,UklGRpwAAABXRUJQVlA4IJAAAADQBACdASoSABgAPu1urlIppiQ3KAgC4B2JbACdMoR+HaAAMJDhRE15YlHWVYyx0AD+3mw+ug7nUKciGduu8O78mnHZLzRndf/aHyqGQ3G6v9kgpFJvn/NtdoZpEFq1Tf8rcPgunS1Q3Er/Fzl+9WM6+jI7rKS/sEDMTbbVF2XKvGGYI6L6nLa63vuoZgknwAA="],
  hf_beta: ["#fee068", "#ab7e20", "data:image/webp;base64,UklGRu4AAABXRUJQVlA4IOIAAADwBQCdASoSABgAPu1srVCppiQiqAqpMB2JbACdMoR+AdBkhYBAhBonrL9TcZdgTcu4IOs6KrTigAD+5wnfItTtsbtcEMhuPkmWl8OsZjdU2wSyCe6D1eW9A2dtJ9RD/BWrZpcwZDIjPYfezQhtrbPX02fK13+1rB0Gtm/xJEgFhAje2cI4xKiFtqPdnQ97iDhNxNVvwFtTyieaiqH4dFaosc46VamikCezPHk34FqZXvE1T9ptI5rlitDgzN33noheyrB9IlxBr77T/y7J2T9v74PdcON4ph92ufRf0ramgAAA"],
  hm_omega: ["#f98983", "#6a2931", "data:image/webp;base64,UklGRpoAAABXRUJQVlA4II4AAADwBACdASoSABgAPu1qqVAppaOiqA1RMB2JbACdMzQ+MLRBMXEc7erJMLRrgKmyyoQA/lHu5byWjfROwl0EVOLVQwLYgRIVmnXfyUzqsEhT1u8AHaqwTGIgS+f3HIRYre093j8ftPBQwNGccUErHKXYL/0VwHF6QwVrtqPyyBxcStTsQwharpfSekfAsAAA"],
  af_sarah: ["#9d9ce6", "#7f7fa2", "data:image/webp;base64,UklGRrgAAABXRUJQVlA4IKwAAADQBACdASoSABgAPu1iqE2ppaOiMBgMATAdiWwAtvfAgOh8s/IJfwVbuNmhQgXrCAD9yiOL+nWjmL0CTWraf0PfkODcmnTgdYjfty8vpJLbaVHt+PZNvQ6TxF8bU3fTaGQCyaya2nskPMyJwcZCHQsFN+kHnM50pyLES5r4janQzNnD1qPWKFy6S876QEi0ww2mxqZJucAtcgSKwcsD9+jOhu5ONM3f08nfQAAA"],
  af_aoede: ["#69ddd8", "#709bb9", "data:image/webp;base64,UklGRoYAAABXRUJQVlA4IHoAAADwAwCdASoSABgAPu1urlKppiQvqAgB8B2JbACdMzEWAAKccvfNq6CAAP6uZqrNEPFzzrtMOHTSuetEcsofJ/NJFlz7APHiys0WXmsWAbHTW3Qgc3bFABCOmyuJM6wz797f8Ygbk5y9byBhMwN7F8/6D/zDugSBF9gAAA=="],
};

const STORAGE_KEY = "saybol-waitlist";
const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const esc = (t) => t.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);

// ─── Waitlist ────────────────────────────────────────────────────────────────────────────────
function readJoined() {
  try { return JSON.parse(localStorage.getItem(STORAGE_KEY)); } catch { return null; }
}

// Page URL without the hash, tagged so a future backend can tell shared visits apart.
function shareUrl() {
  const u = new URL(location.href);
  u.hash = "";
  u.searchParams.set("ref", "share");
  return u.toString();
}

function showDone() {
  $$(".waitlist").forEach((f) => {
    $(".waitlist__form", f).hidden = true;
    $(".done", f).hidden = false;
  });
  // Without an endpoint nothing is sent, so the page says so instead of promising an email.
  $$("[data-preview]").forEach((el) => { el.hidden = !!FORM_ENDPOINT; });
  $("#sticky").hidden = true;
  $("#sticky").classList.remove("is-on");
}

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

async function send(email, form) {
  if (!FORM_ENDPOINT) return;
  const body = {
    email,
    source: location.origin + location.pathname,
    ref: new URLSearchParams(location.search).get("ref") || "",
    website: form ? $(".trap", form).value : "",  // hidden; only bots fill it
    joinedAt: new Date().toISOString(),
  };
  if (FORM_ENDPOINT.includes("script.google.com")) {
    // Apps Script web apps don't answer CORS preflights; a simple form POST gets through.
    await fetch(FORM_ENDPOINT, { method: "POST", mode: "no-cors", body: new URLSearchParams(body) });
    return;
  }
  const res = await fetch(FORM_ENDPOINT, {
    method: "POST",
    headers: { "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
}

function initForms() {
  $$(".waitlist").forEach((form) => {
    const input = $('input[type="email"]', form);
    const msg = $(".waitlist__msg", form);
    const button = $('button[type="submit"]', form);
    input.addEventListener("input", () => {
      if (input.getAttribute("aria-invalid")) { input.removeAttribute("aria-invalid"); msg.textContent = ""; }
    });
    form.addEventListener("submit", async (e) => {
      e.preventDefault();
      if (form.elements.company.value) return; // honeypot filled: a bot
      const email = input.value.trim();
      if (!EMAIL.test(email) || !input.checkValidity()) {
        input.setAttribute("aria-invalid", "true");
        msg.textContent = email ? "That email doesn't look right. Check it and try again." : "Enter your email to join.";
        input.focus();
        return;
      }
      button.disabled = true;
      const label = button.textContent;
      button.textContent = "Joining…";
      try {
        await send(email, form);
        try { localStorage.setItem(STORAGE_KEY, JSON.stringify({ email, at: Date.now() })); } catch {}
        showDone();
        $(".done__title", form).focus({ preventScroll: true });
      } catch (err) {
        console.warn("Waitlist sign-up failed", err);
        msg.textContent = "Something went wrong. Please try again in a moment.";
      } finally {
        button.disabled = false;
        button.textContent = label;
      }
    });
  });

  // After joining: invite a friend. WhatsApp first, since that's how most learners in India share.
  const text = `${SITE.shareText} ${shareUrl()}`;
  $$('[data-share="whatsapp"]').forEach((a) => { a.href = `https://wa.me/?text=${encodeURIComponent(text)}`; });
  $$('[data-share="copy"]').forEach((b) => b.addEventListener("click", async () => {
    try { await navigator.clipboard.writeText(shareUrl()); $("span", b).textContent = "Link copied"; }
    catch { $("span", b).textContent = "Copy failed"; }
    setTimeout(() => { $("span", b).textContent = "Copy link"; }, 2000);
  }));
  if (navigator.share) {
    $$('[data-share="native"]').forEach((b) => {
      b.hidden = false;
      b.addEventListener("click", () => navigator.share({ title: "Saybol", text: SITE.shareText, url: shareUrl() }).catch(() => {}));
    });
  }
  if (readJoined()) showDone();

  // Every "join" link scrolls to the hero form and focuses the email field: one less tap.
  $$("[data-join]").forEach((a) => a.addEventListener("click", (e) => {
    if (readJoined()) return;
    e.preventDefault();
    $("#join").scrollIntoView({ behavior: reduceMotion.matches ? "auto" : "smooth", block: "center" });
    setTimeout(() => $("#email-hero").focus({ preventScroll: true }), reduceMotion.matches ? 0 : 450);
  }));
}

// Never two "Join the beta" buttons on screen at once. Phones: a bottom bar while no form (or the
// demo's own Join button) is on screen, hidden over the tables people read slowly and after joining;
// the header button is hidden on phones. Wider screens: the header button steps aside while a form
// is on screen. `visibility`, so nothing moves.
function initSticky() {
  const bar = $("#sticky");
  const top = $(".top");
  const ctas = new Set($$("[data-cta]"));
  const visible = new Map();
  const update = () => {
    const ctaOn = [...ctas].some((el) => visible.get(el));
    const blockOn = [...visible.entries()].some(([el, v]) => v && !ctas.has(el));
    top.classList.toggle("cta-on", ctaOn);
    bar.classList.toggle("is-on", !ctaOn && !blockOn && !readJoined());
  };
  if (!readJoined()) bar.hidden = false;
  const io = new IntersectionObserver((entries) => {
    entries.forEach((en) => visible.set(en.target, en.isIntersecting));
    update();
  });
  ctas.forEach((el) => io.observe(el));
  $$("[data-no-sticky]").forEach((el) => io.observe(el));
}

// Header: flat on the page at the top; frosted glass and a soft shadow only once the page scrolls.
// A 1 px marker at the top of the document tells us, with no scroll listener.
function initHeader() {
  const top = $(".top");
  const mark = document.createElement("div");
  mark.setAttribute("aria-hidden", "true");
  mark.style.cssText = "position:absolute;top:0;left:0;width:1px;height:8px;pointer-events:none;visibility:hidden";
  document.body.prepend(mark);
  new IntersectionObserver(([en]) => top.classList.toggle("is-stuck", !en.isIntersecting)).observe(mark);
}

// ─── The app's screens ───────────────────────────────────────────────────────────────────────
// Chat rows like ChatView.swift: grouped by speaker, her photo beside her last bubble of a group,
// "…" while she thinks, and the learner's live words in a faded bubble.
function renderChat(list, lines, { thinking = false, live = "" } = {}) {
  const face = `<img class="row__face" src="assets/portraits/${SITE.characters[0].portrait}.webp" alt="" width="28" height="28">`;
  const rows = lines.map((l, i) => {
    const first = i === 0 || lines[i - 1].me !== l.me;
    const last = i === lines.length - 1 || lines[i + 1].me !== l.me;
    const cls = `row ${l.me ? "row--me" : "row--her"}${first ? " is-first" : ""}${last ? " is-last" : ""}`;
    return `<div class="${cls}">${l.me ? "" : face}<p class="bubble">${esc(l.text)}</p></div>`;
  });
  if (thinking) rows.push(`<div class="row row--her is-first is-last">${face}<div class="dots" aria-label="Maya is thinking"><i></i><i></i><i></i></div></div>`);
  if (live) rows.push(`<div class="row row--me row--live is-first"><p class="bubble">${esc(live)}</p></div>`);
  list.innerHTML = rows.join("");
}

function renderFaces(row) {
  row.innerHTML = SITE.characters.map((c, i) =>
    `<span class="face${i === 0 ? " is-on" : ""}"><img src="assets/portraits/${c.portrait}.webp" alt="" width="56" height="56" loading="lazy"></span>`).join("");
}

// Static copies of the hero phone for "How it works" (start screen, video call, chat).
function renderSteps() {
  const hero = $("#hero-phone");
  $$("[data-clone]").forEach((slot) => {
    const p = hero.cloneNode(true);
    p.removeAttribute("id");
    $$("[id]", p).forEach((el) => el.removeAttribute("id"));
    p.querySelector("[data-avatar]")?.remove();
    $$("img", p).forEach((img) => { img.loading = "lazy"; img.removeAttribute("fetchpriority"); img.alt = ""; });
    $$("[aria-live]", p).forEach((el) => el.removeAttribute("aria-live"));
    p.dataset.view = slot.dataset.clone;
    p.dataset.captions = "on";
    p.removeAttribute("data-muted");
    // Pictures of the app's own screens: its status, but no made-up clock or call timer.
    $("[data-caption]", p).className = "caption";
    $("[data-status]", p).textContent = "Listening";
    p.setAttribute("aria-hidden", "true");
    p.removeAttribute("role");
    p.removeAttribute("aria-label");
    p.inert = true;
    if (p.dataset.view === "video") {
      $("[data-status]", p).textContent = "Speaking";
      $("[data-caption]", p).textContent = "That sounds fun! What did you cook?";
    }
    if (p.dataset.view === "chat") {
      $("[data-switch-label]", p).textContent = "Video";
      renderChat($("[data-chat]", p), SITE.sampleChat, { live: SITE.sampleLive });
    }
    slot.append(p);
  });
}

// ─── Characters ──────────────────────────────────────────────────────────────────────────────
function renderCharacters() {
  const list = $("#carousel");
  // Each card paints its colours and a tiny blurred still at once, then the still fades in over it
  // (lazy: they're below the fold), then the clip once it plays. Same first frame, so nothing jumps.
  list.innerHTML = SITE.characters.map((c) => {
    const [top, bottom, preview] = PREVIEWS[c.portrait];
    return `
    <li class="char">
      <div class="char__media" style="background-image: url(${preview}), linear-gradient(${top}, ${bottom})">
        <img class="char__still" src="assets/characters/${c.portrait}.webp" alt="" width="480" height="640" loading="lazy" decoding="async">
        <video class="char__clip" muted loop playsinline preload="none"
          aria-hidden="true" tabindex="-1"><source src="assets/characters/${c.portrait}.mp4" type="video/mp4"></video>
      </div>
      <p class="char__name">${c.name}</p>
      <p class="char__accent">${c.accent} accent</p>
    </li>`;
  }).join("");
  $$(".char__still", list).forEach((img) => {
    if (img.complete && img.naturalWidth) img.classList.add("is-ready");
    else img.addEventListener("load", () => img.classList.add("is-ready"), { once: true });
  });
  $$(".char__clip", list).forEach((v) => v.addEventListener("playing", () => v.classList.add("is-ready"), { once: true }));
  // Each character is a short loop of the real 3D model (blinking, breathing), played only while on
  // screen; with reduced motion the still stays.
  if (!reduceMotion.matches) {
    const io = new IntersectionObserver((entries) => entries.forEach((en) => {
      if (en.isIntersecting) en.target.play().catch(() => {}); else en.target.pause();
    }), { threshold: 0.4 });
    $$(".char__clip", list).forEach((v) => io.observe(v));
  }
  $$("[data-scroll]").forEach((b) => b.addEventListener("click", () => {
    const dir = Number(b.dataset.scroll);
    list.scrollBy({ left: dir * list.clientWidth * 0.8, behavior: reduceMotion.matches ? "auto" : "smooth" });
  }));
}

// ─── Scroll reveal (the phone stays still; only Maya moves) ────────────────────────────────────────────────────────────
function initMotion() {
  if (reduceMotion.matches) return;
  const targets = $$(".section .h2, .step, .feature, .expect__col, .final__inner");
  const io = new IntersectionObserver((entries) => entries.forEach((en) => {
    if (en.isIntersecting) { en.target.classList.add("is-in"); io.unobserve(en.target); }
  }), { rootMargin: "0px 0px -8% 0px" });
  targets.forEach((el, i) => { el.classList.add("reveal"); el.style.transitionDelay = `${(i % 3) * 60}ms`; io.observe(el); });

}

// ─── Live 3D avatar (TalkingHead + three.js, self-hosted in assets/lib) ─────────────────────
// The poster image is the LCP element. The avatar (~1.2 MB GLB + ~1 MB of JS, several seconds of
// main-thread work on a mid-range phone) loads only after the visitor first scrolls, taps, types or
// moves the mouse, so it never blocks the first paint or the first tap. Never on Save-Data, and
// never on its own under prefers-reduced-motion (a "Show Maya in 3D" button loads it instead).
// Camera framing copied from the app (Web/avatar.js FRAMES).
const FRAMES = {
  start: { cameraDistance: 1.0, cameraY: 0.55, cameraX: -0.12 },
  call: { cameraDistance: 0.5, cameraY: 0.42, cameraX: -0.12 },
};

// Soft anime shading, copied from the app (Web/avatar.js ANIME_SHADE): a fixed key light from the
// upper left gives a warm shadow, the baked AO in the vertex colours darkens creases, a faint rim.
const ANIME_SHADE = `#include <emissivemap_fragment>
  {
    float lit = smoothstep(-0.35, 0.75, dot(normal, vec3(-0.55, 0.45, 0.70)));
    vec3 shade = mix(vec3(0.68, 0.558, 0.570), vec3(1.0), lit);
    #if defined(USE_COLOR) || defined(USE_COLOR_ALPHA)
      float ao = vColor.r;
      shade *= mix(vec3(0.8, 0.66, 0.7), vec3(1.0), ao) * ao;
    #endif
    float rim = pow(1.0 - clamp(dot(normal, normalize(vViewPosition)), 0.0, 1.0), 4.0) * 0.2;
    totalEmissiveRadiance *= shade + rim;
  }`;

function webglOK() {
  try { const c = document.createElement("canvas"); return !!(c.getContext("webgl2") || c.getContext("webgl")); } catch { return false; }
}

let head = null;
let streaming = false;
let heroOnScreen = true;

function frameFor(view) { return view === "start" ? FRAMES.start : FRAMES.call; }

// The app pauses the 3D view in chat (it shows a blurred still instead).
function syncAvatar() {
  if (!head) return;
  const phone = $("#hero-phone");
  const run = heroOnScreen && !document.hidden && phone.dataset.view !== "chat";
  if (run) head.start(); else head.stop();
}

async function loadAvatar() {
  const phone = $("#hero-phone");
  const [{ TalkingHead }, hair] = await Promise.all([
    import("talkinghead"),
    fetch("assets/avatar/maya-hair.json").then((r) => r.json()),  // hair swing: the app's characters/hair.js "maya"
  ]);
  head = new TalkingHead($("[data-avatar]", phone), {
    ttsEndpoint: "",
    lipsyncModules: ["en"],
    cameraView: "upper",
    cameraRotateEnable: false,
    cameraZoomEnable: false,
    cameraPanEnable: false,
    modelPixelRatio: Math.min(2, devicePixelRatio) / devicePixelRatio,
    modelFPS: 30,
    avatarMood: "happy",
    avatarIdleEyeContact: 0.6,
    // Same lighting as the app.
    lightAmbientIntensity: 1.5,
    lightDirectColor: 0xf2f2ff,
    lightDirectIntensity: 22,
  });
  head.renderer.toneMappingExposure = 0.8;
  await head.showAvatar({ url: "assets/avatar/maya.glb", body: "F", avatarMood: "happy", lipsyncLang: "en", modelDynamicBones: hair });
  // Same as the app: VRoid textures are drawn flat, so show the texture colour directly (tone mapping
  // turns the skin grey), then shade it softly. Eyes and mouth stay flat and crisp.
  head.armature.traverse((o) => {
    if (!o.isMesh) return;
    for (const m of [].concat(o.material)) {
      m.toneMapped = false;
      m.emissiveMap = m.map;
      m.emissive.setScalar(0.75);
      m.color.multiplyScalar(0.1);
      if (!/eye|mouth|brow|lash/i.test(m.name)) {
        m.onBeforeCompile = (sh) => { sh.fragmentShader = sh.fragmentShader.replace("#include <emissivemap_fragment>", ANIME_SHADE); };
        m.customProgramCacheKey = () => "anime";
      }
      m.needsUpdate = true;
    }
  });
  head.setView("upper", frameFor(phone.dataset.view));
  phone.classList.add("is-live");
  head.makeEyeContact(3000);

  new IntersectionObserver(([en]) => { heroOnScreen = en.isIntersecting; syncAvatar(); }).observe(phone);
  document.addEventListener("visibilitychange", syncAvatar);
  syncAvatar();

  // She glances at the pointer now and then, then comes back to eye contact.
  if (!reduceMotion.matches && matchMedia("(hover: hover)").matches) {
    let last = 0;
    addEventListener("pointermove", (e) => {
      const now = performance.now();
      if (now - last < 1600 || !heroOnScreen || phone.dataset.view === "chat") return;
      last = now;
      head.lookAt(e.clientX, e.clientY, 700);
    }, { passive: true });
  }
}

// Moves her lips for one line (silently: word timings are estimated). No-op without the 3D avatar.
async function lipSync(line, totalMs) {
  if (!head) return;
  try {
    if (!streaming) {
      await head.streamStart({ gain: 0, lipsyncType: "words", waitForAudioChunks: false });
      streaming = true;
    }
    head.streamInterrupt();
    const words = line.split(" ");
    const weights = words.map((w) => 2 + w.length);
    const sum = weights.reduce((a, b) => a + b, 0);
    const wdurations = weights.map((w) => (w / sum) * totalMs);
    const wtimes = wdurations.map((_, i) => wdurations.slice(0, i).reduce((a, b) => a + b, 0));
    head.streamAudio({ words, wtimes, wdurations });
  } catch (err) {
    console.warn("Lip-sync unavailable", err);
  }
}

function initAvatar() {
  // No 3D on Data Saver or phones with 2 GB of memory or less (it would stutter): the still stays.
  if (!webglOK() || navigator.connection?.saveData || (navigator.deviceMemory || 8) <= 2) return;
  const start = () => loadAvatar().catch((err) => console.warn("3D avatar unavailable, keeping the poster", err));
  if (reduceMotion.matches) {
    const btn = $("#load-3d");
    btn.hidden = false;
    btn.addEventListener("click", () => { btn.hidden = true; start(); }, { once: true });
    return;
  }
  const idle = window.requestIdleCallback || ((cb) => setTimeout(cb, 300));
  const events = ["pointerdown", "pointermove", "keydown", "scroll", "wheel", "touchstart"];
  const go = () => {
    events.forEach((t) => removeEventListener(t, go));
    idle(start, { timeout: 2000 });
  };
  events.forEach((t) => addEventListener(t, go, { once: true, passive: true }));
}

// ─── The interactive hero phone and "Try it: answer Maya" ────────────────────────────────────
// A scripted preview, and it says so: the page never uses the microphone, so the phone never
// claims to be "Listening" and shows no ticking call timer. The status pill says whose turn it is
// ("Your turn", "Thinking…", "Speaking"), and the Try-it panel says it is scripted. The four call
// controls still behave like the app's: Captions, Mute, Chat/Video, End; End shows the start
// screen and "Call Maya" starts again. Captions show a line while it's said and fade soon after,
// like live captions. Sound is off by default; turning it on uses the browser's own speech voice,
// which differs from the app's voices.
const app = { lines: [], thinking: false, busy: false, lesson: SITE.rounds[0], step: "s1", ended: false, met: new Set(), pair: null, simpler: false, gen: 0 };
let soundOn = false;
let captionTimer = 0;

// Maya is a woman: only ever a female English voice. Known female voices on Apple, Windows and
// Chrome first (American, then British/Indian); known male ones are never used. If there's no
// female voice she stays silent (captions only) rather than speaking with a man's voice.
const FEMALE = /samantha|ava|allison|susan|victoria|karen|moira|tessa|fiona|serena|kate|zoe|nicky|veena|aria|jenny|zira|hazel|libby|sonia|natasha|neerja|heera|female|google us english/i;
const MALE = /\bmale\b|alex|daniel|fred|aaron|arthur|gordon|rishi|tom|oliver|evan|nathan|david|mark|guy|george|ryan|prabhat|ravi|james|reed|rocko|grandpa/i;
function pickVoice() {
  const en = speechSynthesis.getVoices().filter((v) => v.lang.startsWith("en") && !MALE.test(v.name.replace(/female/i, "")));
  const female = en.filter((v) => FEMALE.test(v.name));
  return female.find((v) => v.lang === "en-US") || female.find((v) => /en-(GB|IN)/.test(v.lang)) || female[0] || null;
}
// Voices load asynchronously in some browsers; ask once early so they're ready on the first reply.
if ("speechSynthesis" in window) speechSynthesis.getVoices();

function heroEls() {
  const p = $("#hero-phone");
  return {
    p, status: $("[data-status]", p), caption: $("[data-caption]", p),
    chat: $("[data-chat]", p), muteLabel: $("[data-mute-label]", p), switchLabel: $("[data-switch-label]", p),
  };
}

const muted = () => $("#hero-phone").dataset.muted === "true";

// What the pill says between lines: never "Listening", because nothing is listening here.
function idleStatus() {
  if (muted()) return "Muted (preview)";
  return app.ended ? "Preview ended" : "Your turn";
}

function setStatus(text) {
  heroEls().status.textContent = muted() && text !== "Thinking…" && text !== "Speaking" ? "Muted (preview)" : text;
}

// A caption line; `you` styles it as the visitor's words. It fades `holdMs` after it's shown
// (0 keeps it until the next call to showCaption or fadeCaption).
function showCaption(text, { you = false, holdMs = 0 } = {}) {
  const { caption } = heroEls();
  clearTimeout(captionTimer);
  caption.textContent = text;
  caption.classList.toggle("is-you", you);
  caption.classList.remove("is-faded");
  if (holdMs) captionTimer = setTimeout(fadeCaption, holdMs);
}
function fadeCaption() { clearTimeout(captionTimer); heroEls().caption.classList.add("is-faded"); }

// Her latest line, repeated in the Try-it panel so the question stays readable after the caption fades.
function showAsked(line) { $("#asked").textContent = line; }

function drawChat() { renderChat(heroEls().chat, app.lines, { thinking: app.thinking }); }

// Her lines in the app's own voice (Kokoro af_heart, rendered ahead of time into assets/voice/), used
// once Sound is on; any line without a file falls back to the browser's voice. Nothing loads before
// the visitor turns Sound on.
const VOICE = new Set(window.SAYBOL_VOICE || []);
function voiceKey(line) {
  let h = 5381;
  for (const c of line) h = ((h * 33) ^ c.codePointAt(0)) >>> 0;
  return h.toString(36);
}
let voiceAudio = null;
function stopVoice() {
  if (voiceAudio) { voiceAudio.pause(); voiceAudio = null; }
  if ("speechSynthesis" in window && (speechSynthesis.speaking || speechSynthesis.pending)) speechSynthesis.cancel();
}

async function speak(line) {
  showCaption(line);
  showAsked(line);
  setStatus("Speaking");
  const ms = 300 + line.length * 50;
  const key = voiceKey(line);
  if (soundOn && VOICE.has(key)) {
    stopVoice();
    const a = new Audio(`assets/voice/${key}.m4a`);
    voiceAudio = a;
    const ended = new Promise((r) => { a.onended = r; a.onerror = r; });
    a.addEventListener("loadedmetadata", () => lipSync(line, a.duration * 1000), { once: true });
    a.play().catch(() => {});
    await Promise.race([ended, wait(ms + 6000)]);
  } else {
    lipSync(line, ms);
    const v = soundOn && "speechSynthesis" in window ? pickVoice() : null;
    if (v) {
      const u = new SpeechSynthesisUtterance(line);
      u.voice = v;
      u.lang = v.lang;
      u.rate = 0.95;
      // Safari can drop an utterance queued right after cancel(), so only cancel when something plays.
      if (speechSynthesis.speaking || speechSynthesis.pending) speechSynthesis.cancel();
      const ended = new Promise((r) => { u.onend = r; u.onerror = r; });
      speechSynthesis.speak(u);
      await Promise.race([ended, wait(ms + 4000)]);
    } else {
      await wait(ms);
    }
  }
  captionTimer = setTimeout(fadeCaption, 1800);  // like live captions: gone shortly after she stops
  head?.makeEyeContact(2500);
}

// ─── The demo rounds: the picked lesson drives the question, answers, goals, hint and recap ─────
const demo = () => SITE.demos[app.lesson];
const stepData = () => demo().steps[app.step];

function goalItems(goals) {
  return goals.map((g) => {
    const on = app.met.has(g.id);
    return `<li class="goal${on ? " is-met" : ""}"><span class="goal__mark" aria-hidden="true"></span><span>${esc(g.text)}<span class="sr-only">${on ? " (done)" : " (not yet)"}</span></span></li>`;
  }).join("");
}
function renderGoals() { $("#goals").innerHTML = goalItems(demo().goals); }

function closeHint() { $("#hint").hidden = true; $("#more-hint").setAttribute("aria-expanded", "false"); }

function renderStep() {
  const s = stepData();
  $("#chips").innerHTML = s.options.map((o, i) => `<button class="reply" type="button" data-i="${i}">${esc(o.you)}</button>`).join("");
  $("#more-simpler").hidden = !s.simpler || app.simpler;
  $("#more-skip").hidden = !s.skip;
  $("#hint-ideas").innerHTML = s.hint.map((h) => `<li>${esc(h)}</li>`).join("");
  closeHint();
}

function setEnabled(on) { $$("#chips button, #more button").forEach((b) => { b.disabled = !on; }); }
function focusFirst() { $("#chips .reply")?.focus({ preventScroll: true }); }

// Puts the picked round on screen without starting the call (page load, Start again, a new pick).
function resetDemo() {
  app.gen += 1;
  Object.assign(app, { step: "s1", ended: false, met: new Set(), pair: null, simpler: false, busy: false, thinking: false });
  const d = demo();
  app.lines = [{ me: false, text: d.opener }];
  $("#try-round").textContent = d.title;
  $("#try-exam").hidden = !d.note;
  $("#try-exam").textContent = d.note || "";
  $$("[data-lesson]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.lesson === app.lesson)));
  $("#try-live").hidden = false;
  $("#recap").hidden = true;
  $("#try-end").hidden = true;
  renderGoals();
  renderStep();
  drawChat();
  showAsked(d.opener);
}

// The recap, in the shape of the app's CallRecapView: a headline from facts only, the goals,
// "Next time" with at most two open goals and their "Try:" lines, at most one "I heard / Better"
// pair (or "Nothing to fix this time."), and the app's own footer.
function renderRecap() {
  const d = demo();
  const met = d.goals.filter((g) => app.met.has(g.id));
  const open = d.goals.filter((g) => !app.met.has(g.id));
  const next = open.slice(0, 2).map((g) => `<li><span>${esc(g.text)}</span><span class="recap__try">${esc(g.hint)}</span></li>`).join("");
  const better = app.pair
    ? `<dl class="pair"><div><dt>I heard</dt><dd class="pair__said">${esc(app.pair.said)}</dd></div><div><dt>Better</dt><dd class="pair__better">${esc(app.pair.better)}</dd></div></dl>`
    : `<p class="recap__none">Nothing to fix this time.</p>`;
  $("#recap").innerHTML = `
    <p class="recap__label">Recap, scripted preview</p>
    <p class="recap__head" tabindex="-1">${met.length ? "Good practice" : "Practised"}</p>
    <p class="recap__sub">${esc(d.title)}: ${met.length} of ${d.goals.length} goals</p>
    <ul class="goals__list">${goalItems(d.goals)}</ul>
    ${open.length ? `<p class="recap__sec">Next time</p><ul class="recap__next">${next}</ul>` : ""}
    <p class="recap__sec">Say it better</p>
    ${better}
    <p class="recap__info">Suggestions, not the only right way. Indian English forms are fine.</p>
    <p class="recap__foot">Practice feedback from on-device AI. It can be wrong, and it isn't a score.</p>`;
}

function endDemo() {
  app.ended = true;
  app.busy = false;
  setStatus(idleStatus());
  renderRecap();
  $("#try-live").hidden = true;
  $("#recap").hidden = false;
  $("#try-end").hidden = false;
  const i = SITE.rounds.indexOf(app.lesson);
  const nextId = SITE.rounds[(i + 1) % SITE.rounds.length];
  const btn = $("#try-next");
  btn.dataset.next = nextId;
  btn.textContent = `Next: ${SITE.demos[nextId].title}`;
  $(".recap__head").focus({ preventScroll: true });
}

async function startCall() {
  stopVoice();
  const { p, switchLabel } = heroEls();
  p.dataset.view = "video";
  switchLabel.textContent = "Chat";
  $('[data-action="switch"]', p).setAttribute("aria-label", "Show chat");
  head?.setView("upper", FRAMES.call);
  syncAvatar();
  resetDemo();
  const gen = app.gen;
  app.busy = true;
  setEnabled(false);
  fadeCaption();
  setStatus("Connecting…");
  await wait(700);
  if (gen !== app.gen) return;
  await speak(demo().opener);
  if (gen !== app.gen) return;
  app.busy = false;
  setEnabled(true);
  setStatus(idleStatus());
}

// One turn: the visitor's line, her thinking pause, her reply. `next` is the following step, null
// ends the call; `stay` keeps the same answers (after "ask it more simply").
async function turn({ you, maya, next, stay = false, option = null }) {
  const gen = app.gen;
  app.busy = true;
  setEnabled(false);
  closeHint();
  // Like the app: the caption shows your words first, then she thinks and answers.
  showCaption(you, { you: true });
  app.lines.push({ me: true, text: you });
  if (option) {
    (option.ticks || []).forEach((t) => app.met.add(t));
    if (option.better && !app.pair) app.pair = { said: option.you, better: option.better };
    renderGoals();
  }
  app.thinking = true;
  drawChat();
  setStatus("Thinking…");
  await wait(1100);
  if (gen !== app.gen) return;
  app.thinking = false;
  app.lines.push({ me: false, text: maya });
  drawChat();
  if (!stay && next === null) {
    // Her goodbye plays on while the recap appears.
    speak(maya).then(() => { if (gen === app.gen) setStatus(idleStatus()); });
    await wait(1600);
    if (gen === app.gen) endDemo();
    return;
  }
  await speak(maya);
  if (gen !== app.gen) return;
  if (stay) app.simpler = true;
  else { app.step = next; app.simpler = false; }
  app.busy = false;
  renderStep();
  setEnabled(true);
  setStatus(idleStatus());
  focusFirst();
}

async function pickRound(id, { scroll = false } = {}) {
  app.lesson = id;
  // Below 1100 px the demo sits under the phone: bring it into view.
  if (scroll && matchMedia("(max-width: 1099px)").matches) {
    $("#try").scrollIntoView({ behavior: reduceMotion.matches ? "auto" : "smooth", block: "start" });
  }
  await startCall();
}

function initHeroPhone() {
  const { p } = heroEls();
  renderFaces($("[data-faces]", p));
  resetDemo();
  // On load it's as if she has just said hello: the caption shows it for a moment, then fades.
  showCaption(demo().opener, { holdMs: 8000 });
  setStatus(idleStatus());

  p.addEventListener("click", async (e) => {
    const b = e.target.closest("[data-action]");
    if (!b) return;
    const { muteLabel, switchLabel } = heroEls();
    switch (b.dataset.action) {
      case "captions": {
        if (p.dataset.view !== "video") return;
        const on = p.dataset.captions !== "on";
        p.dataset.captions = on ? "on" : "off";
        b.setAttribute("aria-pressed", String(on));
        break;
      }
      case "mute": {
        const m = !muted();
        p.dataset.muted = String(m);
        b.setAttribute("aria-pressed", String(m));
        b.setAttribute("aria-label", m ? "Unmute" : "Mute");
        muteLabel.textContent = m ? "Unmute" : "Mute";
        if (!app.busy) setStatus(idleStatus());
        break;
      }
      case "switch": {
        const toChat = p.dataset.view === "video";
        p.dataset.view = toChat ? "chat" : "video";
        switchLabel.textContent = toChat ? "Video" : "Chat";
        b.setAttribute("aria-label", toChat ? "Show video" : "Show chat");
        syncAvatar();
        break;
      }
      case "end":
        stopVoice();
        head?.streamInterrupt();
        p.dataset.view = "start";
        head?.setView("upper", FRAMES.start);
        syncAvatar();
        fadeCaption();
        break;
      case "call":
        if (!app.busy) await startCall();
        break;
    }
  });

  // Answers, and the quieter moves: Hint, ask it more simply, skip.
  const ready = async () => {
    if (app.busy || app.ended) return false;
    if (p.dataset.view === "start") { await startCall(); return false; }
    if (muted()) { showCaption("You're muted. Tap Unmute to answer.", { holdMs: 3000 }); return false; }
    return true;
  };
  $("#chips").addEventListener("click", async (e) => {
    const b = e.target.closest(".reply");
    if (!b || !(await ready())) return;
    const option = stepData().options[Number(b.dataset.i)];
    await turn({ you: option.you, maya: option.maya, next: option.next, option });
  });
  $("#more-hint").addEventListener("click", () => {
    const open = $("#hint").hidden;
    $("#hint").hidden = !open;
    $("#more-hint").setAttribute("aria-expanded", String(open));
  });
  $("#more-simpler").addEventListener("click", async () => {
    if (!(await ready())) return;
    await turn({ you: "Can you ask it more simply?", maya: stepData().simpler, stay: true });
  });
  $("#more-skip").addEventListener("click", async () => {
    if (!(await ready())) return;
    const { maya, next } = stepData().skip;
    await turn({ you: "Can I skip this one?", maya, next });
  });
  $("#hint-repair").textContent = SITE.repair;

  $("#try-again").addEventListener("click", async () => {
    const call = startCall();  // renders the first answers at once: focus them before this button hides
    focusFirst();
    await call;
  });
  $("#try-next").addEventListener("click", async (e) => {
    const call = pickRound(e.currentTarget.dataset.next);
    focusFirst();
    await call;
  });
  $$("[data-lesson]").forEach((b) => b.addEventListener("click", () => pickRound(b.dataset.lesson, { scroll: true })));

  // Phones: "Or try a 30-second preview" jumps to the demo and its first answer.
  $$("[data-preview-link]").forEach((a) => a.addEventListener("click", (e) => {
    e.preventDefault();
    $("#try").scrollIntoView({ behavior: reduceMotion.matches ? "auto" : "smooth", block: "start" });
    setTimeout(focusFirst, reduceMotion.matches ? 0 : 500);
  }));

  if ("speechSynthesis" in window || VOICE.size) {
    const btn = $("#sound");
    btn.hidden = false;
    btn.addEventListener("click", () => {
      soundOn = !soundOn;
      btn.setAttribute("aria-pressed", String(soundOn));
      $("span", btn).textContent = soundOn ? "Sound on" : "Sound off";
      if (!soundOn) { stopVoice(); return; }
      if (!("speechSynthesis" in window)) return;
      // iPhone Safari only allows speech that starts from a tap, and her replies come after a
      // "thinking" pause: a silent utterance inside this tap unlocks speech for the rest.
      const u = new SpeechSynthesisUtterance(" "); u.volume = 0; speechSynthesis.speak(u);
      // No recorded voice and no female English voice in this browser: say so rather than staying silent.
      setTimeout(() => { if (soundOn && !VOICE.size && !pickVoice()) $("span", btn).textContent = "No voice in this browser"; }, 400);
    });
  }
}

renderCharacters();
initHeader();
initForms();
initSticky();
initHeroPhone();
renderSteps();
initMotion();
initAvatar();
