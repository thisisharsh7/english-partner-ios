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
  // quirk: the TalkingHead gesture she answers a third tap on the start screen with (avatar.poke).
  maya: { pose: "side", left: true, mix: { side: 0.5, hip: 0.3, straight: 0.2 }, quirk: "side" },
  bella: { pose: "side", left: false, mix: { side: 0.6, straight: 0.4 }, quirk: "thumbup" },
  emma: { pose: "straight", left: true, mix: { straight: 0.5, side: 0.5 }, quirk: "ok" },
  mia: { pose: "hip", left: true, mix: { hip: 0.4, side: 0.4, straight: 0.2 }, quirk: "index" },
  zoe: { pose: "hip", left: false, mix: { hip: 0.5, side: 0.3, straight: 0.2 }, quirk: "thumbup" },
  holly: { pose: "straight", left: false, mix: { straight: 0.6, side: 0.4 }, quirk: "side" },
  priya: { pose: "side", left: true, mix: { side: 0.5, straight: 0.5 }, quirk: "namaste" },
  ananya: { pose: "straight", left: true, mix: { straight: 0.5, side: 0.3, hip: 0.2 }, quirk: "namaste" },
  chloe: { pose: "side", left: false, mix: { side: 0.4, hip: 0.4, straight: 0.2 }, quirk: "shrug" },
  michael: { pose: "straight", left: true, mix: { straight: 0.5, side: 0.3, wide: 0.2 }, quirk: "thumbup" },
  george: { pose: "side", left: false, mix: { side: 0.6, straight: 0.4 }, quirk: "ok" },
  ethan: { pose: "wide", left: true, mix: { wide: 0.4, side: 0.4, straight: 0.2 }, quirk: "shrug" },
  arjun: { pose: "side", left: true, mix: { side: 0.4, straight: 0.4, wide: 0.2 }, quirk: "namaste" },
};
let headX = 0;  // the current model's head, for centring the camera on it
// How closely she watches and how much she reacts, by level (Swift sends avatar.level(n)): 0 friendly
// (free talk, today's warmth), 1 realistic (interview and exam lessons), 2 tough but polite. Never hostile:
// higher levels only react less. base: TalkingHead mood whose face and motion she uses; smile: mouthSmile
// baseline (null keeps happy's 0.2); listen: [ms, ms apart] of glances away while the learner talks, the
// rest is eye contact (people look at a speaker 75-86% of the time; Andrist 2013: a 1.1 s glance every
// ~7 s); speak: share of eye contact while she talks; nod: [min ms apart, smallest, largest tilt in rad]
// of listening nods; note: ms of the glance down after the learner's answer; headMove: chance her head
// follows a gaze shift. (research: character_watching_presence.md)
const LEVELS = [
  { base: "happy", smile: null, listen: [1200, 4500], speak: 0.6, nod: [3000, 0.06, 0.11], note: 600, headMove: 0.5 },
  { base: "neutral", smile: 0.04, listen: [1100, 7000], speak: 0.7, nod: [6000, 0.04, 0.07], note: 800, headMove: 0.3 },
  { base: "neutral", smile: 0, listen: [1000, 10000], speak: 0.75, nod: [12000, 0.03, 0.045], note: 900, headMove: 0.2 },
];
let lvl = 0;
const rand = (a, b) => a + Math.random() * (b - a);
// Calmer eyes than TalkingHead's own (which wander up to ±0.6 rad and look at you 20% of the time when
// idle): smaller glances, eye contact at the level's share while she talks. While the learner talks the
// gaze controller below holds eye contact over these.
const EYES = { name: "eyes",
  idle: { alt: [
    { p: 0.5, delay: [200, 5000], dt: [200, [2000, 5000], [3000, 8000, 1, 2]],
      vs: { headMove: [() => LEVELS[lvl].headMove], eyesRotateY: [[-0.3, 0.3]], eyesRotateX: [[-0.1, 0.3]], eyeContact: [null, 1] } },
    { delay: [200, 5000], dt: [200, [2000, 5000, 1, 2]],
      vs: { headMove: [() => LEVELS[lvl].headMove], eyesRotateY: [[-0.3, 0.3]], eyesRotateX: [[-0.1, 0.3]] } },
  ] },
  speaking: { alt: [
    { p: () => LEVELS[lvl].speak, delay: [200, 3000], dt: [0, [3000, 8000, 1, 2], [1000, 2500]],
      vs: { eyeContact: [1, null], headMove: [null, () => LEVELS[lvl].headMove, null], eyesRotateY: [null, [-0.35, 0.35]], eyesRotateX: [null, [-0.1, 0.3]] } },
    { delay: [200, 3000], dt: [200, [1000, 2500, 1, 2]],
      vs: { headMove: [() => LEVELS[lvl].headMove, null], eyesRotateY: [[-0.35, 0.35]], eyesRotateX: [[-0.1, 0.3]] } },
  ] },
};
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
let frozen = false;  // a debug fixture screen: the page stopped drawing for good (freeze)
let reduceMotion = false;  // Reduce Motion (Swift): no gestures, face reactions only
let switched = Promise.resolve();  // the latest character switch, so a hello waves on the new character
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

