// NitNotch feedback → a GitHub issue in a private repo.
//
// Secrets and settings (see README.md):
//   GITHUB_TOKEN  fine-grained token with Issues: read/write on GITHUB_REPO only (secret)
//   GITHUB_REPO   "owner/name" of the private feedback repo (var)
//   LIMITS        KV namespace used for per-IP rate limiting (binding)

const MAX_MESSAGE = 4000;
const MAX_PER_HOUR = 5;
const KINDS = new Set(["bug", "idea", "other"]);

export default {
  async fetch(request, env) {
    if (request.method !== "POST") return text("Method not allowed", 405);
    if (!(request.headers.get("content-type") || "").includes("application/json")) {
      return text("Expected JSON", 415);
    }
    const raw = await request.text();
    if (raw.length > 16_000) return text("Too large", 413);

    let body;
    try {
      body = JSON.parse(raw);
    } catch {
      return text("Bad JSON", 400);
    }
    // The honeypot: people never fill it in
    if (body.website) return text("OK", 200);

    const kind = KINDS.has(body.kind) ? body.kind : "other";
    const message = clean(body.message, MAX_MESSAGE);
    if (!message) return text("Empty message", 400);
    const email = clean(body.email, 200);
    const appVersion = clean(body.appVersion, 40);
    const macOS = clean(body.macOS, 80);

    const ip = request.headers.get("cf-connecting-ip") || "unknown";
    const bucket = `ip:${ip}:${Math.floor(Date.now() / 3_600_000)}`;
    const count = Number((await env.LIMITS.get(bucket)) || 0);
    if (count >= MAX_PER_HOUR) return text("Slow down", 429);
    await env.LIMITS.put(bucket, String(count + 1), { expirationTtl: 3_600 });

    const lines = [message, "", "---"];
    if (appVersion) lines.push(`NitNotch ${appVersion}`);
    if (macOS) lines.push(`macOS ${macOS}`);
    if (email) lines.push(`Reply to: ${email}`);

    const response = await fetch(`https://api.github.com/repos/${env.GITHUB_REPO}/issues`, {
      method: "POST",
      headers: {
        authorization: `Bearer ${env.GITHUB_TOKEN}`,
        accept: "application/vnd.github+json",
        "user-agent": "nitnotch-feedback",
        "x-github-api-version": "2022-11-28",
      },
      body: JSON.stringify({
        title: `[${kind}] ${message.split("\n")[0].slice(0, 70)}`,
        body: lines.join("\n"),
      }),
    });
    if (!response.ok) return text("Couldn't file it", 502);
    return text("OK", 200);
  },
};

function clean(value, max) {
  return typeof value === "string" ? value.trim().slice(0, max) : "";
}

function text(body, status) {
  return new Response(body, { status, headers: { "content-type": "text/plain" } });
}
