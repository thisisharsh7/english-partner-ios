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
// a call zooms in a little. Higher cameraY moves the face up, higher cameraDistance makes it
// smaller. cameraX is worked out per character so their head is centred (see view()).
const FRAMES = {
  start: { cameraDistance: 1.0, cameraY: 0.55 },
  call: { cameraDistance: 0.5, cameraY: 0.42 },
};
let frame = "start";
// Each character's own idle (TalkingHead pose templates): the pose they appear in, which leg carries the
// weight, and how often the idle loop picks each pose afterwards. TalkingHead carries the previous model's
// pose over to the next one, so without this every character appears in the last one's pose.
const IDLE = {
  maya: { pose: "side", left: true, mix: { side: 0.5, hip: 0.3, straight: 0.2 } },
  bella: { pose: "side", left: false, mix: { side: 0.6, straight: 0.4 } },
  emma: { pose: "straight", left: true, mix: { straight: 0.5, side: 0.5 } },
  mia: { pose: "hip", left: true, mix: { hip: 0.4, side: 0.4, straight: 0.2 } },
  zoe: { pose: "hip", left: false, mix: { hip: 0.5, side: 0.3, straight: 0.2 } },
  holly: { pose: "straight", left: false, mix: { straight: 0.6, side: 0.4 } },
  priya: { pose: "side", left: true, mix: { side: 0.5, straight: 0.5 } },
  ananya: { pose: "straight", left: true, mix: { straight: 0.5, side: 0.3, hip: 0.2 } },
  chloe: { pose: "side", left: false, mix: { side: 0.4, hip: 0.4, straight: 0.2 } },
  michael: { pose: "straight", left: true, mix: { straight: 0.5, side: 0.3, wide: 0.2 } },
  george: { pose: "side", left: false, mix: { side: 0.6, straight: 0.4 } },
  ethan: { pose: "wide", left: true, mix: { wide: 0.4, side: 0.4, straight: 0.2 } },
  arjun: { pose: "side", left: true, mix: { side: 0.4, straight: 0.4, wide: 0.2 } },
};
let headX = 0;  // the current model's head, for centring the camera on it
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
let calm = false;  // she may be being interrupted: her mouth moves less while her voice is ducked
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

// The "happy" mood with this character's idle pose mix (blinks, breathing, smile and speaking poses unchanged).
function idleMood(name) {
  const idle = IDLE[name], key = "happy-" + name, happy = head.animMoods.happy;
  if (!idle) return "happy";
  if (!head.animMoods[key]) {
    const alt = Object.entries(idle.mix).map(([pose, p]) => ({ p, delay: [5000, 30000], vs: { pose: [pose] } }));
    head.animMoods[key] = { ...happy, anims: happy.anims.map((a) => (a.name === "pose" ? { ...a, idle: { alt } } : a)) };
  }
  return key;
}

// Put the new model straight into its own pose (it has only just appeared, so no transition) and note
// where its head is once that pose is on screen.
async function startPose(name) {
  const idle = IDLE[name];
  if (idle) {
    head.poseName = idle.pose;
    head.poseCurrentTemplate = null;  // not "the same template again", which would mirror it
    head.poseWeightOnLeft = idle.left;  // false: TalkingHead mirrors the template onto the right leg
    head.setPoseFromTemplate(head.poseTemplates[idle.pose], 1);
  }
  await ticks(2);  // the pose is applied on the next animation frame
  const p = head.objectHead.position.clone();
  head.objectHead.getWorldPosition(p);
  headX = p.x;
}

// Waits for n TalkingHead animation frames (at most half a second, in case it's paused).
async function ticks(n) {
  let last = head.animClock;
  for (const t0 = performance.now(); n > 0 && performance.now() - t0 < 500; ) {
    await new Promise(requestAnimationFrame);
    if (head.animClock !== last) { last = head.animClock; n--; }
  }
}

// A switch is one crossfade: just before the model is swapped, a still of the old character covers the
// canvas (room included, so it hides everything under it); the new one is posed and centred underneath,
// then the still fades out. A DOM canvas faded by CSS runs on the compositor, so it stays smooth even
// while the new model's textures upload.
let still = null, holding = false;
function cover() {
  if (holding) return;  // still covering an earlier switch: keep that picture, the model under it isn't ready
  const gl = head.renderer.domElement;
  if (!still) {
    still = document.createElement("canvas");
    still.style.cssText = "position:absolute;inset:0;width:100%;height:100%;pointer-events:none";
    still.addEventListener("transitionend", () => { if (!holding) still.width = still.height = 0; });  // free it
    document.getElementById("avatar").after(still);
  }
  still.width = gl.width;
  still.height = gl.height;
  const g = still.getContext("2d"), w = gl.width, h = gl.height;
  if (roomImage) {  // like body's "center / cover"
    const s = Math.max(w / roomImage.width, h / roomImage.height);
    g.drawImage(roomImage, (w - roomImage.width * s) / 2, (h - roomImage.height * s) / 2, roomImage.width * s, roomImage.height * s);
  } else {  // the plain gradient: "ellipse at center, #232a38 0%, #12151b 75%"
    const bg = g.createRadialGradient(0, 0, 0, 0, 0, 1);  // a unit circle stretched to CSS's farthest-corner ellipse
    bg.addColorStop(0, "#232a38");
    bg.addColorStop(0.75, "#12151b");
    g.setTransform(w / Math.SQRT2, 0, 0, h / Math.SQRT2, w / 2, h / 2);
    g.fillStyle = bg;
    g.fillRect(-1, -1, 2, 2);
    g.setTransform(1, 0, 0, 1, 0, 0);
  }
  head.renderer.render(head.scene, head.camera);  // WebGL keeps no frame, so draw one and copy it now
  g.drawImage(gl, 0, 0);
  still.style.transition = "none";
  still.style.opacity = 1;
  holding = true;
}
function uncover() {
  holding = false;
  head.armature.visible = true;
  still.style.transition = "opacity 300ms ease-in-out";
  still.style.opacity = 0;
}

