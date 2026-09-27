// The avatar inside the iPhone app. Audio plays natively (echo cancellation); this page only
// moves the face. Swift calls window.avatar.* (see AvatarView.swift).
import { TalkingHead } from "talkinghead";

const AVATARS = {
  af_heart: { url: "brunette.glb", body: "F" },
  af_bella: { url: "brunette.glb", body: "F" },
  bf_emma: { url: "vroid.glb", body: "F", baseline: { headRotateX: -0.1, eyeBlinkLeft: 0.05, eyeBlinkRight: 0.05 } },
  am_michael: { url: "david.glb", body: "M" },
  bm_george: { url: "david.glb", body: "M" },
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
  if (shown === a.url) return;
  shown = a.url;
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
    // the word timings Swift sends (lipsyncType "words").
    await head.streamStart({ gain: 0, lipsyncType: "words", lipsyncLang: "en", waitForAudioChunks: false });
    streaming = true;
  }
  loaded = true;
  document.getElementById("loading").hidden = true;
}

window.avatar = {
  character: (voice) => character(voice).catch((e) => post("error", String(e))),
  // Words of one spoken piece, starting `delayMs` from now, with times relative to that start.
  say(words, wtimes, wdurations, delayMs) {
    timers.push(setTimeout(() => {
      if (!loaded) return;
      head.streamInterrupt();
      head.streamAudio({ words, wtimes, wdurations });
    }, Math.max(0, delayMs)));
  },
  interrupt() {
    timers.forEach(clearTimeout);
    timers = [];
    if (loaded) head.streamInterrupt();
  },
  state(s) {
    if (!loaded) return;
    if (FPS[s]) head.animFrameDur = 1000 / FPS[s];
    if (s === "listening") head.makeEyeContact(4000);
    if (s === "thinking") head.lookAhead(900);
  },
  nod() {
    const now = Date.now();
    if (!loaded || now - lastNod < 3000) return;
    lastNod = now;
    head.playGesture("yes", 0.7);
  },
};

function post(type, detail) {
  window.webkit?.messageHandlers?.avatar?.postMessage({ type, detail });
}

document.addEventListener("visibilitychange", () => {
  if (!head) return;
  if (document.hidden) head.stop(); else head.start();
});

ready = init().then(() => post("ready")).catch((e) => post("error", String(e)));
