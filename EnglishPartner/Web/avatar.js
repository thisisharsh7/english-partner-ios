// The avatar inside the iPhone app. Audio plays natively (echo cancellation); this page only
// moves the face. Swift calls window.avatar.* (see AvatarView.swift).
import { TalkingHead } from "talkinghead";
import HAIR from "./characters/hair.js";

const AVATARS = {
  af_heart: { url: "maya.glb", body: "F" },
  af_bella: { url: "bella.glb", body: "F" },
  bf_emma: { url: "emma.glb", body: "F" },
  am_michael: { url: "michael.glb", body: "M" },
  bm_george: { url: "george.glb", body: "M" },
  hf_alpha: { url: "priya.glb", body: "F" },
  af_sarah: { url: "mia.glb", body: "F" },
  af_kore: { url: "zoe.glb", body: "F" },
  am_puck: { url: "ethan.glb", body: "M" },
  hm_omega: { url: "arjun.glb", body: "M" },
  bf_isabella: { url: "holly.glb", body: "F" },
  hf_beta: { url: "ananya.glb", body: "F" },
  af_aoede: { url: "chloe.glb", body: "F" },
};
// Smooth while speaking, low while thinking so the brain gets the shared GPU.
const FPS = { speaking: 30, listening: 20, idle: 20, thinking: 10 };
// Render at the screen's full 3x so faces are sharp; 2x only while the brain is thinking
// (3x costs ~1.8x the GPU time of 2x; measured in research notes avatar_clarity_backgrounds.md).
const SHARP = 3, THINKING = 2;
// Camera framing: the start screen keeps the face in the top third, clear of the picker below;
// a call zooms in a little. cameraX recenters the "happy" pose, which leans to one side.
// Higher cameraY moves the face up, higher cameraDistance makes it smaller.
const FRAMES = {
  start: { cameraDistance: 1.0, cameraY: 0.55, cameraX: -0.12 },
  call: { cameraDistance: 0.5, cameraY: 0.42, cameraX: -0.12 },
};
let frame = "start";
// Soft anime shading for the VRoid characters (picked in charbuild's harness, "anime" v3): a fixed
// key light from the upper left darkens surfaces turned away (warm shadow), the baked ambient
// occlusion in the vertex colours darkens creases, and a faint rim lifts the edges. A few ops per pixel.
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
// Soft-focus room photos (CC0, see bg/LICENSE.txt) or the plain dark gradient.
const BACKGROUNDS = {
  cafe: "url(bg/cafe.jpg) center / cover",
  lounge: "url(bg/lounge.jpg) center / cover",
  reading: "url(bg/reading.jpg) center / cover",
  plain: "radial-gradient(ellipse at center, #232a38 0%, #12151b 75%)",
};

let head = null;
let shown = null;
let timers = [];
let lastNod = 0;
let ready = null;
let loaded = false;  // face commands wait until a character is on screen
let streaming = false;
let hidden = false;  // chat mode: the face is paused, so mouth shapes are skipped, not queued
let pieces = [];
let roomImage = null;  // the current room photo, drawn under the avatar in chat snapshots     // spoken pieces still playing or coming up, to resync when the face shows again

async function init() {
  head = new TalkingHead(document.getElementById("avatar"), {
    ttsEndpoint: "",
    lipsyncModules: ["en"],
    cameraView: "upper",
    cameraRotateEnable: false,  // dragging on the face shouldn't spin the camera
    modelPixelRatio: SHARP / window.devicePixelRatio,
    modelFPS: 20,
    avatarMood: "happy",
    // A white key light and softer ambient: the default bluish key washed faces out flat.
    lightAmbientIntensity: 1.5,
    lightDirectColor: 0xf2f2ff,
    lightDirectIntensity: 22,
  });
  head.renderer.toneMappingExposure = 0.8;
}

function setSharpness(ratio) {
  if (head.renderer.getPixelRatio() === ratio) return;
  head.renderer.setPixelRatio(ratio);
  head.onResize();
}

