# Private repo token ( update the workers from your own private repo )

by default the dashboard downloads updates from the public repo. to use your own private copy of the repo instead ( for example a repo with your own changes ), the server needs a token that can read that one repo. the token is saved on the dashboard server only and is never shown again.

this is optional. skip it if your update location is a public repo.

## what works with a private repo

* **Sync worker files** and the worker mirror ( Update Agent, Watchdog, Miner-control, Scheduler and Fan-curve installs download from the dashboard server, which reads the private repo with the token )
* **Update Server** and the server compare: once **Save and test** found that the location needs the token, they download from the dashboard server's own copy of the repo ( the server syncs it from the private repo first ). the token is never put into a command. the worker that runs the dashboard server needs the server certificate in `/etc/rigcontrol/ca.crt`, like every worker ( the command stops with a message when it is missing )
* **Save and test** and **Test token**

## 1. Create the token on GitHub

use a **fine-grained** token, it can be limited to the one repo. a classic token can not ( the `repo` scope gives access to every repo of your account ).

1. GitHub, top right your picture, **Settings**, at the bottom left **Developer settings**
2. **Personal access tokens**, **Fine-grained tokens**, **Generate new token**
3. name it ( for example `rigcontrol-server` ) and pick an expiry. fine-grained tokens expire, so note the date, the sync starts failing with a 401 after it
4. **Repository access**: **Only select repositories**, choose your private repo
5. **Repository permissions**: **Contents** = **Read-only**. **Metadata** = **Read-only** is added for you. leave everything else ( Pull requests, Webhooks, ... ) on **No access**
6. **Generate token** and copy it, GitHub shows it only once

a classic token also works: tick only the **repo** scope. it can read every repo of the account, so a fine-grained token is the better choice.

never paste the token in chat, issues or files in the repo.

## 2. Save the token in the dashboard

1. **Settings > Server > GitHub Token**
2. in the group **Update location token ( private repo )** type the token in **Token** and press **Save token**
3. the status line says that a token is saved. the box is cleared, the token is not shown again

### or in `.env` ( first setup or a reinstall )

instead of the dashboard you can put the token in the server `.env` ( `~/rigcontrol-server/.env` ), docker compose passes it to the server:

```
PRIVATE_UPDATE_TOKEN=your_token
```

then run `cd ~/rigcontrol-server && sudo docker compose up -d`. the token in `.env` is plain text, keep the file private ( `chmod 600 .env` ). a token saved in the dashboard ( `rigcontrol_config.json` ) overrides the one in `.env`, **Clear** removes the saved one and the `.env` token is used again. the status line under the buttons says which one is used. the general token has the same option: `GITHUB_TOKEN` in `.env`. a new `--update --all` adds both empty lines to your `.env` for you.

this token is only used for the update location. the **GitHub token** group above it is the general token for the miner version check ( rate limit ), it is not used here unless the update location token is empty.

## 3. Test it

still in the **Update location token** group:

1. **Repo**: type the private repo ( `owner/repo`, or `owner/repo@branch` for a branch other than `main` ). empty = the saved update location
2. **Token**: type the token to test it before saving, or leave the box empty to test the saved token
3. press **Test token**

the result shows below the buttons. **OK, private, works with the token** means the token can read the repo's `SHA256SUMS`. nothing is saved by this test.

if it fails:

| answer | what it means |
|---|---|
| HTTP Error 404 | the repo or branch name is wrong, the repo has no `SHA256SUMS` at its top level ( run `tools\make-sha256sums.bat` in the repo and push ), or the token can not see this repo ( fine-grained: the repo is not selected, or Contents is not Read-only ) |
| HTTP Error 401 | the token is wrong or has expired |
| HTTP Error 403 | GitHub refused: a rate limit, or an organization that has not approved the token |

to tell a missing `SHA256SUMS` from a token that can not see the repo, open `https://github.com/owner/repo/blob/main/SHA256SUMS` in your browser while signed in. if the page opens, the file is there and the token is the problem.

## 4. Use the repo as the update location

1. **Settings > Server > Updates**
2. type the private repo in **Update location**
3. press **Save and test**. it tries without a token first, then with the saved token, and remembers that this location needs the token: the server sends the token to GitHub only for this location and only when it is needed
4. press **Sync worker files**. the status after "( n ) workers selected -" at the top says that the files were synced

**Default** puts the location back to the default ( `RIGCONTROL_UPDATE_LOCATION` in the server `.env`, the public repo unless you changed it ). press **Save and test** afterwards.

## Remove the token

**Settings > Server > GitHub Token > Update location token > Clear**. also delete the token on GitHub ( **Settings > Developer settings > Personal access tokens** ) if you do not need it any more.

## Notes

* the repo needs a current `SHA256SUMS` ( run `tools\make-sha256sums.bat` after every change and push ): every file the workers get is checked against it
* change the location or the token and press **Save and test** again
