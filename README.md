# Goodnotes Reader

Lets your AI coding tool search and read your Goodnotes notebooks on your Mac. Read-only, no network, access is limited to the Goodnotes folder you approve.

> Unofficial. Not affiliated with or endorsed by Goodnotes Ltd. "Goodnotes" is a trademark of Goodnotes Ltd.

## Install

Requires macOS 14+, [Goodnotes for Mac](https://apps.apple.com/app/id1444383602) and the Xcode Command Line Tools (`xcode-select --install`).

Recommended, installs into `~/.goodnotes-reader`:

```bash
git clone https://github.com/Buttergipfeli/goodnotes-reader ~/.goodnotes-reader && ~/.goodnotes-reader/install.sh
```

Custom folder, replace `/your/folder`:

```bash
git clone https://github.com/Buttergipfeli/goodnotes-reader /your/folder && /your/folder/install.sh
```

A dialog opens with the Goodnotes folder already selected:

```
~/Library/Containers/com.goodnotesapp.x/Data/Library/Databases
```

Click **Grant Read Access**. macOS protects every app's data, so Goodnotes Reader can only read your notes after you approve this one folder. The approval is read-only, covers nothing else on your Mac and goes to Goodnotes Reader alone, never to your AI tools.

Then pick your AI tools by number (`1` = all found). Restart them and ask about your notes.

To skip the list, name the tools: `install.sh all` or e.g. `install.sh claude-code codex`. `install.sh --help` shows every option.

| Tool | What the script changes |
| --- | --- |
| `claude-code` | `claude plugin install goodnotes-reader` |
| `claude-desktop` | `~/Library/Application Support/Claude/claude_desktop_config.json` |
| `codex` | `codex mcp add` |
| `gemini` | `gemini mcp add -s user` |
| `antigravity` | `agy mcp add` or `~/.gemini/config/mcp_config.json` |
| `opencode` | `opencode mcp add` |
| `vscode` | `code --add-mcp` |
| `cursor` | `~/.cursor/mcp.json` |
| `windsurf` | `~/.codeium/windsurf/mcp_config.json` |
| `devin` | `~/.config/devin/mcp_config.json` |

Before an edit, the previous JSON file is saved next to it as `<name>.goodnotes-reader.bak`, your own `.bak` files are never touched. Any other MCP client: add a stdio server with the command `~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader` and the argument `mcp`.

## Update

There is no automatic update and the app never goes online. Update when you want to:

```bash
~/.goodnotes-reader/update.sh
```

This installs the latest [release](https://github.com/Buttergipfeli/goodnotes-reader/releases). To pin a release, name it: `update.sh v0.3.0`. `update.sh --help` lists all releases.

Or just ask your AI tool to "update Goodnotes Reader" (or uninstall it). The server tells it where it is installed and which command to run, and the tool asks you before running it.

## Uninstall

Recommended folder:

```bash
~/.goodnotes-reader/uninstall.sh
```

Custom folder:

```bash
/your/folder/uninstall.sh
```

Pick from the list (`1` = everything), or name it: `uninstall.sh all` removes the server from every tool and deletes the app, `uninstall.sh claude-code` removes it from Claude Code only, `uninstall.sh app` deletes just the app and forgets the folder access. `uninstall.sh --help` shows every option. Your Goodnotes notes are never touched. Delete the folder afterwards.
