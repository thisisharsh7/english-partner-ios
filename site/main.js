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
  // The "Tell me about yourself" lesson's opener (Lessons/lessons.json).
  greeting: "Thanks for joining. To start, could you tell me a bit about yourself?",
  // The hero "Try it" chat: two rounds of tap-to-answer after the opener. Scripted, but in the
  // style of the app's interview lesson: a short acknowledgement, then one question at a time.
  // She never corrects grammar during a call, so these replies don't either.
  demo: [
    [
      { you: "I recently graduated in computer science.", maya: "Okay. Can you tell me about a project you worked on?" },
      { you: "I did an internship at a bank.", maya: "Good. What was one project you worked on there?" },
      { you: "Sorry, I'm a bit nervous.", maya: "That's okay, take your time. Maybe start with a project you worked on?" },
    ],
    [
      { you: "I built an app for our college library.", maya: "Interesting. What was your role in the team?" },
      { you: "I made a website for a small shop.", maya: "Nice. What was the hardest part of it?" },
      { you: "Um, I don't know what to say.", maya: "No rush. You could start with: one thing I'm proud of is..." },
    ],
  ],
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

// Phones: a bottom "Get my free beta invite" bar while no form is on screen (until they join).
function initSticky() {
  const bar = $("#sticky");
  if (readJoined()) return;
  bar.hidden = false;
  const visible = new Map();
  const io = new IntersectionObserver((entries) => {
    entries.forEach((en) => visible.set(en.target, en.isIntersecting));
    bar.classList.toggle("is-on", ![...visible.values()].some(Boolean) && !readJoined());
  });
  $$(".waitlist").forEach((f) => io.observe(f));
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

// ─── Live 3D avatar (TalkingHead + three.js from jsDelivr) ───────────────────────────────────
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
const app = { lines: [], thinking: false, busy: false, round: 0 };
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
  return app.round < SITE.demo.length ? "Your turn" : "Preview ended";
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

async function speak(line) {
  showCaption(line);
  showAsked(line);
  setStatus("Speaking");
  const ms = 350 + line.length * 62;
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
  captionTimer = setTimeout(fadeCaption, 1800);  // like live captions: gone shortly after she stops
  head?.makeEyeContact(2500);
}

function renderChips() {
  $("#chips").innerHTML = SITE.demo[app.round]
    .map((o, i) => `<button class="reply" type="button" data-i="${i}">${esc(o.you)}</button>`).join("");
}

async function startCall() {
  const { p, switchLabel } = heroEls();
  p.dataset.view = "video";
  switchLabel.textContent = "Chat";
  $('[data-action="switch"]', p).setAttribute("aria-label", "Show chat");
  head?.setView("upper", FRAMES.call);
  syncAvatar();
  app.lines = [{ me: false, text: SITE.greeting }];
  app.round = 0;
  $("#chips").hidden = false;
  $("#try-end").hidden = true;
  renderChips();
  drawChat();
  fadeCaption();
  setStatus("Connecting…");
  await wait(700);
  await speak(SITE.greeting);
  setStatus(idleStatus());
}

function initHeroPhone() {
  const { p } = heroEls();
  app.lines = [{ me: false, text: SITE.greeting }];
  renderFaces($("[data-faces]", p));
  drawChat();
  // On load it's as if she has just said hello: the caption shows it for a moment, then fades.
  showCaption(SITE.greeting, { holdMs: 8000 });
  showAsked(SITE.greeting);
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
        if (soundOn) speechSynthesis.cancel();
        head?.streamInterrupt();
        p.dataset.view = "start";
        head?.setView("upper", FRAMES.start);
        syncAvatar();
        fadeCaption();
        break;
      case "call":
        if (!app.busy) { app.busy = true; await startCall(); app.busy = false; }
        break;
    }
  });

  // Try-it answers.
  $("#chips").addEventListener("click", async (e) => {
    const b = e.target.closest(".reply");
    if (!b || app.busy) return;
    if (p.dataset.view === "start") { app.busy = true; await startCall(); app.busy = false; return; }
    if (muted()) { showCaption("You're muted. Tap Unmute to answer.", { holdMs: 3000 }); return; }
    app.busy = true;
    const o = SITE.demo[app.round][Number(b.dataset.i)];
    $$(".reply").forEach((x) => { x.disabled = true; });
    // Like the app: the caption shows your words first, then she thinks and answers.
    showCaption(o.you, { you: true });
    app.lines.push({ me: true, text: o.you });
    app.thinking = true;
    drawChat();
    setStatus("Thinking…");
    await wait(1100);
    app.thinking = false;
    app.lines.push({ me: false, text: o.maya });
    drawChat();
    await speak(o.maya);
    app.round += 1;
    app.busy = false;
    setStatus(idleStatus());
    if (app.round < SITE.demo.length) { renderChips(); $(".reply").focus({ preventScroll: true }); return; }
    $("#chips").hidden = true;
    $("#try-end").hidden = false;
  });
  renderChips();
  $("#try-again").addEventListener("click", async () => {
    if (app.busy) return;
    app.busy = true;
    const call = startCall();  // renders the first answers at once: focus them before this button hides
    $(".reply")?.focus({ preventScroll: true });
    await call;
    app.busy = false;
  });

  if ("speechSynthesis" in window) {
    const btn = $("#sound");
    btn.hidden = false;
    btn.addEventListener("click", () => {
      soundOn = !soundOn;
      btn.setAttribute("aria-pressed", String(soundOn));
      $("span", btn).textContent = soundOn ? "Sound on" : "Sound off";
      if (!soundOn) { speechSynthesis.cancel(); return; }
      // iPhone Safari only allows speech that starts from a tap, and her replies come after a
      // "thinking" pause: a silent utterance inside this tap unlocks speech for the rest.
      const u = new SpeechSynthesisUtterance(" "); u.volume = 0; speechSynthesis.speak(u);
      // No female English voice in this browser: say so rather than staying silent without a word.
      setTimeout(() => { if (soundOn && !pickVoice()) $("span", btn).textContent = "No voice in this browser"; }, 400);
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
