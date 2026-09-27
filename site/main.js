// Speaky landing page. Vanilla ES module, no build step.

// ─── Email endpoint ──────────────────────────────────────────────────────────────────────────
// Leave empty until there's a backend: sign-ups are then kept only in this browser's
// localStorage (enough for a demo, not a real waitlist). Set it to start collecting emails:
//   • Formspree:          "https://formspree.io/f/<form-id>"               (JSON POST)
//   • Google Apps Script: "https://script.google.com/macros/s/<id>/exec"   (form POST, no-cors)
//   • Anything else that accepts a JSON POST of { email, source, ref, joinedAt }.
// See site/README.md for step-by-step setup.
const FORM_ENDPOINT = "";

// ─── Placeholder content: edit here ──────────────────────────────────────────────────────────
// waitlistCount and testimonials are made-up placeholders; replace before a public launch.
const SITE = {
  waitlistCount: 1248,
  shareText: "I'm practising spoken English with Speaky: a video call with a friendly 3D character, fully offline on iPhone. Join the free beta:",
  characters: [
    { name: "Maya", accent: "American", portrait: "af_heart" },
    { name: "Priya", accent: "Indian", portrait: "hf_alpha" },
    { name: "Emma", accent: "British", portrait: "bf_emma" },
    { name: "Michael", accent: "American", portrait: "am_michael" },
    { name: "Arjun", accent: "Indian", portrait: "hm_omega" },
    { name: "Bella", accent: "American", portrait: "af_bella" },
    { name: "George", accent: "British", portrait: "bm_george" },
    { name: "Mia", accent: "American", portrait: "af_sarah" },
    { name: "Holly", accent: "British", portrait: "bf_isabella" },
    { name: "Zoe", accent: "American", portrait: "af_kore" },
    { name: "Ethan", accent: "American", portrait: "am_puck" },
  ],
  testimonials: [
    { name: "Aarav S.", place: "Pune", text: "In office meetings I used to stay quiet. After two weeks of calling Priya every night, I spoke first in stand-up. Nobody laughed." },
    { name: "Sneha R.", place: "Hyderabad", text: "No one is watching me make mistakes, so I just keep talking. I finally stopped translating from Telugu in my head." },
    { name: "Fatima K.", place: "Dhaka", text: "I practise on the metro with no signal. It still works, and she waits when I think of the word." },
    { name: "Lucas M.", place: "São Paulo", text: "I interrupt George all the time and he just says “sorry, go on”. It feels like a real call, not an app." },
  ],
  // The hero "Try it" chat: two rounds of tap-to-answer after Maya's greeting.
  // Each answer maps to Maya's reply. After the last round the page shows the invite button.
  demo: [
    [
      { you: "Pretty good, thanks!", maya: "Glad to hear it! What did you do today?" },
      { you: "A bit tiring, honestly.", maya: "Oh no, long day? What kept you busy?" },
      { you: "I'm nervous to speak English.", maya: "That's okay, I'm here to listen. No rush. What did you do today?" },
    ],
    [
      { you: "I went to the office.", maya: "Nice! What kind of work do you do?" },
      { you: "I watched a cricket match.", maya: "Oh, fun! Who won?" },
      { you: "I cooked with my mother.", maya: "Lovely! What did you make together?" },
    ],
  ],
};

const STORAGE_KEY = "speaky-waitlist";
const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
const fmt = (n) => n.toLocaleString("en-US");
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

// ─── Waitlist ────────────────────────────────────────────────────────────────────────────────
function readJoined() {
  try { return JSON.parse(localStorage.getItem(STORAGE_KEY)); } catch { return null; }
}

function renderCount() {
  const n = SITE.waitlistCount + (readJoined() ? 1 : 0);
  $$("[data-count]").forEach((el) => { el.textContent = fmt(n); });
  $$("[data-position]").forEach((el) => { el.textContent = `#${fmt(n)}`; });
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
  $("#sticky").hidden = true;
}

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