// The level's mood (happy or neutral) with this character's idle pose mix and the calmer eyes (blinks,
// breathing and happy's speaking poses unchanged).
function idleMood(name) {
  const idle = IDLE[name], L = LEVELS[lvl], key = `${L.base}${lvl}-${name}`, src = head.animMoods[L.base];
  if (!head.animMoods[key]) {
    const alt = idle && Object.entries(idle.mix).map(([pose, p]) => ({ p, delay: [5000, 30000], vs: { pose: [pose] } }));
    const pose = (a) => (!alt ? a : a.idle ? { ...a, idle: { alt } } : { name: "pose", alt });
    head.animMoods[key] = {
      ...src,
      baseline: L.smile === null ? src.baseline : { ...src.baseline, mouthSmile: L.smile },
      anims: src.anims.map((a) => (a.name === "pose" ? pose(a) : a.name === "eyes" ? EYES : a)),
    };
  }
  return key;
}

// The gaze controller. "listen" (the learner talks, or she waits for them): eye contact held, with a
// short glance away at the level's rate. "note": the learner just finished; a glance down as if noting
// the answer, then back to their eyes. "speak": TalkingHead's speaking gaze, but each piece she says
// ends looking at the learner (the last ~2.4 s, so a question hands the turn over with eye contact).
// "off": the start screen, TalkingHead alone. Cheap: a few short animations and timers per turn.
let gazeMode = "off", glanceTimer = null, gazeTimers = [], nodGap = 3000;
function dropAnims(...names) {
  head.animQueue = head.animQueue.filter((x) => !names.includes(x.template?.name));
}
// TalkingHead turns her head toward wherever her eyes wandered with a 2-8 s "headmove" that also turns
// eye contact off; it would cancel the eye contact below, so that kind is dropped.
function lookBack() {
  head.animQueue = head.animQueue.filter((x) => !(x.template?.name === "headmove" && x.vs.eyeContact));
}
function hold() {
  dropAnims("gazehold");
  lookBack();
  head.animQueue.push(head.animFactory({ name: "gazehold", dt: [0, 3600000], vs: { eyeContact: [1] } }));
}
function listenGaze() {
  hold();
  if (gazeMode === "listen") return;  // keep the glance rhythm going
  gazeMode = "listen";
  clearTimeout(glanceTimer);
  glanceTimer = setTimeout(glance, LEVELS[lvl].listen[1] * rand(0.3, 0.8));
}
// A short glance away while listening: mostly sideways, then up, then down (Andrist 2013), eyes only
// and small, sometimes with a blink. Never within 600 ms of a nod.
function glance() {
  if (gazeMode !== "listen") return;
  const [len0, gap] = LEVELS[lvl].listen;
  if (Date.now() - lastNod < 600) { glanceTimer = setTimeout(glance, 700); return; }  // right after a nod: a moment later
  glanceTimer = setTimeout(glance, gap * rand(0.75, 1.25));
  if (hidden || !loaded) return;
  const len = len0 * rand(0.75, 1.25), r = Math.random(), side = (Math.random() < 0.5 ? -1 : 1) * rand(0.15, 0.3);
  const [y, x] = r < 0.57 ? [side, rand(-0.05, 0.05)] : r < 0.86 ? [side / 3, -rand(0.1, 0.18)] : [side / 3, rand(0.2, 0.3)];
  head.animQueue.push(head.animFactory({ name: "glance", dt: [120, len - 120, 120],
    vs: { eyeContact: [0], headMove: [0], eyesRotateY: [y, y, 0], eyesRotateX: [x, x, 0] } }));
  if (Math.random() < 0.5) {
    head.animQueue.push(head.animFactory({ name: "gblink", dt: [50, 100, 100], vs: { eyeBlinkLeft: [1, 1, 0], eyeBlinkRight: [1, 1, 0] } }));
  }
}
// The learner's answer ended: a glance down as if noting it, then eye contact (glances resume if she's
// still thinking). It fills the time the reply takes anyway; say() cuts it short before her first word.
function noting() {
  gazeMode = "note";
  clearTimeout(glanceTimer);
  dropAnims("glance", "lookat");
  const ms = LEVELS[lvl].note * rand(0.85, 1.15), down = rand(0.25, 0.35), side = rand(-0.08, 0.08);
  head.animQueue.push(head.animFactory({ name: "noting", dt: [350, ms, 400],
    vs: { eyeContact: [0], headMove: [0], eyesRotateX: [down, down, 0], eyesRotateY: [side, side, 0], headRotateX: [0.04, 0.04, 0] } }));
  hold();  // the glance's "no eye contact" wins until it ends
  glanceTimer = setTimeout(() => { if (gazeMode === "note") { gazeMode = "off"; listenGaze(); } }, ms + 750 + 1500);
}
function stopGaze() {
  gazeMode = "off";
  clearTimeout(glanceTimer);
  dropAnims("gazehold", "glance", "noting");
}
// A listening nod: one small nod of varied size, a moment after a clause ends, at most one per the
// level's gap; at level 0 sometimes with a small smile.
function listenNod() {
  const [gap, lo, hi] = LEVELS[lvl].nod, now = Date.now();
  if (!loaded || hidden || now - lastNod < nodGap) return;
  lastNod = now;
  nodGap = gap * rand(1, 1.3);
  dropAnims("glance");
  const delay = rand(100, 350);
  head.animQueue.push(head.animFactory({ name: "lnod", delay, dt: [[120, 200], [250, 400]], vs: { headMove: [0], headRotateX: [rand(lo, hi), 0] } }));
  if (lvl === 0 && Math.random() < 0.4) {
    head.animQueue.push(head.animFactory({ name: "nodsmile", delay, dt: [300, 600, 400], vs: { mouthSmile: [0.15, 0.15, 0] } }));
  }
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
  if (head.moodName !== idleMood(name)) head.setMood(idleMood(name));  // the level changed while it loaded
  head.armature.visible = true;
  await ticks(1);  // one frame of the centred model (its textures uploaded) before the still fades
}

