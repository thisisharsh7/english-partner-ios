// Gaze and nod check for the avatar page (EnglishPartner/Web) in headless Chrome.
// Replays one turn the way CallEngine drives the page: her reply (two pieces, the second a question),
// ~22 s of the learner talking with pauses (complete, filler, a 1 s hesitation, unfinished), the turn
// end ("thinking") and her next reply. Each animation frame it works out whether she is making eye
// contact (TalkingHead's own rule over its animation queue: any "eyeContact: 0" wins, then any 1)
// and which nods are playing, then prints the share of eye contact while the learner talks, the
// glances, the nods and the eye contact at the end of her question and before her reply.
//
// usage: PUPPETEER=<path to puppeteer-core's ESM entry> node scripts/check_gaze.mjs [--level 0|1|2] [--web <dir>] [--strict]
//   --web: another copy of the Web folder (e.g. an older avatar.js) to measure the before.
//   --strict: exit 1 if an assertion fails (needs the new page: level(), pause()).
// Needs Google Chrome; one browser, closed at the end.
import http from "http"; import fs from "fs"; import path from "path"; import { fileURLToPath } from "url";

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const o = { level: "1", web: path.join(ROOT, "EnglishPartner/Web"), voice: "af_heart" };
const args = process.argv.slice(2);
for (let i = 0; i < args.length; i++) o[args[i].slice(2)] = args[i + 1]?.startsWith("--") || i + 1 >= args.length ? true : args[++i];
const { default: puppeteer } = await import(process.env.PUPPETEER || "puppeteer-core");

