# Google login for the dashboard

The dashboard signs people in with **Google**, on the LAN ( `https://<server>:8081/dashboard/` ) and remotely ( Tailscale, `:8082` ). The old Caddy user / password login for remote access is gone.

- `REQUIRE_GOOGLE_LOGIN=true`: every browser, LAN or remote, signs in with one of the `GOOGLE_LOGIN_EMAILS` accounts first.
- `REQUIRE_GOOGLE_LOGIN=false` ( **the default** ): no Google login. The LAN dashboard stays open to the LAN as before and **remote access is refused** ( there is no password fallback ).

It covers every page, API call and the websocket. Workers ( MQTT ) and enrollment are not affected. Remote browsers are still view-only until unlocked with the emailed code ( [2FA.md](2FA.md) ), Google login only decides who may open the dashboard.

## What you need

- A **domain name** for the dashboard ( for example `dash.example.com` ) that points at the server, with HTTPS. Google does not accept a plain IP address as the sign-in return address. The name can be a public DNS name or a name in your own LAN DNS, the certificate on `:8081` must list that name ( see [browser-certificate.md](browser-certificate.md) / [certs-reset.md](certs-reset.md), a certificate made with the extra name ) or the browser warns.
- A Google OAuth client ( free ):
  1. Google Cloud console > APIs & Services > OAuth consent screen: pick External, fill the app name and your email. While the app is in *Testing* add every allowed email under *Test users*.
  2. Credentials > Create credentials > OAuth client ID > **Web application**.
  3. Authorized redirect URIs, one per address you open the dashboard on: `https://dash.example.com:8081/dashboard/auth/google/callback` ( LAN name, port, `/dashboard/auth/google/callback` ) and for remote access `https://YOUR_PI_NAME.YOUR_TAILNET.ts.net/dashboard/auth/google/callback`.
  4. Copy the client ID and client secret.

## Settings in `.env`

```
REQUIRE_GOOGLE_LOGIN=true
GOOGLE_LOGIN_EMAILS=me@gmail.com,partner@gmail.com
GOOGLE_CLIENT_ID=xxxxxxxx.apps.googleusercontent.com
GOOGLE_CLIENT_SECRET=xxxxxxxx
# leave empty with several addresses ( it is then built from the address in the browser ), set it only with one address:
#GOOGLE_REDIRECT_URL=https://dash.example.com:8081/dashboard/auth/google/callback
#GOOGLE_SESSION_TTL_SECONDS=43200
# for the Windows Notifier ( it can not sign in with Google ), LAN and remote:
APP_LOGIN_USER=notifier
APP_LOGIN_PASSWORD=a-long-random-password
```

`REQUIRE_GOOGLE_LOGIN=false` = no Google login ( LAN open to the LAN, remote refused ). Update the server with `--update --all --caddy` ( it adds the new lines to `.env` and `docker-compose.yml`, `--caddy` replaces the Caddyfile so the old basic auth is removed ), fill in the values, then:

```
cd ~/rigcontrol-server
sudo docker compose up -d --force-recreate rigcontrol-ws caddy
```

Open `https://dash.example.com:8081/dashboard/`: you are sent to Google, and back to the dashboard when the account is on the list. A session lasts 12 hours ( `GOOGLE_SESSION_TTL_SECONDS` ) and is forgotten when `rigcontrol-ws` restarts. `https://dash.example.com:8081/dashboard/auth/google/logout` signs out.

## Windows Notifier and other apps

The Notifier used the old remote user / password for remote addresses, it now needs this. Set `APP_LOGIN_USER` and `APP_LOGIN_PASSWORD` in `.env`, then enter the same user and password in the Notifier Settings ( the fields it already has ). Apps send them as basic auth. Leave both empty to give apps no access while Google login is on.

## Notes

- If `REQUIRE_GOOGLE_LOGIN=true` but the client ID / secret are missing ( or the email list is empty, nobody can sign in ), the LAN dashboard stays locked and the log says why ( `[GoogleLogin]` lines in `docker logs rigcontrol-ws` ).
- Only accounts with a verified email on the list get in, the check is not case sensitive.
- When a session ends while a page is open, calls fail until the page is reloaded ( you are then sent to Google again ).
- `CADDY_AUTH_USER` / `CADDY_AUTH_HASH` in an older `.env` are not used any more, you can delete them.
- The Windows dashboard server ( `rigcontrol_dashboard_server_windows` ) does not have this.
