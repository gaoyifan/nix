# WeChat on Mac Studio and el2

The Mac Studio LaunchAgent `org.nix-community.home.wechat-sync` reads
WeChat locally. Allow access to WeChat's app data in macOS Privacy & Security.
If multiple accounts are present, set `source.root` in
`~/.greenbubbles/config.toml` to the desired `db_storage` directory.

The `wechat-studio` Mutagen session mirrors encrypted databases and WALs to
el2. Deletions propagate. Keep credentials and external media separate.
On el2, GreenBubbles reads the last verified copy at
`/pool1/services/wechat/current/db_storage`. Keep the matching credential in
`~/.greenbubbles-acquire/passphrase.txt` with mode 0600. Start a new query
after a publication because cursors belong to one generation.

## Check synchronization

On Mac Studio, check for access errors in `~/Library/Logs/wechat-sync.log`.
After granting access, restart the agent and check the transfer.

```sh
launchctl kickstart -k "gui/$(id -u)/org.nix-community.home.wechat-sync"
MUTAGEN_DATA_DIRECTORY="$HOME/.local/state/mutagen-dotfiles-sync/mutagen-data" \
  mutagen sync list wechat-studio
```

On el2, the publisher keeps the previous copy available during a partial
transfer and refuses a change of account.

```sh
systemctl status wechat-publish
greenbubbles source status | jq '{ok, databaseCount, writeAheadLogCount}'
```