async function send(email) {
  if (!FORM_ENDPOINT) return;
  const body = {
    email,
    source: location.origin + location.pathname,
    ref: new URLSearchParams(location.search).get("ref") || "",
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
        msg.textContent = email ? "That email doesn't look right. Check it and try again." : "Enter your email to get your invite.";
        input.focus();
        return;
      }
      button.disabled = true;
      const label = button.textContent;
      button.textContent = "Joining…";
      try {
        await send(email);
        try { localStorage.setItem(STORAGE_KEY, JSON.stringify({ email, at: Date.now() })); } catch {}
        showDone();
        renderCount();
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
      b.addEventListener("click", () => navigator.share({ title: "Speaky", text: SITE.shareText, url: shareUrl() }).catch(() => {}));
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

// Phones: a bottom "Get my free beta invite" bar while no form is on screen (until they join).
function initSticky() {
  const bar = $("#sticky");
  if (readJoined()) return;
  bar.hidden = false;
  const visible = new Map();
  const io = new IntersectionObserver((entries) => {
    entries.forEach((en) => visible.set(en.target, en.isIntersecting));
    const anyForm = [...visible.values()].some(Boolean);
    bar.classList.toggle("is-on", !anyForm && !readJoined());
  });
  $$(".waitlist").forEach((f) => io.observe(f));
}

// ─── Characters and testimonials ─────────────────────────────────────────────────────────────
function renderCharacters() {
  const list = $("#carousel");
  list.innerHTML = SITE.characters.map((c) => `
    <li class="char">
      <img src="assets/portraits/${c.portrait}.webp" alt="${c.name}, a 3D character" width="320" height="320" loading="lazy">
      <p class="char__name">${c.name}</p>
      <p class="char__accent">${c.accent} accent</p>
    </li>`).join("");
  $$("[data-scroll]").forEach((b) => b.addEventListener("click", () => {
    const dir = Number(b.dataset.scroll);
    list.scrollBy({ left: dir * list.clientWidth * 0.8, behavior: reduceMotion.matches ? "auto" : "smooth" });
  }));
}

function renderQuotes() {
  $("#quotes").innerHTML = SITE.testimonials.map((q) => `
    <figure class="quote">
      <blockquote class="quote__text">${q.text}</blockquote>
      <figcaption class="quote__who"><span class="quote__avatar" aria-hidden="true">${q.name[0]}</span><span><strong>${q.name}</strong> · ${q.place}</span></figcaption>
    </figure>`).join("");
}

// ─── Scroll reveal and phone tilt ────────────────────────────────────────────────────────────
function initMotion() {
  if (reduceMotion.matches) return;
  const targets = $$(".section .h2, .step, .feature, .quote, .final__inner, .demo__phones");
  const io = new IntersectionObserver((entries) => entries.forEach((en) => {
    if (en.isIntersecting) { en.target.classList.add("is-in"); io.unobserve(en.target); }
  }), { rootMargin: "0px 0px -8% 0px" });
  targets.forEach((el, i) => { el.classList.add("reveal"); el.style.transitionDelay = `${(i % 3) * 60}ms`; io.observe(el); });

  if (!matchMedia("(hover: hover) and (min-width: 961px)").matches) return;
  const phone = $("#hero-phone");
  let raf = 0;
  addEventListener("pointermove", (e) => {
    cancelAnimationFrame(raf);
    raf = requestAnimationFrame(() => {
      const x = e.clientX / innerWidth - 0.5, y = e.clientY / innerHeight - 0.5;
      phone.style.setProperty("--ry", `${x * 8}deg`);
      phone.style.setProperty("--rx", `${-y * 6}deg`);
    });
  }, { passive: true });
}

// ─── Live 3D avatar (TalkingHead + three.js from jsDelivr) ───────────────────────────────────
// The poster image is the LCP element. The avatar (~1.1 MB GLB + ~1 MB of JS) loads only after
// the page has painted and gone idle, never on Save-Data, and never on its own under
// prefers-reduced-motion (a "Show Maya in 3D" button loads it on request instead).
const FRAME = { cameraDistance: 0.8, cameraY: 0.5, cameraX: 0 };

function webglOK() {
  try { const c = document.createElement("canvas"); return !!(c.getContext("webgl2") || c.getContext("webgl")); } catch { return false; }
}

let head = null;
let streaming = false;

async function loadAvatar() {
  const phone = $("#hero-phone");
  const { TalkingHead } = await import("talkinghead");
  head = new TalkingHead($("#avatar"), {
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
    lightAmbientIntensity: 1.5,
    lightDirectColor: 0xf2f2ff,
    lightDirectIntensity: 22,
  });
  head.renderer.toneMappingExposure = 0.8;
  await head.showAvatar({ url: "assets/avatar/maya.glb", body: "F", avatarMood: "happy", lipsyncLang: "en" });
  head.setView("upper", FRAME);
  phone.classList.add("is-live");
  head.makeEyeContact(3000);

  // Pause rendering while the hero is off screen or the tab is hidden.
  let onScreen = true;
  new IntersectionObserver(([en]) => {
    onScreen = en.isIntersecting;
    if (onScreen && !document.hidden) head.start(); else head.stop();
  }).observe(phone);
  document.addEventListener("visibilitychange", () => {
    if (document.hidden || !onScreen) head.stop(); else head.start();
  });

  // She glances at the pointer now and then, then comes back to eye contact.
  if (!reduceMotion.matches && matchMedia("(hover: hover)").matches) {
    let last = 0;
    addEventListener("pointermove", (e) => {
      const now = performance.now();
      if (now - last < 1600 || !onScreen) return;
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

// ─── "Try it: answer Maya" ───────────────────────────────────────────────────────────────────
// A scripted two-round chat that shows how a call feels. Sound is off by default; turning it on
// uses the browser's built-in speech voice, which differs from the app's own voices.
let soundOn = false;

function pickVoice() {
  const voices = speechSynthesis.getVoices().filter((v) => v.lang.startsWith("en"));
  return voices.find((v) => /samantha|female|zira|google us english/i.test(v.name)) || voices[0] || null;
}

async function speak(line) {
  const caption = $("#call-caption"), state = $("#call-state");
  caption.textContent = line;
  state.textContent = "Speaking";
  const ms = 350 + line.length * 62;
  lipSync(line, ms);
  if (soundOn && "speechSynthesis" in window) {
    const u = new SpeechSynthesisUtterance(line);
    const v = pickVoice();
    if (v) u.voice = v;
    u.rate = 0.95;
    speechSynthesis.cancel();
    const ended = new Promise((r) => { u.onend = r; u.onerror = r; });
    speechSynthesis.speak(u);
    await Promise.race([ended, wait(ms + 4000)]);
  } else {
    await wait(ms);
  }
  state.textContent = "Listening";
  head?.makeEyeContact(2500);
}

function initTry() {
  const chips = $("#chips"), end = $("#try-end"), caption = $("#call-caption");
  let round = 0;
  const render = () => {
    chips.innerHTML = SITE.demo[round]
      .map((o, i) => `<button class="reply" type="button" data-i="${i}">${o.you}</button>`).join("");
  };
  chips.addEventListener("click", async (e) => {
    const b = e.target.closest(".reply");
    if (!b || b.disabled) return;
    const o = SITE.demo[round][Number(b.dataset.i)];
    $$(".reply", chips).forEach((x) => { x.disabled = true; });
    caption.textContent = `You: ${o.you}`;
    await wait(700);
    await speak(o.maya);
    round += 1;
    if (round < SITE.demo.length) { render(); $(".reply", chips).focus({ preventScroll: true }); return; }
    chips.hidden = true;
    end.hidden = false;
  });
  render();

  if ("speechSynthesis" in window) {
    const btn = $("#sound");
    btn.hidden = false;
    btn.addEventListener("click", () => {
      soundOn = !soundOn;
      btn.setAttribute("aria-pressed", String(soundOn));
      $("span", btn).textContent = soundOn ? "Sound on" : "Sound off";
      if (!soundOn) speechSynthesis.cancel();
    });
  }
}

function initAvatar() {
  if (!webglOK() || navigator.connection?.saveData) return;
  const start = () => loadAvatar().catch((err) => console.warn("3D avatar unavailable, keeping the poster", err));
  if (reduceMotion.matches) {
    const btn = $("#load-3d");
    btn.hidden = false;
    btn.addEventListener("click", () => { btn.hidden = true; start(); }, { once: true });
    return;
  }
  const idle = window.requestIdleCallback || ((cb) => setTimeout(cb, 1200));
  const go = () => idle(start, { timeout: 2500 });
  if (document.readyState === "complete") go(); else addEventListener("load", go, { once: true });
}

// Hero call timer, so the mock call feels live.
function initTimer() {
  if (reduceMotion.matches) return;
  const el = $("#call-timer");
  let s = 42;
  setInterval(() => { s += 1; el.textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`; }, 1000);
}

renderCharacters();
renderQuotes();
renderCount();
initForms();
initSticky();
initMotion();
initTry();
initTimer();
initAvatar();
