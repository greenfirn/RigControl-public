[Server README](../README.md)

# Browser certificate ( install the CA, remove the old one )

the dashboard on `https://10.10.0.10:8081/` uses the server certificate, so a browser shows "Not secure" until the server's CA is trusted on that pc. after [fresh certificates](certs-reset.md) the old CA has to be removed first, otherwise the browser keeps failing. do this on every windows pc you open the dashboard from. replace `10.10.0.10` with your server IP and `user` with your Pi login.

1. open cmd as administrator (Start, type cmd, right click, Run as administrator).

2. find any RigControl CA already installed. it can be in the machine store, your user store, or both (a store without it prints "not found", that is fine):

```
certutil -store Root "RigControl MQTT CA" | findstr /i "Hash NotAfter"
certutil -user -store Root "RigControl MQTT CA" | findstr /i "Hash NotAfter"
```

if you just made fresh certificates, the old one is the one whose `Cert Hash(sha1)` is not the new CA's. get the new CA's on the Pi to compare:

```
openssl x509 -in ~/rigcontrol-server/mosquitto/config/certs/ca.crt -noout -fingerprint -sha1
```

3. delete each old one by its `Cert Hash(sha1)` (use the `-user` line for one found by the second command). skip this step on a first install:

```
certutil -delstore Root OLD_CERT_HASH
certutil -user -delstore Root OLD_CERT_HASH
```

4. download the new CA. run this line on its own, it asks for the password and swallows any lines pasted after it:

```
scp user@10.10.0.10:~/rigcontrol-server/mosquitto/config/certs/ca.crt %USERPROFILE%\ca.crt
```

5. install it and check. the `curl` prints nothing when the certificate is trusted:

```
certutil -addstore -f Root %USERPROFILE%\ca.crt
del %USERPROFILE%\ca.crt
certutil -store Root "RigControl MQTT CA" | findstr /i "Hash NotAfter"
curl.exe -sS --ssl-no-revoke -o NUL https://10.10.0.10:8081/
```

6. close the browser completely (all windows) and open the dashboard again. if it still shows an error, clear the SSL state (Windows Internet Options, Content, Clear SSL state). if the address bar says you turned off security warnings for the site, click Turn on warnings. Firefox has its own store: Settings, Privacy & Security, Certificates, View Certificates, Authorities, delete the old RigControl CA and import the new `ca.crt`.

new CAs made by the reset script carry the date in their name (`RigControl MQTT CA 2026-12-01`), so old and new are easy to tell apart.
