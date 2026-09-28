// POST /api/join — saves a waitlist email in Cloudflare D1 (binding DB). The page sends
// { email, ref } as JSON; the same email twice is kept once. A filled hidden "website" field
// means a bot: answer OK without saving.
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

export async function onRequestPost({ request, env }) {
  let data;
  try {
    data = await request.json();
  } catch {
    return json({ ok: false, error: "Bad request" }, 400);
  }
  if (data.website) return json({ ok: true });
  const email = String(data.email || "").trim().toLowerCase();
  if (email.length > 254 || !EMAIL.test(email)) return json({ ok: false, error: "Invalid email" }, 400);
  const ref = String(data.ref || "").slice(0, 40) || null;
  await env.DB.prepare("INSERT OR IGNORE INTO waitlist (email, ref) VALUES (?, ?)").bind(email, ref).run();
  return json({ ok: true });
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}
