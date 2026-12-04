#!/usr/bin/env bash
# First-time setup for your own copy of shmoney. Run from the app directory
# after `npm install` and `npx wrangler login`. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")/.."

DB_NAME="shmoney"

echo "== D1 database"
if npx wrangler d1 info "$DB_NAME" >/dev/null 2>&1; then
  echo "   $DB_NAME already exists"
else
  npx wrangler d1 create "$DB_NAME" >/dev/null
  echo "   created $DB_NAME"
fi
DB_ID="$(npx wrangler d1 info "$DB_NAME" --json | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>console.log(JSON.parse(s).uuid))')"
# Always write it: a clone carries the id of whoever shared the repo, which
# does not exist in your Cloudflare account.
if [ -z "$DB_ID" ]; then echo "could not read the database id" >&2; exit 1; fi
if ! grep -q "\"database_id\": \"$DB_ID\"" wrangler.jsonc; then
  sed -i.bak -E "s/\"database_id\": \"[^\"]*\"/\"database_id\": \"$DB_ID\"/" wrangler.jsonc && rm -f wrangler.jsonc.bak
  echo "   wrote database_id into wrangler.jsonc"
fi

echo "== Migrations"
npx wrangler d1 migrations apply "$DB_NAME" --remote

# Deploy before the secrets: `wrangler secret put` needs the Worker to exist.
# Until the secrets are in, the login screen rejects every password.
echo "== Deploy"
DEPLOY_LOG="$(mktemp)"
npx wrangler deploy 2>&1 | tee "$DEPLOY_LOG"
APP_URL_SEEN="$(grep -Eo 'https://[A-Za-z0-9.-]+\.workers\.dev' "$DEPLOY_LOG" | head -1 || true)"
rm -f "$DEPLOY_LOG"

echo "== Secrets (leave blank to keep an existing value)"
ask_secret() {
  local name="$1" hint="$2" value
  read -r -s -p "   $name ($hint): " value; echo
  if [ -n "$value" ]; then printf '%s' "$value" | npx wrangler secret put "$name" >/dev/null && echo "   set $name"; fi
}
ask_secret APP_PASSWORD "login password"
ask_secret SESSION_SECRET "any long random string; press enter to generate"
if ! npx wrangler secret list 2>/dev/null | grep -q SESSION_SECRET; then
  node -e 'console.log(require("crypto").randomBytes(32).toString("hex"))' | npx wrangler secret put SESSION_SECRET >/dev/null
  echo "   generated SESSION_SECRET"
fi
ask_secret PLAID_CLIENT_ID "Plaid dashboard -> Developers -> Keys"
ask_secret PLAID_SECRET "Plaid production secret"

cat <<EOF

Done. Your app: ${APP_URL_SEEN:-the workers.dev URL printed by the deploy step}
Next:
  1. In Plaid (Developers -> API -> Allowed redirect URIs) add:
       ${APP_URL_SEEN:-https://<your worker url>}/link/oauth
  2. Open the app, sign in, Settings -> Link account.
EOF
