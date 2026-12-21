# View-Only Mode & Email Unlock

RigControl's dashboard drops into a read-only "view-only mode" for any client that doesn't come in through the local (LAN) listener. Sending commands, changing settings, editing flightsheets/overclocks/wallets, and every other state-changing action is blocked. A locked-out remote user can request a one-time code by email and unlock full access for that browser.

This doc explains what actually controls that decision, and where the real security boundary is versus what's just UI polish. Everything below reflects the implementation in `rigcontrol_dashboard_server.py` and `app.js`/`index.html`.

## What decides "local" vs "remote"

With the Pi setup (`TRUST_PROXY_HEADERS=true`) the decision is made by **which Caddy listener the request came in on**, not by the browser's IP address. Each listener in `caddy/Caddyfile` tags what it forwards to the dashboard server:

| Listener | Who can reach it | `X-RigControl-Access` |
|---|---|---|
| `:8081` | LAN subnets listed in `@lan_only` (everything else gets `403`) | `local` (full access, behind the dashboard login) |
| `:8082` | `tailscale serve` only (bound to `127.0.0.1`), Caddy basic-auth login | `remote` (view-only until unlocked) |
| optional DuckDNS block ([README](../README.md)) | the internet, Caddy login | `remote` |

Caddy overwrites that header on every request, so a client can't set it. The server also checks:

- **The connection must come from `127.0.0.1` / `::1`** (Caddy on the same host). The server only listens on `127.0.0.1:8765` (`API_BIND`), and uvicorn's own proxy-header rewriting is switched off so the real peer address is seen.
- **A shared secret.** Caddy adds `X-RigControl-Secret: <RIGCONTROL_PROXY_SECRET>` and the server only believes `X-RigControl-Access` when the secret matches (`secrets.compare_digest`). Set the same random value in `.env` for Caddy and the server (`openssl rand -hex 32`). This stops another process on the Pi from claiming to be a local client.

If anything is missing or wrong (no secret configured, wrong secret, a direct connection, any value other than `local`) the request counts as **remote**, so it fails safe to view-only. The server logs the reason once: `docker logs rigcontrol-ws 2>&1 | grep "counted as remote"`.

The dashboard server's `view_only` state is visible at `/dashboard/api/config`.

**Without a proxy** (`TRUST_PROXY_HEADERS=false`, the Windows server) the old behaviour applies: the connection's source IP is checked against the loopback / private ranges below (`is_local_ip()`), and anything else is remote.

- `127.0.0.0/8`, `::1/128` - loopback
- `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16` - RFC1918 private
- `169.254.0.0/16`, `fe80::/10` - link-local
- `fc00::/7` - IPv6 unique local

`VIEW_ONLY_MODE=false` turns view-only off completely (every route gets full access), only use it on a private network.

## What's actually enforced vs. what's just UI

This is the part worth being precise about: **the browser doesn't decide anything.** Every button greyed out, the banner, the disabled Send Command box — none of that is the security boundary. It's there so a locked-out user isn't confused by controls that would fail anyway.

The real enforcement is a FastAPI middleware, `view_only_gate`, that runs on every single HTTP request before it reaches any route handler. The rule is simple and fails closed:

- If the request method is `POST`, `PUT`, `DELETE`, or `PATCH`
- **and** the path isn't on a short exemption list (read-style POSTs like `/api/stats/request`, plus the two unlock endpoints themselves)
- **and** the client isn't local **and** doesn't have a valid unlock cookie

...it gets rejected with `403` before any of your data or MQTT topics are touched. This means even a remote client that bypasses the UI entirely — curling the API directly — gets the same rejection. The frontend greying out buttons is a courtesy; the middleware is the actual gate.

`GET` requests are never blocked, by design — viewing the dashboard remotely is the whole point of view-only mode, only *changing* things is restricted.

## The unlock flow

1. Clicking the view-only banner opens a small dialog with an email field and a "Send Unlock Code" button. The email field isn't optional decoration — the request is rejected without one.
2. Submitting calls `POST /api/view-only/request-code` with `{ email }`. The server checks the global cooldown first (see below), then requires the submitted email to case-insensitively match one of the address(es) configured under Settings → Email Recipients. **If it doesn't match, the request is rejected with `403 Email not recognized` and no code is generated or sent.** This means knowing (or guessing) a configured recipient address is now a precondition for getting a code at all, not just for reading it — someone who doesn't know that address can't cause a code to be issued in the first place.
3. On a match, the server generates a 16-character hex code (`secrets.token_hex(8)` — cryptographically random, not a predictable sequence), stores it in memory with a 10-minute expiry, and emails it to that same address through the same SMTP configuration used for offline/notification alerts. It deliberately ignores the "email notifications enabled" toggle — this is an authentication action, not a notification the user opted into.
4. Entering the code calls `POST /api/view-only/verify-code`. The server compares it using `secrets.compare_digest` (constant-time, avoids timing attacks) and checks it hasn't expired. The code is single-use — a correct match immediately invalidates it so it can't be replayed.
5. On success, the server sets an `httponly`, `SameSite=Lax` cookie good for 12 hours. From then on, `has_dashboard_access()` treats that browser as authorized the same as a LAN client, until the cookie expires.