// Static server; avatar.js gets one line so the page's TalkingHead instance can be read.
const TYPES = { ".js": "text/javascript", ".mjs": "text/javascript", ".html": "text/html", ".glb": "model/gltf-binary", ".jpg": "image/jpeg", ".json": "application/json" };
const server = http.createServer((req, res) => {
  const file = path.join(o.web, decodeURIComponent(req.url.split("?")[0]));
  if (!file.startsWith(o.web) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); return res.end(); }
  let body = fs.readFileSync(file);
  if (path.basename(file) === "avatar.js") body = body + "\nwindow.__dbg = { get head() { return head; } };\n";
  res.writeHead(200, { "Content-Type": TYPES[path.extname(file)] || "application/octet-stream" });
  res.end(body);
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const port = server.address().port;

const browser = await puppeteer.launch({
  executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless: "new",
  args: ["--enable-webgl", "--ignore-gpu-blocklist", "--use-angle=metal", "--autoplay-policy=no-user-gesture-required"],
});
let failed = false;
try {
  const page = await browser.newPage();
  await page.setViewport({ width: 390, height: 844, deviceScaleFactor: 1 });
  page.on("pageerror", (e) => console.log("pageerror:", String(e).slice(0, 300)));
  await page.goto(`http://127.0.0.1:${port}/index.html`, { waitUntil: "load" });
  await page.waitForFunction("window.__dbg && window.__dbg.head && window.avatar", { timeout: 30000 });
  await page.evaluate((v) => { avatar.background("plain"); avatar.frame("call"); avatar.character(v); }, o.voice);
  await page.waitForFunction("window.__dbg.head.avatar?.url && window.__dbg.head.isStreaming", { timeout: 60000 });
  await new Promise((r) => setTimeout(r, 2500));  // settle

  const result = await page.evaluate(async (level) => {
    const h = window.__dbg.head, A = window.avatar, isNew = typeof A.level === "function";
    const visemes = (ms) => {  // a plain run of mouth shapes, 120 ms each
      const v = [], t = [], d = [], shapes = ["aa", "E", "O", "PP", "I", "kk", "U", "SS"];
      for (let x = 0, i = 0; x < ms; x += 120, i++) { v.push(shapes[i % shapes.length]); t.push(x); d.push(120); }
      return [v, t, d];
    };
    const T = {
      piece1: [300, 3600], piece2: [3900, 6300],   // her reply; the second piece is her question
      listenFrom: 6500, listenTo: 28500,           // the learner talks
      pauses: [[10600, "complete"], [15400, "filler"], [20900, "complete"], [24400, "complete"], [27000, "unfinished"]],
      hesitate: 16400,                             // ~1 s into the filler pause: state("listening")
      turnEnd: 29700, reply: 31100, end: 33500,
    };
    const t0 = Date.now() + 200, at = (ms, f) => setTimeout(f, t0 + ms - Date.now());
    const pauseCalls = [];
    if (isNew) A.level(level);
    at(0, () => A.state("speaking"));
    for (const [a, b] of [T.piece1, T.piece2]) at(a - 250, () => A.say(...visemes(b - a), t0 + a));
    at(T.listenFrom, () => A.state("listening"));
    for (const [ms, kind] of T.pauses) at(ms, () => { pauseCalls.push([ms, kind]); isNew ? A.pause(kind) : A.nod(); });
    at(T.hesitate, () => A.state("listening"));
    at(T.turnEnd, () => A.state("thinking"));
    at(T.reply - 600, () => A.say(...visemes(2000), t0 + T.reply));
    at(T.reply, () => A.state("speaking"));

    // One sample per animation frame: eye contact by TalkingHead's rule, the nods playing, the smile.
    const frames = [];
    const isNod = (x) => x.template?.name === "lnod" || (x.gesture && x.template === h.animEmojis.yes);
    await new Promise((done) => {
      (function tick() {
        const t = Date.now() - t0;
        if (t > T.end) return done();
        if (t >= 0) {
          let ec = null, nod = false;
          for (const x of h.animQueue) {
            if (h.animClock < x.ts[0]) continue;
            let j = 0;
            while (j + 1 < x.ts.length && h.animClock >= x.ts[j + 1]) j++;
            const v = x.vs.eyeContact?.[j];
            if (v !== null && v !== undefined && ec !== false) ec = Boolean(v);
            if (isNod(x)) nod = true;
          }
          frames.push([t, ec === true, nod, h.mtAvatar.mouthSmile?.value ?? 0]);
        }
        requestAnimationFrame(tick);
      })();
    });
    return { frames, T, pauseCalls, isNew };
  }, Number(o.level));

  const { frames, T, isNew } = result;
  const share = (a, b) => { const f = frames.filter(([t]) => t >= a && t < b); return f.filter((x) => x[1]).length / Math.max(1, f.length); };
  const runs = (a, b, want) => {  // [start, length] of stretches where eye contact === want
    const out = []; let s = null;
    for (const [t, ec] of frames) {
      if (t < a || t >= b) continue;
      if (ec === want && s === null) s = t;
      if (ec !== want && s !== null) { out.push([s, t - s]); s = null; }
    }
    if (s !== null) out.push([s, b - s]);
    return out;
  };
  const nods = []; let prev = false;
  for (const [t, , nod] of frames) { if (nod && !prev) nods.push(t); prev = nod; }
  const listen = share(T.listenFrom, T.listenTo);
  const glances = runs(T.listenFrom + 300, T.listenTo, false);
  const qEnd = share(T.piece2[1] - 2400, T.piece2[1]);
  const preReply = share(T.reply - 400, T.reply);
  const noted = runs(T.turnEnd, T.reply, false).sort((a, b) => b[1] - a[1])[0];  // the glance down after the answer
  const smile = frames.filter(([t]) => t >= T.listenFrom && t < T.listenTo).reduce((s, f) => s + f[3], 0) / Math.max(1, frames.filter(([t]) => t >= T.listenFrom && t < T.listenTo).length);
  const nodAfter = result.pauseCalls.map(([ms, kind]) => {
    const n = nods.find((t) => t >= ms && t < ms + 1500);
    return `${kind}@${(ms / 1000).toFixed(1)}s: ${n === undefined ? "no nod" : `nod +${n - ms} ms`}`;
  });
  console.log(`page: ${isNew ? "new (level " + o.level + ")" : "old"}, ${frames.length} samples`);
  console.log(`eye contact while the learner talks: ${(listen * 100).toFixed(0)}%`);
  console.log(`glances away: ${glances.length} (${glances.map(([s, l]) => `${(s / 1000).toFixed(1)}s ${l}ms`).join(", ")})`);
  console.log(`eye contact in the last 2.4 s of her question: ${(qEnd * 100).toFixed(0)}%; 400 ms before her reply: ${(preReply * 100).toFixed(0)}%`);
  console.log(`noting glance after the turn end: ${noted ? `+${noted[0] - T.turnEnd} ms, ${noted[1]} ms long` : "none"}`);
  console.log(`nods: ${nods.length} at ${nods.map((t) => (t / 1000).toFixed(1) + "s").join(", ")}`);
  console.log(`after pauses: ${nodAfter.join("; ")}`);
  console.log(`mean mouthSmile while listening: ${smile.toFixed(3)}`);

  if (o.strict) {
    const want = [[0.7, 0.85], [0.8, 0.92], [0.84, 0.97]][Number(o.level)];
    const fillerNod = nodAfter.some((s) => s.startsWith("filler") && !s.endsWith("no nod")) || nodAfter.some((s) => s.startsWith("unfinished") && !s.endsWith("no nod"));
    const checks = [
      [`listening eye contact in [${want}]`, listen >= want[0] && listen <= want[1]],
      ["no glance over 1.8 s while listening", glances.every(([, l]) => l <= 1800)],
      ["eye contact for the end of her question (>= 90%)", qEnd >= 0.9],
      ["eye contact before her reply", preReply >= 0.9],
      ["no nod after a filler or unfinished pause", !fillerNod],
      ["at least one nod at a complete pause", nods.length >= 1],
    ];
    for (const [name, ok] of checks) { console.log(`${ok ? "ok  " : "FAIL"} ${name}`); if (!ok) failed = true; }
  }
} finally {
  await browser.close();
  server.close();
}
process.exit(failed ? 1 : 0);