// FRAMES with cameraX worked out so this model's head is in the middle of the screen. snap: jump there
// (a new character), otherwise glide (start -> call).
function view(snap = false) {
  const f = FRAMES[frame], t = Math.tan((head.camera.fov * Math.PI) / 360);
  if (snap) head.cameraClock = null;
  head.setView("upper", { ...f, cameraX: -headX / (t * (f.cameraDistance + 4.5)) });
}

let switching = 0;  // the latest character() call; older ones stop at their next step
const STALE = new Error("stale");

async function character(voice) {
  await ready;
  const a = AVATARS[voice] || AVATARS.af_heart;
  if (shown === a) return;
  shown = a;
  const my = ++switching;
  try {
    await load(a, my);
  } finally {
    if (my === switching && holding) uncover();
  }
}

async function load(a, my) {
  const name = a.url.replace(".glb", "");
  if (!loaded) document.getElementById("loading").hidden = false;  // first character only; later the old one stays until the swap
  try {
    await head.showAvatar({
      url: "./characters/" + a.url,
      body: a.body,
      avatarMood: idleMood(name),
      lipsyncLang: "en",
      modelDynamicBones: HAIR[name] || [],
    }, null, () => {
      // Loaded, and the old model is still on screen: skip it if another character was tapped meanwhile.
      if (my !== switching) throw STALE;
      if (loaded) cover();
    });
  } catch (e) {
    if (e === STALE) return;
    throw e;
  }
  if (holding) head.armature.visible = false;  // until it's posed and centred
  // Crisper textures on angled surfaces (hair, shoulders); costs next to nothing. Set before the first
  // frame so they upload once.
  const aniso = Math.min(4, head.renderer.capabilities.getMaxAnisotropy());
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
      for (const k of ["map", "normalMap"]) if (m[k]) m[k].anisotropy = aniso;
    }
  });
  await startPose(name);
  if (my !== switching) return;
  view(true);  // refit to this model's height and centre its head (under the still, so no jump)
  if (!streaming) {
    // Only after a character is loaded (TalkingHead needs its face). No audio here: lips follow
    // the mouth shapes Swift sends, timed from Kokoro's own per-sound durations.
    await head.streamStart({ gain: 0, lipsyncType: "visemes", waitForAudioChunks: false });
    streaming = true;
  }
  loaded = true;
  document.getElementById("loading").hidden = true;
  head.armature.visible = true;
  await ticks(1);  // one frame of the centred model (its textures uploaded) before the still fades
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
    calm = false;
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
    if (loaded) view();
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
  // The learner may be interrupting (her voice just ducked): brows up a little, eyes on the
  // learner, a calmer mouth. Cheap: one morph value, the eye-contact animation, and the queued
  // mouth shapes scaled down.
  heard() {
    if (!loaded || calm) return;
    calm = true;
    head.setValue("browInnerUp", 0.4, 3000);
    head.makeEyeContact(3000);
    scaleMouth(0.5);
  },
  // Not an interruption after all (a cough, "mm-hmm", a TV): brows and mouth back to normal.
  relax() {
    if (!loaded || !calm) return;
    calm = false;
    head.setValue("browInnerUp", null);
    scaleMouth(2);
  },
  // She stopped for the learner: one small nod, still attentive.
  stopped() {
    if (!loaded) return;
    calm = false;
    head.setValue("browInnerUp", 0.3, 800);
    head.makeEyeContact(4000);
    head.animQueue.push(head.animFactory({ name: "stopnod", dt: [180, 260], vs: { headMove: [0], headRotateX: [0.12, 0] } }));
    lastNod = Date.now();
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

// Scales the mouth shapes already queued (TalkingHead's viseme animations) by k.
function scaleMouth(k) {
  for (const a of head.animQueue) {
    if (a.template?.name !== "viseme") continue;
    for (const key in a.vs) a.vs[key] = a.vs[key].map((v) => (typeof v === "number" ? Math.min(1, v * k) : v));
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
  if (calm) scaleMouth(0.5);
}

function post(type, detail) {
  window.webkit?.messageHandlers?.avatar?.postMessage({ type, detail });
}

document.addEventListener("visibilitychange", () => {
  if (!head) return;
  if (document.hidden) head.stop(); else head.start();
});

ready = init().then(() => post("ready")).catch((e) => post("error", String(e)));