window.avatar = {
  character: (voice) => (switched = character(voice).catch((e) => post("error", String(e)))),
  // Long-press on a face: she waves and looks at you (her hello plays natively). Start screen only.
  hello() {
    switched.then(() => {
      if (!loaded || reduceMotion) return;
      head.playGesture("handup", 1.5, Math.random() < 0.5);
      head.makeEyeContact(2000);
    });
  },
  motion(on) {
    reduceMotion = !on;
  },
  // A tap on her on the start screen: she looks at you and smiles with a small head tilt; the third tap in a
  // row (Swift counts, 4 s apart at most) gets her own gesture. Reduce Motion: the look and smile only.
  poke(n) {
    if (!loaded || hidden || frame !== "start" || holding) return;
    head.makeEyeContact(1500);
    head.animQueue.push(head.animFactory({ name: "pokesmile", dt: [200, 800, 400], vs: { mouthSmile: [0.4, 0.4, 0] } }));
    if (reduceMotion) return;
    dropAnims("poketilt");
    head.animQueue.push(head.animFactory({ name: "poketilt", dt: [300, 600, 400], vs: { headRotateZ: [0.06, 0.06, 0] } }));
    if (n >= 3 && shown) head.playGesture(IDLE[shown.url.replace(".glb", "")]?.quirk || "handup", 1.5);
  },
  // The learner said bye: she waves back as her reply is heard (`atMs`), not while still noting their answer.
  // interrupt() clears it with the gaze timers, so a reply cut off before then doesn't wave.
  wave(atMs) {
    gazeTimers.push(setTimeout(() => {
      if (!loaded || reduceMotion || hidden || gazeMode === "note") return;
      head.playGesture("handup", 1.2, Math.random() < 0.5);
    }, Math.max(0, atMs - Date.now())));
  },
  // Mouth shapes of one spoken piece (from Kokoro's own timing); `atMs` is when its sound is heard.
  say(visemes, vtimes, vdurations, atMs) {
    const end = atMs + Math.max(0, ...vtimes.map((t, i) => t + vdurations[i]));
    const p = { visemes, vtimes, vdurations, atMs, end };
    pieces = pieces.filter((q) => q.end > Date.now()).concat(p);
    schedule(p);
    // Eye contact from 400 ms before she starts (the noting glance ends there), her speaking gaze
    // from the first word, and eye contact again for the last ~2.4 s of the piece.
    const at = (ms, f) => gazeTimers.push(setTimeout(() => loaded && f(), Math.max(0, ms - Date.now())));
    at(atMs - 400, () => { if (gazeMode !== "speak") { dropAnims("noting", "glance"); hold(); } });
    at(atMs, () => { gazeMode = "speak"; clearTimeout(glanceTimer); dropAnims("gazehold", "glance", "noting"); });
    at(Math.max(atMs, end - 2400), () => {
      dropAnims("gazelock");
      lookBack();
      head.animQueue.push(head.animFactory({ name: "gazelock", dt: [0, Math.max(100, end + 300 - Date.now())], vs: { eyeContact: [1] } }));
    });
  },
  interrupt() {
    calm = false;
    timers.forEach(clearTimeout);
    timers = [];
    gazeTimers.forEach(clearTimeout);
    gazeTimers = [];
    pieces = [];
    if (loaded) head.streamInterrupt();
  },
  state(s) {
    if (!loaded) return;
    if (FPS[s]) head.animFrameDur = 1000 / FPS[s];
    if (FPS[s]) setSharpness(s === "thinking" ? THINKING : SHARP);
    if (s === "listening") listenGaze();
    else if (s === "thinking") noting();
    else if (s !== "speaking") stopGaze();  // speaking: say() times the gaze to her words
  },
  // 0 friendly, 1 realistic, 2 tough but polite (see LEVELS).
  level(n) {
    n = Math.max(0, Math.min(LEVELS.length - 1, n | 0));
    if (n === lvl) return;
    lvl = n;
    nodGap = LEVELS[lvl].nod[0];
    if (loaded && shown) head.setMood(idleMood(shown.url.replace(".glb", "")));
  },
  // The learner paused (first quiet moment): "complete" (the words so far end a clause) gets a nod,
  // "filler" and "unfinished" (a word search, "umm") never do.
  pause(kind) {
    if (kind === "complete") listenNod();
  },
  visible(on) {
    if (!head) return;
    hidden = !on;
    if (!on) { snapshot(); head.stop(); return; }
    if (frozen) return;
    head.start();
    // Back from chat: drop what was skipped and pick up the current piece at the spot being
    // heard now, so the lips match the voice (nothing moves if she has already finished).
    timers.forEach(clearTimeout);
    timers = [];
    if (loaded) head.streamInterrupt();
    pieces = pieces.filter((q) => q.end > Date.now());
    pieces.forEach(schedule);
  },
  // Debug fixture screens (-saybolFixture, Fixture.swift): no gestures, and 2.5 s after she is on screen the page
  // stops drawing, so screenshots hold one frame. Nothing starts it again.
  freeze() {
    reduceMotion = true;
    frozen = true;
    const stop = () => setTimeout(loaded ? () => head.stop() : stop, loaded ? 2500 : 200);
    stop();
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
  // Older callers: a pause that ended a clause.
  nod() {
    listenNod();
  },
  // A silence-ladder rung: the learner hasn't started. Levels 0-1: one clear, soft "go on" nod (a bit
  // bigger than a listening nod), level 0 with a small smile and soft brows. Level 2: a slow blink and a
  // slight head tilt, no nod. Never during a glance; keeps eye contact.
  nudge() {
    if (!loaded || hidden) return;
    dropAnims("glance");
    lookBack();
    head.makeEyeContact(3000);
    if (lvl < 2) {
      head.animQueue.push(head.animFactory({ name: "nudge", dt: [[160, 240], [300, 450]],
        vs: { headMove: [0], headRotateX: [rand(0.07, 0.1), 0] } }));
      if (lvl === 0) head.animQueue.push(head.animFactory({ name: "nudgesmile", dt: [300, 900, 400],
        vs: { mouthSmile: [0.15, 0.15, 0], browInnerUp: [0.15, 0.15, 0] } }));
    } else {
      head.animQueue.push(head.animFactory({ name: "nudge", dt: [250, 300, 350],
        vs: { eyeBlinkLeft: [1, 1, 0], eyeBlinkRight: [1, 1, 0] } }));
      head.animQueue.push(head.animFactory({ name: "tilt", dt: [400, 1200, 600], vs: { headRotateZ: [0.04, 0.04, 0] } }));
    }
    lastNod = Date.now();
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
  if (document.hidden) head.stop(); else if (!frozen) head.start();
});

ready = init().then(() => post("ready")).catch((e) => post("error", String(e)));
