---
title: Sign in with X
updated: 2026-12-05
---

# Sign in with X

Players sign in with X. The team signs in with GitHub. Reviewers can use the access code while it is on. Decision: [decisions.md](decisions.md) (2026-12-05, "Players sign in with X").

## How it works

1. The player clicks **Sign in with X** on `/sign-in`. The app goes to `GET /auth/x`.
2. The app makes a state and a PKCE verifier (S256), keeps them in the session, and sends the player to X.
3. X sends the player back to `GET /auth/x/callback`. The app checks the state, sends the code and the verifier to X, and reads `GET /2/users/me` (`user.fields=username`). After that call succeeds, the app revokes the access token (`POST /2/oauth2/revoke`). A failed revoke is logged with no token in the log, and sign-in still completes.
4. The app stores the player by X user id (`TalesForge.Players`). It keeps the handle. It keeps no email address and no token.
5. A new or waitlisted player is checked against `player_admit_rules` by `x_user_id`. A match admits the player at once. No match puts the player on the waitlist (`/waitlist`).
6. An admin approves a waitlisted player with one click on `/admin/play/players`. An admitted player stays in until an admin revokes the player.

The callback URL follows the endpoint URL (`PHX_HOST`): `https://<PHX_HOST>/auth/x/callback`. Every host that runs the app must be a registered callback in the X app.

Code: `TalesForge.PlayerAuth.X` (OAuth), `TalesForge.Players` (admit and waitlist), `TalesForge.PlayerAuth` (who plays), `TalesForgeWeb.PlayerAuthController`.

## Delete a player (privacy page: within 30 days of a request)

The privacy page promises that we delete an account, and everything tied to it, within 30 days of a request. Requests come as a direct message on X to @fpahlen.

**Admin page (simplest):**

1. Sign in with GitHub and open `/admin/play/players`.
2. Find the player by handle. Click **Delete all data**.
3. Confirm the dialog. Check: the flash says "The player and all their data are deleted." and the row is gone.

**Release (no admin page):** run this on the Fly machine, with the player's UUID or X handle:

```
fly ssh console -a tales-forge -C "/app/bin/ex_tales_forge rpc 'TalesForge.Players.delete(\"@handle\")'"
```

Check: the answer is `{:ok, %{sessions: ..., ...}}`. A second run answers `{:error, :not_found}`.

What `TalesForge.Players.delete/1` removes, in one transaction: the player row; the sessions the player owns, with their turns, scenes, session events, characters, memories, bookmarks and canon decisions; the AI-call records of those sessions and of the player's drafts; the Oban jobs of those sessions (they hold what the player typed); the player's character drafts; and the admit rules for the player's X id. Other players' data stays. The player can sign in again later; the next sign-in makes a new player row, and the admit rules decide again.

Backups and server logs are outside this function (see the gaps below).

## What the privacy and terms copy promises, and what the code does

| Promise | Code |
|---|---|
| Keep X id and handle; no email | `players` has `x_user_id` and `x_username`. The profile call asks for `username` only. No display name and no email are requested or stored. The unused database column `confirmed_email_domain` is not mapped. |
| No X tokens; no posts read or written; access handed back | The token lives only in the callback and is revoked after the profile call. It is never stored in the database, the session or the logs. `tweet.read` is needed for the profile call; no post call exists. |
| Waitlist if no rule matches; reviewer code makes no player | `TalesForge.Players.sign_in/1`; `TalesForge.PlayerAuth` (reviewer session key, no row). |
| Keep the tale; short AI-call record, not the full prompt | `ai_calls` holds model, tokens, cost, purpose and timing, no prompt. |
| One cookie `_ex_tales_forge_key`, 30 days, Secure, SameSite=Lax, signed; player id only | `TalesForgeWeb.Endpoint` session options; `TalesForge.PlayerAuth.put_player/2`. |
| Theme not in a cookie | Theme is in `localStorage`. |
| Delete within 30 days of a request | `TalesForge.Players.delete/1` (see above). |
| $1 per tale, $10 per day | `config/runtime.exs`: in production the session cap defaults to $1 and the day cap to $10 when `AI_CAP_SESSION_USD` and `AI_CAP_DAY_USD` are unset. The variables still override. The $1 session cap applies to X players and reviewers. Team members (GitHub team sessions, including a nil owner from before X sign-in) are exempt. The $10 day pool still applies to everyone, team included. |
| Waitlist, admit or remove access | `/admin/play/players`: Approve, Revoke. |

