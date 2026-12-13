# Feedback worker

Receives "Send Feedback…" from the app and files it as an issue in a private GitHub repo.
Runs on Cloudflare Workers' free plan. It stores nothing except a per-IP counter that
expires after an hour (5 messages per hour per address).

## Deploy

1. Create a private repo for feedback (e.g. `nitnotch-feedback`) and a fine-grained GitHub
   token with **Issues: Read and write** on that repo only.
2. Set `GITHUB_REPO` in `wrangler.toml`, then:

```bash
npx wrangler login
npx wrangler kv namespace create LIMITS      # paste the id into wrangler.toml
npx wrangler secret put GITHUB_TOKEN         # paste the token
npx wrangler deploy                          # prints https://nitnotch-feedback.<you>.workers.dev
```

3. Build the app with `NITNOTCH_FEEDBACK_URL=https://nitnotch-feedback.<you>.workers.dev`
   (see `release.env.example`).

Test locally with `npx wrangler dev` and:

```bash
curl -X POST localhost:8787 -H 'content-type: application/json' \
  -d '{"kind":"idea","message":"Hello from curl"}'
```
