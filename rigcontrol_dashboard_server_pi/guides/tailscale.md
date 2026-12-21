# Remote access with Tailscale (no DuckDNS, no port forwarding)

reach the dashboard from your phone or laptop over a private Tailscale network with a real HTTPS certificate. no router ports, no DuckDNS, works behind CGNAT. Tailscale is free for personal, non-commercial use (up to 6 users, unlimited personal devices).

only the dashboard is reachable, and only by devices signed in to your tailnet. never expose the broker (8883) or the api (8765).

## 1. Install Tailscale on the dashboard server (the Pi)

```
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```

open the login link it prints and sign in. note the machine name shown at https://login.tailscale.com/admin/machines (for example `rigpi`).

## 2. Install it on your phone / laptop

install the Tailscale app, sign in with the same account. both devices now see each other.

## 3. Turn on HTTPS certificates (once per tailnet)

in the admin console, [DNS page](https://login.tailscale.com/admin/dns): enable **MagicDNS**, then under **HTTPS Certificates** click **Enable HTTPS**. your tailnet name (`tailXXXX.ts.net`) is public in certificate transparency logs, machine names are too.

## 4. Publish the dashboard with `tailscale serve`

point serve at Caddy's Tailscale listener `127.0.0.1:8082` (in `caddy/Caddyfile`, local only; the login is the Google login of the dashboard server, see [google-login.md](google-login.md)). restart Caddy first so it picks up the listener:

```
cd ~/rigcontrol-server && sudo docker compose restart caddy
```

then:

```
sudo tailscale serve --bg --https=443 http://127.0.0.1:8082
tailscale serve status
```

Tailscale gets and renews a Let's Encrypt certificate for you. no port is needed in the address, https uses 443. open:

```
https://rigpi.tailXXXX.ts.net/dashboard/
```

(replace with the name from `tailscale serve status`). there is no certificate warning.

do **not** point serve at Caddy's `:8081`. that listener only allows the LAN subnets in `caddy/Caddyfile` and answers `Forbidden` (403) to anything else, including Tailscale's local proxy. (alternative: add `remote_ip 127.0.0.1/32` to `@lan_only` there and use `https+insecure://127.0.0.1:8081`.)

the `:8082` listener marks every request it forwards as remote (`X-RigControl-Access: remote`), so Tailscale browsers always start in [view-only mode](2FA.md) after the Caddy login, until they unlock with the emailed code. this needs `TRUST_PROXY_HEADERS=true` (the default in `.env.example`). set `VIEW_ONLY_MODE=false` in `.env` (then `sudo docker compose up -d --force-recreate rigcontrol-ws`) for full access over Tailscale instead. each listener sets its own access level (`:8081` LAN = `local`, `:8082` = `remote`) together with a secret (`RIGCONTROL_PROXY_SECRET` in `.env`) that only Caddy and the server know, the server no longer works it out from IP addresses.

## 5. Without HTTPS (optional)

the connection between devices is already encrypted by WireGuard, so plain HTTP over the tailnet is also safe:

```
(only if you add the tailnet to Caddy @lan_only, or publish 8765 on the Tailscale IP)
```

prefer step 4, it needs no Caddy changes.

## 6. Workers / agents

keep workers pointed at the dashboard LAN address (`MQTT_HOST`), nothing changes for them. only workers at another site need Tailscale installed, then use the Pi's Tailscale IP or MagicDNS name as `MQTT_HOST`.

## Check, stop, remove

```
tailscale serve status        # what is published
sudo tailscale serve reset    # remove all serve rules
tailscale status              # devices on your tailnet
```

## Keep it private

- use `tailscale serve`, **not** `tailscale funnel`. Funnel puts the dashboard on the public internet.
- the dashboard login is the Google login ([google-login.md](google-login.md)), checked by the dashboard server for every request that comes through `:8082`. Register `https://YOUR_PI_NAME.YOUR_TAILNET.ts.net/dashboard/auth/google/callback` as a redirect address in Google. Remote requests are refused until `REQUIRE_GOOGLE_LOGIN=true` and `GOOGLE_LOGIN_EMAILS` are set. pointing serve straight at `8765` is refused too ( it does not carry the Caddy secret ).
- view-only / emailed unlock behaviour ([2FA.md](2FA.md)) depends on how the request reaches the server, test it once from your phone after setup.
- restrict which devices/users can reach the Pi with Tailscale ACLs if you share your tailnet.
- DuckDNS is no longer part of this setup. if you used it before, stop and remove the `duckdns` container (`sudo docker compose rm -sf duckdns`) and remove the router forwards for ports 80 and 443.
- the LAN address (`https://<pi-ip>:8081/dashboard/`) keeps working, leave Caddy running.

## Troubleshooting

- `serve` says HTTPS is not enabled: finish step 3.
- certificate not ready on first load: wait a few seconds and reload.
- `Forbidden` (403): serve is pointed at Caddy :8081, use `http://127.0.0.1:8082` (step 4).
- 502 / bad gateway: the dashboard server is not running, check `sudo docker ps` and `sudo docker logs --tail 30 rigcontrol-ws`, and that the port matches `API_PORT`.
- name not resolving: MagicDNS off on the client, or the Tailscale app is not connected.
