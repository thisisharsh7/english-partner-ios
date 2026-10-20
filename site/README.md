# Saybol landing page

A static page (`index.html`, `style.css`, `main.js`) with no build step. Nothing loads from other sites: three.js
0.180.0 and TalkingHead are copied byte for byte from the app's `EnglishPartner/Web/vendor` into
`assets/lib/` (versioned folders, cached for a year by `_headers`), and the Nunito heading font is a local
Latin subset (`assets/fonts/`, SIL OFL). Check the network panel after any change: zero third-party requests,
including after the 3D loads.

## Preview

```sh
cd site && python3 -m http.server 8790   # then open http://127.0.0.1:8790
```

ES modules don't load from `file://`, so open the page through a server.

## Edit the content

The `SITE` block at the top of `main.js` holds the characters, the share text and the "Try it" rounds
(`SITE.demos`, one per lesson in "Pick your round"). Copy each round's title, minutes, opener, closer and goals
from `Lessons/lessons.json` word for word; every `better` line must be exactly what `SayBetter.ruleFix`
(Lesson.swift) makes of that answer, and answers without one must get none (run the rules on them).
The FAQ and other copy are in `index.html`; regenerate the FAQPage JSON-LD in its `<head>` when the FAQ changes.
Every number on the page has a "?" link to `numbers.html` (/numbers): update its date and facts with the page.
`measure.html` (/measure, linked from the footer and privacy.html) copies the accent and tips test numbers from
docs/STATUS.md word for word: update it and its date when they change there, and never add a number STATUS doesn't have.
`llms.txt` repeats the facts for AI assistants. "How a call works" still shows rebuilt small-talk screens:
replace them with real lesson captures (TODO in index.html). `main.js` can play pre-rendered voice lines from
`assets/voice/<key>.m4a` if `window.SAYBOL_VOICE` lists them; none are rendered yet, so Sound uses the browser's voice.

Keep every claim true to the app as it is today, and check it against the Swift code: no made-up sign-up
counts, quotes, ratings or outcome promises. Show real numbers or real quotes only once they exist, with
permission. The hero phone is a scripted preview and says so ("Preview" tag, "Your turn" instead of
"Listening", no call timer), because the page never uses the microphone.

## Collect emails

Until `FORM_ENDPOINT` in `main.js` is set, a sign-up is only saved in that visitor's browser
(localStorage), so nobody receives it, and the confirmation says so ("Preview only: … your email was not
sent"). Set the endpoint before sharing the page. To collect emails, set `FORM_ENDPOINT` to one of these:

- **Formspree:** create a form, then use `https://formspree.io/f/<form-id>`. The page POSTs JSON
  `{ email, source, ref, joinedAt }`.
- **Google Sheets via Apps Script:** in a sheet, open Extensions > Apps Script and add
  `function doPost(e) { SpreadsheetApp.getActiveSheet().appendRow([new Date(), e.parameter.email, e.parameter.ref]); return ContentService.createTextOutput("ok"); }`.
  Deploy it as a web app (access: Anyone) and use the `.../exec` URL. The page sends it a plain form POST
  (`no-cors`), because Apps Script doesn't answer CORS preflights.

Shared links carry `?ref=share`, which is sent as `ref`, so you can count sign-ups that came from sharing.

## Deploy

- **Netlify or Cloudflare Pages:** drag the `site/` folder onto the dashboard (Netlify Drop, or Pages >
  Upload assets). No build command is needed.
- **GitHub Pages:** it can only publish from `/` or `/docs`, so serve `site/` with a Pages workflow
  (`actions/upload-pages-artifact` with `path: site`). Pages on a private repo needs a paid plan.

After deploying, make `og:image` in `index.html` an absolute URL (for example
`https://your-domain/assets/og.png`), because some link previews ignore relative image paths.

## Notes

- The phone screens are HTML/CSS rebuilds of the app's start, video call and chat screens (ContentView.swift,
  ChatView.swift), sized in iOS points. The hero phone works like the app: Captions, Mute, Chat/Video, End, Call.
- The hero loads only the ~30 KB poster `assets/maya-call.webp` at first (`maya-start.webp` for the start screen;
  both rendered with the app's own camera framing). The live avatar
  (`assets/avatar/maya.glb`, 1.2 MB, the app's `Web/characters/maya.glb`, with its hair swing in `maya-hair.json`)
  loads after the visitor first scrolls, taps, types or moves the mouse, so its main-thread work never delays
  the first paint. It gets the app's lighting and ANIME_SHADE shading (Web/avatar.js).
  It never loads on Save-Data. With reduced motion it waits for a "Show Maya in 3D" tap.
- Portraits are the app's `portrait_<voice>` images. The poster and the character clips (`assets/characters/<voice>.mp4`,
  10 s loops, first frame as `.webp`) were rendered from the app's own characters with TalkingHead, with the app's
  lighting and shading.
- Nothing waits blank for an image: the call poster has an inline 18×39 copy as its CSS background (style.css), and
  each character card paints its colours and an inline 18×24 still (`PREVIEWS` in main.js) before its still and clip
  fade in. Remake those previews when a poster or still changes.
- The characters are based on pixiv's official VRoid Studio sample models (free for commercial use and
  modification, no credit required), recoloured and restyled for Saybol. Face and lip-sync setup from the
  TalkingHead project (MIT, rig and shapes CC0).

## Deploy and sign-ups (Cloudflare)

- Live at https://saybol.pages.dev (Cloudflare Pages project `saybol`). Publish with `./deploy.sh` after `npx wrangler login` once.
- The form posts to `/api/join` (`functions/api/join.js`), which saves `{email, ref, created_at}` in the D1 database `saybol-waitlist` (table in `schema.sql`). Duplicates are kept once; a hidden `website` field catches bots.
- See the list: `npx wrangler d1 execute saybol-waitlist --remote --command "SELECT * FROM waitlist ORDER BY created_at"`
  (or Cloudflare dashboard → Storage & Databases → D1 → saybol-waitlist).
- Export for a spreadsheet: add `--json > waitlist.json` to the command above.
