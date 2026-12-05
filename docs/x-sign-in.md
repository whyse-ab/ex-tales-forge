---
title: Sign in with X
updated: 2026-12-05
---

# Sign in with X

Players sign in with X. The team signs in with GitHub. Reviewers can use the access code while it is on. Decision: [decisions.md](decisions.md) (2026-12-05, "Players sign in with X").

## How it works

1. The player clicks **Sign in with X** on `/sign-in`. The app goes to `GET /auth/x`.
2. The app makes a state and a PKCE verifier (S256), keeps them in the session, and sends the player to X.
3. X sends the player back to `GET /auth/x/callback`. The app checks the state, sends the code and the verifier to X, and reads `GET /2/users/me` (`user.fields=confirmed_email,username,name`, `expansions=affiliation`).
4. The app stores the player by X user id (`TalesForge.Players`). It keeps the handle, the name and the domain of the confirmed email. It keeps no email address and no token.
5. A new or waitlisted player is checked against `player_admit_rules`, in this order: `org_user_id` (an affiliated account id), `email_domain`, `x_user_id`. A match admits the player at once. No match puts the player on the waitlist (`/waitlist`).
6. An admin approves a waitlisted player with one click on `/admin/play/players`. An admitted player stays in until an admin revokes the player.

The callback URL follows the endpoint URL (`PHX_HOST`): `https://<PHX_HOST>/auth/x/callback`. Every host that runs the app must be a registered callback in the X app.

Code: `TalesForge.PlayerAuth.X` (OAuth), `TalesForge.Players` (admit and waitlist), `TalesForge.PlayerAuth` (who plays), `TalesForgeWeb.PlayerAuthController`.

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
5. Turn on OAuth 2.0 if it is off. Allow only `tweet.read`, `users.read` and `users.email`. Leave `offline.access` off. (X needs `tweet.read` for `GET /2/users/me`. The app reads and writes no posts.)
6. If the console shows **Request email from users**, turn it on. If it asks for a **Privacy policy** URL, type `https://tales-forge.fly.dev/privacy`. If it asks for a **Terms of service** URL, type `https://tales-forge.fly.dev/terms`. These are the fly.dev URLs until the domain moves to `tales-forge.ai`; then change them to `https://tales-forge.ai/privacy` and `https://tales-forge.ai/terms`.
7. Click **Save**.
8. Open **Keys and tokens**. Find the **OAuth 2.0 Client ID** and the **OAuth 2.0 Client Secret**. Do not use the API Key and API Secret (OAuth 1.0a). The Client Secret shows one time only.
9. At once, make a 1Password item named `Tales Forge X OAuth` in the Tales Forge vault. Put the Client ID in a field named `client_id` and the Client Secret in a field named `client_secret`. Click **Save**. Check: the item shows both fields. Do not paste the values in chat, email or a ticket.
10. After the PR merges and Fredrik says yes, Bobby sets the Fly secrets `X_OAUTH_CLIENT_ID` and `X_OAUTH_CLIENT_SECRET` from 1Password with `op read` and `flyctl secrets set KEY="$VAR"`. Bobby checks them by hash prefix and length only.

## Secrets and settings (names only)

| Name | Kind | What it does |
|---|---|---|
| `X_OAUTH_CLIENT_ID`, `X_OAUTH_CLIENT_SECRET` | Fly secrets | The X app. Not set = the X button is hidden. |
| `REVIEWER_ACCESS_CODE` | Fly secret | The reviewer code. Not set = the reviewer login is off. |
| `REVIEWER_UNTIL` | `[env]` in `fly.toml` | The last day (ISO date, UTC) of the reviewer login. Not set or not valid = off. |
| `AI_CAP_SESSION_USD` | Fly secret | $1 per session (D7). |
| `AI_CAP_DAY_USD` | Fly secret | $10 per day, one shared pool. |
