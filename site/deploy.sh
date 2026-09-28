#!/bin/sh
# Publish the landing page to Cloudflare Pages (https://speaky-223.pages.dev).
# Static files go to public/, the sign-up function to functions/; repo-only files stay out.
set -e
cd "$(dirname "$0")"
out=$(mktemp -d)
rsync -a --exclude README.md --exclude .DS_Store --exclude functions --exclude wrangler.toml \
  --exclude schema.sql --exclude deploy.sh ./ "$out/public/"
cp -R functions "$out/functions"
cp wrangler.toml "$out/"
cd "$out" && npx --yes wrangler pages deploy --project-name speaky --branch main --commit-dirty=true
rm -rf "$out"
