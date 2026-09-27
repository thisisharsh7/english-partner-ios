// The avatar inside the iPhone app. Audio plays natively (echo cancellation); this page only
// moves the face. Swift calls window.avatar.* (see AvatarView.swift).
import { TalkingHead } from "talkinghead";

const AVATARS = {
  af_heart: { url: "brunette.glb", body: "F" },
  af_bella: { url: "female-avatar3.glb", body: "F" },
  bf_emma: { url: "vroid.glb", body: "F", baseline: { headRotateX: -0.1, eyeBlinkLeft: 0.05, eyeBlinkRight: 0.05 } },
  am_michael: { url: "male-avatar6.glb", body: "M" },
  bm_george: { url: "male-avatar4.glb", body: "M" },
  hf_alpha: { url: "priya.glb", body: "F" },
  af_sarah: { url: "mia.glb", body: "F" },
  af_kore: { url: "zoe.glb", body: "F" },
  am_puck: { url: "ethan.glb", body: "M" },
  hm_omega: { url: "arjun.glb", body: "M" },
  bf_isabella: { url: "holly.glb", body: "F" },
};
// Smooth while speaking, low while thinking so the brain gets the shared GPU.
const FPS = { speaking: 30, listening: 20, idle: 20, thinking: 10 };

let head = null;
let shown = null;
let timers = [];
let lastNod = 0;
let ready = null;
let loaded = false;  // face commands wait until a character is on screen
let streaming = false;
let hidden = false;  // chat mode: the face is paused, so mouth shapes are skipped, not queued
let pieces = [];     // spoken pieces still playing or coming up, to resync when the face shows again

async function init() {
  head = new TalkingHead(document.getElementById("avatar"), {
    ttsEndpoint: "",
    lipsyncModules: ["en"],
    cameraView: "upper",
    modelPixelRatio: 1.5 / window.devicePixelRatio,
    modelFPS: 20,
    avatarMood: "happy",
  });
}

async function character(voice) {
  await ready;
  const a = AVATARS[voice] || AVATARS.af_heart;
  if (shown === a) return;
  shown = a;
  document.getElementById("loading").hidden = false;
  await head.showAvatar({
    url: "./vendor/talkinghead/avatars/" + a.url,
    body: a.body,
    avatarMood: "happy",
    lipsyncLang: "en",
    ...(a.baseline ? { baseline: a.baseline } : {}),
  });
  if (!streaming) {
    // Only after a character is loaded (TalkingHead needs its face). No audio here: lips follow
    // the mouth shapes Swift sends, timed from Kokoro's own per-sound durations.
    await head.streamStart({ gain: 0, lipsyncType: "visemes", waitForAudioChunks: false });
    streaming = true;
  }
  loaded = true;
  document.getElementById("loading").hidden = true;
}

window.avatar = {
  character: (voice) => character(voice).catch((e) => post("error", String(e))),
  // Mouth shapes of one spoken piece (from Kokoro's own timing); `atMs` is when its sound is heard.
  say(visemes, vtimes, vdurations, atMs) {
    const end = atMs + Math.max(0, ...vtimes.map((t, i) => t + vdurations[i]));
    const p = { visemes, vtimes, vdurations, atMs, end };
    pieces = pieces.filter((q) => q.end > Date.now()).concat(p);
    schedule(p);
  },
  interrupt() {
    timers.forEach(clearTimeout);
    timers = [];
    pieces = [];
    if (loaded) head.streamInterrupt();
  },
  state(s) {
    if (!loaded) return;
    if (FPS[s]) head.animFrameDur = 1000 / FPS[s];
    if (s === "listening") head.makeEyeContact(4000);
    if (s === "thinking") head.lookAhead(900);
  },
  visible(on) {
    if (!head) return;
    hidden = !on;
    if (!on) { head.stop(); return; }
    head.start();
    // Back from chat: drop what was skipped and pick up the current piece at the spot being
    // heard now, so the lips match the voice (nothing moves if she has already finished).
    timers.forEach(clearTimeout);
    timers = [];
    if (loaded) head.streamInterrupt();
    pieces = pieces.filter((q) => q.end > Date.now());
    pieces.forEach(schedule);
  },
  nod() {
    const now = Date.now();
    if (!loaded || now - lastNod < 3000) return;
    lastNod = now;
    head.playGesture("yes", 0.7);
  },
};

function schedule(p) {
  timers.push(setTimeout(() => play(p), Math.max(0, p.atMs - Date.now())));
}

// Plays a piece from wherever its sound is now (trims the part already heard).
function play(p) {
  if (!loaded || hidden) return;
  const off = Date.now() - p.atMs;
  const visemes = [], vtimes = [], vdurations = [];
  p.visemes.forEach((v, i) => {
    const t = p.vtimes[i], d = p.vdurations[i];
    if (t + d <= off) return;
    const start = Math.max(0, t - Math.max(0, off));
    visemes.push(v);
    vtimes.push(start);
    vdurations.push(t + d - Math.max(0, off) - start);
  });
  if (!visemes.length) return;
  head.streamInterrupt();
  head.streamAudio({ visemes, vtimes, vdurations });
}

function post(type, detail) {
  window.webkit?.messageHandlers?.avatar?.postMessage({ type, detail });
}

document.addEventListener("visibilitychange", () => {
  if (!head) return;
  if (document.hidden) head.stop(); else head.start();
});

ready = init().then(() => post("ready")).catch((e) => post("error", String(e)));
