# Remote access with Tailscale (instead of DuckDNS + port forwarding)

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

the dashboard is behind Caddy on `https://127.0.0.1:8081` (self-signed internal certificate), so serve it with `https+insecure`:

```
sudo tailscale serve --bg --https=443 https+insecure://127.0.0.1:8081
tailscale serve status
```

Tailscale gets and renews a Let's Encrypt certificate for you. open:

```
https://rigpi.tailXXXX.ts.net/dashboard/
```

(replace with the name from `tailscale serve status`). there is no certificate warning.

if you don't use Caddy and run the dashboard server directly on `API_PORT` (default `8765`, bound to `127.0.0.1`), serve that instead:

```
sudo tailscale serve --bg --https=443 http://127.0.0.1:8765
```

## 5. Without HTTPS (optional)

the connection between devices is already encrypted by WireGuard, so plain HTTP over the tailnet is also safe:

```
http://rigpi:8081/dashboard/        (MagicDNS name)
http://100.x.y.z:8081/dashboard/    (Tailscale IP, `tailscale ip -4`)
```

browsers may warn about the self-signed Caddy certificate on `https://` here, use step 4 for a clean certificate.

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
- keep the dashboard login (Caddy basic auth) enabled, Tailscale only controls who can reach it.
- view-only / emailed unlock behaviour ([2FA.md](2FA.md)) depends on how the request reaches the server, test it once from your phone after setup.
- restrict which devices/users can reach the Pi with Tailscale ACLs if you share your tailnet.
- you can remove the port 80/443 forwards on your router and stop the `duckdns` and `caddy` remote-access settings once this works.

## Troubleshooting

- `serve` says HTTPS is not enabled: finish step 3.
- certificate not ready on first load: wait a few seconds and reload.
- 502 / bad gateway: Caddy not running, check `sudo docker ps` and `sudo docker logs --tail 30 caddy`, and that the port in step 4 matches your setup.
- name not resolving: MagicDNS off on the client, or the Tailscale app is not connected.
