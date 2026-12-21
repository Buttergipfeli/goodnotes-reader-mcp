# Goodnotes Reader

Lets Claude Code search and read your Goodnotes notebooks on your Mac. Read-only, nothing runs in the background, access is limited to the Goodnotes folder you approve.

> Unofficial. Not affiliated with or endorsed by Goodnotes Ltd. "Goodnotes" is a trademark of Goodnotes Ltd.

## Install

Requires macOS 14+, [Goodnotes for Mac](https://apps.apple.com/app/id1444383602) and the Xcode Command Line Tools (`xcode-select --install`).

1. Install the app, then click **Grant Read Access** in the dialog:

   ```bash
   git clone https://github.com/Buttergipfeli/goodnotes-reader && goodnotes-reader/install.sh
   ```

2. Install the Claude Code plugin:

   ```bash
   claude plugin marketplace add Buttergipfeli/goodnotes-reader
   claude plugin install goodnotes-reader@goodnotes-reader
   ```

Using the Claude Code sandbox? Add this to `~/.claude/settings.json`:

```json
{ "sandbox": { "excludedCommands": ["~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader *"] } }
```