**Gaps (not code):**

- **Backups and logs:** Fly's database backups and server logs can hold deleted data until they expire. The copy says server logs may contain IP addresses; it does not promise their removal.
- **AI providers:** what we sent to TypeSafe and xAI before a deletion stays with them under their terms.
- **Team GitHub sign-in:** the email in the team session is not a player row. `delete/1` does not cover team members; team turns keep the founder's email (work log).
- **Contact route:** a direct message on X to @fpahlen; no code needed. A person must watch it and run the deletion within 30 days.

## What Fredrik sets up in the X Developer Console

Save each secret in 1Password before it leaves the screen.

1. Open <https://console.x.com> and sign in with the Whyse or Tales Forge X account. If the console asks you to join the X Developer Platform or to make a Project, do that first. Name the project `Tales Forge`.
2. Click **Create App**. Set the app name to `Tales Forge`. Set the description to "Sign-in for Tales Forge players". Pick a use case for sign-in. Create the app.
3. Open the app's **User authentication settings** (or **OAuth 2.0**) and click **Set up**. Set **Type of App** to **Web App** (confidential client). Check: the page says the app gets a Client Secret.
4. In **Callback URI / Redirect URL**, add these three URLs exactly, with no trailing slash:
   - `https://tales-forge.ai/auth/x/callback`
   - `https://tales-forge.fly.dev/auth/x/callback`
   - `http://127.0.0.1:4000/auth/x/callback`

   Set **Website URL** to `https://tales-forge.fly.dev`. Check: three callback rows show.
5. Turn on OAuth 2.0 if it is off. Allow only `tweet.read` and `users.read`. Leave `offline.access` off. (X needs `tweet.read` for `GET /2/users/me`. The app reads and writes no posts.)
6. If the console shows **Request email from users**, leave it off (or turn it off). If it asks for a **Privacy policy** URL, type `https://tales-forge.fly.dev/privacy`. If it asks for a **Terms of service** URL, type `https://tales-forge.fly.dev/terms`. These are the fly.dev URLs until the domain moves to `tales-forge.ai`; then change them to `https://tales-forge.ai/privacy` and `https://tales-forge.ai/terms`.
7. Click **Save**.
8. Open **Keys and tokens**. Find the **OAuth 2.0 Client ID** and the **OAuth 2.0 Client Secret**. Do not use the API Key and API Secret (OAuth 1.0a). The Client Secret shows one time only.
9. At once, make a 1Password item named `Tales Forge X OAuth` in the Tales Forge vault. Put the Client ID in a field named `client_id` and the Client Secret in a field named `client_secret`. Click **Save**. Check: the item shows both fields. Do not paste the values in chat, email or a ticket.
10. After the PR merges and Fredrik says yes, Bobby sets the Fly secrets `X_OAUTH_CLIENT_ID` and `X_OAUTH_CLIENT_SECRET` from 1Password with `op read` and `flyctl secrets set KEY="$VAR"`. Bobby checks them by hash prefix and length only.

## Secrets and settings (names only)

| Name | Kind | What it does |
|---|---|---|
| `X_OAUTH_CLIENT_ID`, `X_OAUTH_CLIENT_SECRET` | Fly secrets | The X app. Not set = the X button is hidden. |
| `REVIEWER_ACCESS_CODE` | Fly secret | The reviewer code, at least 20 characters. Not set or shorter = the reviewer login is off. |
| `REVIEWER_UNTIL` | `[env]` in `fly.toml` | The last day (ISO date, UTC) of the reviewer login. Not set or not valid = off. |
| `AI_CAP_SESSION_USD` | Fly secret (optional) | Overrides the $1 per session default in production (D7). Not needed. |
| `AI_CAP_DAY_USD` | Fly secret (optional) | Overrides the $10 per day default in production, one shared pool. |