**Logging out early.** A "⎋" button appears next to Settings, but only when the client is both remote and currently unlocked (`is_local` is `false` and `view_only` is `false` in `/api/config` — a LAN client never sees it, since there's no unlock to log out of). Clicking it calls `POST /api/view-only/logout`, which forgets the token server-side (`_unlock_tokens.pop(...)`, so the old cookie value can't be reused even if it leaked) and clears the cookie on the client. The browser immediately falls back to view-only without waiting for the 12-hour TTL to expire — useful on a shared/public machine where you don't want the unlock outliving the session.

**Wrong email guesses still cost the requester the cooldown window.** The 60-second rate limit is checked and stamped *before* the email is validated, so a wrong guess consumes the same cooldown a correct request would. This is intentional — without it, an attacker could hammer `request-code` with guessed addresses at full speed until one matched, using the lack of a code in their inbox as a signal of which guesses were wrong. Paying a 60-second penalty per guess, right or wrong, makes that kind of enumeration impractically slow.

## Honest limitations

A few things worth knowing rather than assuming away:

- **The unlock is only as strong as the email inbox it's sent to.** Anyone who can read that inbox can unlock the dashboard. This isn't multi-factor in the traditional sense — it's single-factor (email access) standing in for the missing second factor of "being on the LAN."
- **Knowing the email address is now required, but the code still isn't bound to whoever requested it.** Requiring a matching email raises the bar — a stranger with no idea which address is configured can no longer trigger a code at all — but it isn't requester binding. Anyone who knows (or correctly guesses) the configured address can request a code, and whoever enters that code first, from any browser, gets unlocked. There's still no session/requester token tying a specific code to the specific browser that asked for it.
- **The email check is a match against a known value, not proof of inbox access — until step 3.** Guessing the right address gets a code sent, but the code itself only ever reaches the real inbox. So the *code* remains the actual second factor; the email field mainly narrows who can cause a code to be sent, and doubles as the second thing an attacker has to get right (address *and* inbox access) rather than just inbox access alone.
- **The rate limit is global, not per-client** - by design, see above - **but there's now a second, per-IP layer on top of it.** In addition to the global 60-second cooldown, `UNLOCK_MAX_ATTEMPTS_PER_IP` (default 3) caps how many unlock attempts a single IP can make within `UNLOCK_ATTEMPTS_WINDOW_SECONDS` (default 24h), counting both `request-code` and `verify-code` calls, success or failure. This doesn't replace the global cooldown's protection (see the "why is the cooldown global" reasoning above) and has the identical honest limitation: it's keyed on IP, so an attacker rotating addresses via VPN is no more stopped by this than by a per-IP cooldown would be. What it does add is a cheap floor on a single-source attacker - one script hammering from one address - without weakening the global cooldown's defense against distributed attempts.
- **No CSRF token.** `SameSite=Lax` on the unlock cookie blocks it from being sent on cross-site `POST` requests from other sites, which covers the most common CSRF pattern, but there's no explicit CSRF token on top of that.
- **LAN access has no authentication at all beyond the `:8081` subnet list.** Any device in the `@lan_only` subnets gets full control with zero login. If your LAN isn't trusted (shared housing, guest Wi-Fi on the same subnet, etc.), narrow that list.
- **Unlock state doesn't sync across browsers/devices.** It's a cookie, not an account — unlocking on your phone doesn't unlock your laptop.

## Configuration

| Env var | Default | Purpose |
|---|---|---|
| `VIEW_ONLY_MODE` | `true` | `false` disables view-only mode for every route. |
| `TRUST_PROXY_HEADERS` | `false` (`true` in the Pi `.env.example`) | Behind Caddy: decide local/remote from `X-RigControl-Access` (needs the secret below). `false`: use the connection's source IP. |
| `RIGCONTROL_PROXY_SECRET` | empty | Shared secret Caddy sends as `X-RigControl-Secret`. Required with `TRUST_PROXY_HEADERS=true`, empty means everything is remote. |
| `UNLOCK_CODE_TTL_SECONDS` | `600` | How long a requested code stays valid before it expires. |
| `UNLOCK_CODE_COOLDOWN_SECONDS` | `60` | Minimum seconds between unlock code requests — global, not per-client, and applies to wrong-email guesses too. |
| `UNLOCK_TOKEN_TTL_SECONDS` | `43200` | How long a successful unlock lasts on that browser (12h) before it has to unlock again. |
| `UNLOCK_COOKIE_NAME` | `rigcloud_unlock` | Name of the cookie set on successful unlock. |
| `UNLOCK_MAX_ATTEMPTS_PER_IP` | `3` | Per-IP cap on unlock attempts (request-code + verify-code combined) within the window below. Complements, doesn't replace, the global cooldown. |
| `UNLOCK_ATTEMPTS_WINDOW_SECONDS` | `86400` | Window the per-IP cap above applies over (default 24h). |

The email address(es) a request must match to receive a code aren't a separate setting — they're whatever's already configured under `EMAIL_RECIPIENTS` / Settings → Email Recipients, the same list used for offline/notification alerts.
