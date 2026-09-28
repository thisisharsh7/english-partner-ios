# Speaky landing page

A static page (`index.html`, `style.css`, `main.js`) with no build step. three.js 0.180.0 and TalkingHead
load from jsDelivr, pinned to the same versions the app uses. Everything else is in `assets/` (about 1.5 MB).

## Preview

```sh
cd site && python3 -m http.server 8790   # then open http://127.0.0.1:8790
```

ES modules don't load from `file://`, so open the page through a server.

## Edit the content

The `SITE` block at the top of `main.js` holds the characters, the share text and the "Try it: answer
Maya" script. The FAQ and other copy are in `index.html`.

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
- The hero loads only the ~32 KB poster `assets/maya-call.webp` at first (`maya-start.webp` for the start screen;
  both rendered with the app's own camera framing). The live avatar
  (`assets/avatar/maya.glb`, 1.1 MB after `gltf-transform webp` + `meshopt`) loads after the visitor first
  scrolls, taps, types or moves the mouse, so its main-thread work never delays the first paint.
  It never loads on Save-Data. With reduced motion it waits for a "Show Maya in 3D" tap.
- Portraits and the poster were rendered from the app's own avatars with TalkingHead.
- Maya's model (`brunette.glb`) and the DialogLab models (Bella, Michael, George) are CC BY-NC 4.0: fine for
  this non-commercial beta page but not for commercial use. Priya, Mia, Zoe, Ethan, Arjun and Holly come
  from public GitHub projects with no stated licence, and Emma (`vroid.glb`) from the TalkingHead repo (see
  `scripts/fetch_web_assets.py`).

## Deploy and sign-ups (Cloudflare)

- Live at https://speaky-223.pages.dev (Cloudflare Pages project `speaky`). Publish with `./deploy.sh` after `npx wrangler login` once.
- The form posts to `/api/join` (`functions/api/join.js`), which saves `{email, ref, created_at}` in the D1 database `speaky-waitlist` (table in `schema.sql`). Duplicates are kept once; a hidden `website` field catches bots.
- See the list: `npx wrangler d1 execute speaky-waitlist --remote --command "SELECT * FROM waitlist ORDER BY created_at"`
  (or Cloudflare dashboard → Storage & Databases → D1 → speaky-waitlist).
- Export for a spreadsheet: add `--json > waitlist.json` to the command above.
