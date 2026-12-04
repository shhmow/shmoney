# Deploying your own shmoney

This guide takes you from a fresh clone to a working dashboard with your own banks in it. It is written so that you, or an AI assistant helping you, can follow it top to bottom. Budget 30 to 45 minutes, most of it waiting on sign-up emails and bank logins.

Everything runs in accounts you own. Nothing is shared with the person who gave you the code: you get your own Worker, your own database, your own Plaid keys.

**Cost:** $0. Cloudflare's free tier covers the app. Plaid's Trial plan is free and allows 10 bank connections for the life of the Plaid account.

## Notes for an AI assistant

- All commands run from the directory that holds `wrangler.jsonc`. That is the repo root in a standalone copy, or `app/` if the repo has one.
- The person types every secret themselves: the app password, the Plaid keys, bank logins inside Plaid Link. Do not ask for these in chat and do not put them in files that get committed. `scripts/setup.sh` and `wrangler secret put` prompt for them in the terminal.
- `wrangler login`, Plaid sign-up and Plaid Link all need a browser and a human.
- Dashboards change. Where this guide names a menu path in Cloudflare or Plaid, check the current docs if the path is not there: [Workers](https://developers.cloudflare.com/workers/), [D1](https://developers.cloudflare.com/d1/), [Cloudflare Access](https://developers.cloudflare.com/cloudflare-one/), [Plaid](https://plaid.com/docs/).
- Never copy data or a database dump between people's deployments.

## What you are building

| Piece | What it is | Where it lives |
|---|---|---|
| Worker `shmoney` | The whole app: API (Hono, TypeScript) plus the static front end in `public/` | Your Cloudflare account |
| D1 database `shmoney` | SQLite. Accounts, transactions, holdings, budgets, settings, Plaid access tokens | Your Cloudflare account |
| Cron trigger | Syncs every bank at 11:00, 17:00 and 22:00 UTC, rolls budgets over on the 1st | Set in `wrangler.jsonc` |
| Plaid | Reads balances, transactions and holdings from your banks | Your Plaid account |

Outbound calls from the Worker: Plaid, Yahoo Finance (prices, tickers only), Google's favicon service (merchant logos, domain names only).

## Before you start

1. **Node 20 or newer** and git. Check with `node -v`.
2. **A Cloudflare account.** Free, sign up at https://dash.cloudflare.com/sign-up. No domain needed; the app gets a `workers.dev` address.
3. **A Plaid account.** Free, sign up at https://dashboard.plaid.com/signup. See the next section.

## Step 1: Plaid

1. Sign up. When asked what you are building, say personal finance for your own use. Company name can be your own name.
2. Make sure you are on the **Trial plan** (free, real bank data, 10 connections). As of late 2026 the Trial plan needs no application or approval wait, and the big banks that sign in through OAuth (Chase, Bank of America, Capital One, Amex, Fidelity, Schwab) work straight away. If the dashboard asks you to request production access or fill in a company profile first, do that; some OAuth banks then take a few days to switch on.
3. Go to **Developers → Keys**. You need two values:
   - `client_id`
   - the **Production** secret. Not the Sandbox one. The app only talks to `production.plaid.com`; a sandbox secret fails with `INVALID_API_KEYS`.

   Keep the tab open. You paste both into the terminal in step 3.
4. The redirect URI comes later (step 4), once you know your app's address.

Things to know about Plaid before you link anything:

- **10 connections for life.** One connection is one bank login, however many accounts are under it. Deleting a bank and linking it again uses another one. If a bank only needs you to sign in again, use **Relink** in Settings, which costs nothing.
- **History is fixed at first link.** The app asks for 2 years. Some banks give 90 days whatever you ask (Capital One, and so Discover cards). You cannot extend it later without deleting and relinking.
- **US institutions only**, as the code stands (`country_codes: ["US"]` in `src/lib/plaid.ts`).

## Step 2: Get the code and sign in to Cloudflare

```bash
git clone https://github.com/shhmow/shmoney.git
```

```bash
cd shmoney
```

```bash
npm install
```

```bash
npx wrangler login
```

`wrangler login` opens a browser. Approve it for your Cloudflare account.

If the repo has an `app/` directory, `cd app` as well. Every command below runs from the directory that holds `wrangler.jsonc`.

## Step 3: Run the setup script

```bash
scripts/setup.sh
```

It does five things, in order:

1. Creates a D1 database called `shmoney` in your account.
2. Writes that database's id into `wrangler.jsonc`. The file arrives with someone else's id in it, which does not exist in your account; the script always replaces it.
3. Applies every migration in `migrations/`.
4. Deploys the Worker. On a brand new Cloudflare account wrangler asks you to pick a `workers.dev` subdomain here. Pick anything; it becomes part of your app's address.
5. Asks for your secrets and stores them on the Worker:
   - `APP_PASSWORD`: the password for the login screen. Make it long. It is the only thing between the internet and your finances unless you add Cloudflare Access (below).
   - `SESSION_SECRET`: press Enter and it generates one.
   - `PLAID_CLIENT_ID` and `PLAID_SECRET`: from step 1.

At the end it prints your app's address, something like `https://shmoney.<your-subdomain>.workers.dev`.

The script is safe to run again. Leaving a secret blank keeps the existing value.

### The same thing by hand

If the script fails partway, or you would rather run each step yourself:

```bash
npx wrangler d1 create shmoney
```

Copy the `database_id` it prints into `wrangler.jsonc`, replacing the one that is there. Then:

```bash
npx wrangler d1 migrations apply shmoney --remote
```

```bash
npx wrangler deploy
```

```bash
npx wrangler secret put APP_PASSWORD
```

```bash
npx wrangler secret put SESSION_SECRET
```

```bash
npx wrangler secret put PLAID_CLIENT_ID
```

```bash
npx wrangler secret put PLAID_SECRET
```

For `SESSION_SECRET` use any long random string, for example the output of `openssl rand -hex 32`.

## Step 4: Register the redirect URI in Plaid

In the Plaid dashboard, **Developers → API → Allowed redirect URIs**, add:

```
https://<your app address>/link/oauth
```

It has to match exactly: `https`, your full `workers.dev` host, no trailing slash. Banks that sign in through OAuth send you back to this address, and Plaid refuses to start Link if it is not on the list.

## Step 5: Sign in and link your banks

1. Open your app address. Sign in with the password you chose.
2. **Settings → Link account.** Plaid Link opens. Pick your bank and sign in there. You type your bank credentials into Plaid's window, never into shmoney.
3. The first sync runs as soon as the link completes. A bank with two years of history can take a minute.
4. Repeat for each bank. Settings shows how many of the 10 connections you have used.

After that the cron keeps everything current three times a day, and **Sync now** in Settings does it on demand.

## Step 6: Check it worked

- `https://<your app address>/api/version` returns a small JSON build tag without signing in. If it does, the Worker is deployed.
- Overview shows your accounts and a net worth figure.
- Activity shows transactions with categories.
- Settings → Banks shows each bank as active with a recent sync time.

To watch the Worker's logs while you click around:

```bash
npx wrangler tail shmoney
```

## Making it yours

A new database starts with general categories and no rules. A few pages need a little setup before they say anything useful.

- **Categories and rules** (Settings). Recategorize a transaction in Activity and the app offers to make a rule for that merchant. Rules survive relinking a bank; one-off edits do not.
- **Income sources.** Everything Plaid calls income lands in one `Income` category. If you have more than one source (two jobs, freelance work), make an income category for each in Settings and add a rule that matches the deposit name. Cash flow, Recurring and Taxes all use these to tell paychecks apart.
- **Taxes.** The page estimates from your income categories. Pick your filing status and state on the page, and set each source to W2 or 1099. Tax payments are read from the `Taxes` category; payments Plaid recognizes as tax go there automatically, and you can move others in by hand or by rule. About half the US states are modeled, with simplified brackets. If yours is missing, the state figure will be wrong; the federal and self-employment figures do not depend on it. It is a planning estimate, not tax advice.
- **Retirement card** (Invest). The Roth IRA card appears when a linked account is a Roth. The inherited IRA card appears once you enter the year of death in Settings; it finds the account by name (Fidelity calls these "BDA", other custodians "Inherited IRA" or "Beneficiary IRA"). If you have neither, both cards stay hidden.
- **Recurring.** Detected from your history. Dismiss what is wrong, track what it missed.
- **Bank links.** "Open in bank" and "How to dispute" links are built in for Amex, Bank of America, Capital One, Chase, Discover and Fidelity. For any other bank, add your own under Settings → Bank links.
- **Analysis card** (Invest) is written by Claude Code, not by the app. If you use Claude Code, open it in the repo and run `/invest-review`; `/assets` starts a conversation about your portfolio. Both read your database through wrangler, so they work once `wrangler login` is done. The card stays empty otherwise.

## Optional: Cloudflare Access in front of the app

The password login is enough to run the app. Cloudflare Access adds a second gate: Cloudflare makes you sign in (email code, Google, and so on) before any request reaches the Worker. It is free for up to 50 users.

1. Cloudflare dashboard → **Zero Trust**. The first visit asks you to choose a team name; that gives you a team domain, `<team>.cloudflareaccess.com`.
2. **Access → Applications → Add an application → Self-hosted.** Set the application domain to your full `workers.dev` host, with no path so the whole site is covered.
3. Add a policy: action Allow, include **Emails**, your address.
4. Open the application's settings and copy its **Application Audience (AUD) tag**.
5. Tell the Worker about it:

```bash
npx wrangler secret put ACCESS_TEAM_DOMAIN
```

```bash
npx wrangler secret put ACCESS_AUD
```

```bash
npx wrangler secret put ALLOWED_EMAILS
```

   `ACCESS_TEAM_DOMAIN` is `<team>.cloudflareaccess.com`. `ALLOWED_EMAILS` is a comma-separated list; the Worker checks it itself, so a mistake in the Access policy still cannot let someone else in.

With these set, signing in through Access skips the app password. Settings shows which sign-in is active.

One trade-off: Plaid's webhooks cannot get through Access, so new transactions arrive on the next cron run or when you press Sync now, not within minutes. Without Access, webhooks work with no setup.

## Local development

```bash
cp .dev.vars.example .dev.vars
```

```bash
npx wrangler d1 migrations apply shmoney --local
```

```bash
npm run dev
```

The app is at http://localhost:8787 with the password from `.dev.vars`. With placeholder Plaid keys everything works except linking and syncing. To work against a copy of your own data:

```bash
npx wrangler d1 export shmoney --remote --output=/tmp/shmoney-dump.sql
```

```bash
rm -rf .wrangler/state/v3/d1 && npx wrangler d1 execute shmoney --local --file=/tmp/shmoney-dump.sql
```

That dump contains your Plaid access tokens and all your transactions. Delete it when you are done and never commit or share it.

`npx tsc --noEmit -p .` typechecks. `scripts/smoke.sh` hits every read endpoint of a running local server.

## Updating

```bash
git pull
```

```bash
npx wrangler d1 migrations apply shmoney --remote
```

```bash
npx wrangler deploy
```

Migrations only add; your data stays. Your `wrangler.jsonc` carries one local change (your database id). Git keeps it across pulls. If a pull ever complains about that file, run `git stash`, pull, then `git stash pop`.

Do not commit `wrangler.jsonc` back to a shared repo with your id in it: it would break the next person's checkout until they run setup.

## Troubleshooting

| What you see | Cause and fix |
|---|---|
| Deploy or migrations fail with a database not found error | `wrangler.jsonc` still has someone else's `database_id`. Run `scripts/setup.sh`, or paste your own id from `npx wrangler d1 info shmoney`. |
| Login always says wrong password, or returns an error | A secret is missing. `npx wrangler secret list` should show `APP_PASSWORD`, `SESSION_SECRET`, `PLAID_CLIENT_ID`, `PLAID_SECRET`. Set any that are not there. |
| Link account fails immediately | Usually the redirect URI. It must be registered in Plaid exactly as `https://<host>/link/oauth`. Check `npx wrangler tail shmoney` for the Plaid error code. |
| `INVALID_API_KEYS` | The Sandbox secret was used. Set the Production secret: `npx wrangler secret put PLAID_SECRET`. |
| Your bank is not in Plaid Link, or says it is not available | Plaid has not enabled that institution for your account yet. Check its status in the Plaid dashboard. |
| A bank shows "login required" | The bank expired the connection. Press **Relink** on it in Settings. Do not delete and re-add; that uses a connection. |
| A bank only has 90 days of history | That bank's limit. See the Plaid notes above. |
| A newly funded investment account shows $0 | Some brokerages (Fidelity for one) do not report pending deposits. It corrects itself a day or so after the money settles. |
| Holdings values look a day old | Prices refresh from Yahoo on each sync. Press Sync now. |
| The page looks stale after a deploy | The service worker cached the old front end. Reload twice, or close and reopen the tab. |
| Transactions arrive late | With Access on, they come with the cron (three times a day). Press Sync now. |

## Security notes

- Secrets live only in Cloudflare (`wrangler secret put`). `.dev.vars` is git-ignored; keep it that way.
- Plaid access tokens are stored in your D1 database. Anyone with access to your Cloudflare account can read them. Turn on two-factor authentication for Cloudflare and Plaid.
- The Plaid connection is read-only. The app cannot move money.
- To stop: Settings → delete each bank (this also revokes it at Plaid), then delete the Worker and the D1 database in the Cloudflare dashboard.