async function character(voice) {
  await ready;
  const a = AVATARS[voice] || AVATARS.af_heart;
  if (shown === a) return;
  shown = a;
  document.getElementById("loading").hidden = false;
  await head.showAvatar({
    url: "./characters/" + a.url,
    body: a.body,
    avatarMood: "happy",
    lipsyncLang: "en",
    modelDynamicBones: HAIR[a.url.replace(".glb", "")] || [],
  });
  // VRoid textures are drawn flat (anime); tone mapping washes the skin out to grey, so show the
  // texture colour directly, then shade it softly so the character still looks 3D (see ANIME_SHADE).
  head.armature.traverse((o) => {
    if (!o.isMesh) return;
    for (const m of [].concat(o.material)) {
      m.toneMapped = false;
      m.emissiveMap = m.map;
      m.emissive.setScalar(0.75);
      m.color.multiplyScalar(0.1);
      if (!/eye|mouth|brow|lash/i.test(m.name)) {  // eyes and mouth stay flat and crisp
        m.onBeforeCompile = (sh) => {
          sh.fragmentShader = sh.fragmentShader.replace("#include <emissivemap_fragment>", ANIME_SHADE);
        };
        m.customProgramCacheKey = () => "anime";
      }
      m.needsUpdate = true;
    }
  });
  head.setView("upper", FRAMES[frame]);  // refit to this model's height
  if (!streaming) {
    // Only after a character is loaded (TalkingHead needs its face). No audio here: lips follow
    // the mouth shapes Swift sends, timed from Kokoro's own per-sound durations.
    await head.streamStart({ gain: 0, lipsyncType: "visemes", waitForAudioChunks: false });
    streaming = true;
  }
  // Crisper textures on angled surfaces (hair, shoulders); costs next to nothing.
  const aniso = Math.min(4, head.renderer.capabilities.getMaxAnisotropy());
  head.armature.traverse((o) => {
    if (!o.isMesh) return;
    for (const k of ["map", "normalMap"]) {
      const t = o.material[k];
      if (t) { t.anisotropy = aniso; t.needsUpdate = true; }
    }
  });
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
    if (FPS[s]) setSharpness(s === "thinking" ? THINKING : SHARP);
    if (s === "listening") head.makeEyeContact(4000);
    if (s === "thinking") head.lookAhead(900);
  },
  visible(on) {
    if (!head) return;
    hidden = !on;
    if (!on) { snapshot(); head.stop(); return; }
    head.start();
    // Back from chat: drop what was skipped and pick up the current piece at the spot being
    // heard now, so the lips match the voice (nothing moves if she has already finished).
    timers.forEach(clearTimeout);
    timers = [];
    if (loaded) head.streamInterrupt();
    pieces = pieces.filter((q) => q.end > Date.now());
    pieces.forEach(schedule);
  },
  frame(name) {
    frame = name;
    if (loaded) head.setView("upper", FRAMES[name]);
  },
  background(name) {
    document.body.style.background = BACKGROUNDS[name] || BACKGROUNDS.plain;
    roomImage = null;
    if (name in BACKGROUNDS && name !== "plain") {
      const img = new Image();
      img.onload = () => { roomImage = img; };
      img.src = `bg/${name}.jpg`;
    }
  },
  nod() {
    const now = Date.now();
    if (!loaded || now - lastNod < 3000) return;
    lastNod = now;
    head.playGesture("yes", 0.7);
  },
};

// A still of the room and character for the chat background (blurred in Swift). WebGL keeps no
// frame after it's shown (and WKWebView.takeSnapshot skips WebGL), so draw one frame and copy it
// in the same task. Small (1x JPEG): it's blurred anyway.
function snapshot() {
  if (!loaded) return;
  try {
    const w = window.innerWidth, h = window.innerHeight;
    const c = document.createElement("canvas");
    c.width = w; c.height = h;
    const g = c.getContext("2d");
    g.fillStyle = "#12151b";
    g.fillRect(0, 0, w, h);
    if (roomImage) {
      const s = Math.max(w / roomImage.width, h / roomImage.height);
      const iw = roomImage.width * s, ih = roomImage.height * s;
      g.drawImage(roomImage, (w - iw) / 2, (h - ih) / 2, iw, ih);
    }
    head.renderer.render(head.scene, head.camera);
    g.drawImage(head.renderer.domElement, 0, 0, w, h);
    post("snapshot", c.toDataURL("image/jpeg", 0.7));
  } catch (e) {
    post("error", "snapshot: " + e);
  }
}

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
