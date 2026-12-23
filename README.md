# Goodnotes Reader

Lets your AI coding tool search and read your Goodnotes notebooks on your Mac. Read-only, no network, access is limited to the Goodnotes folder you approve.

> Unofficial. Not affiliated with or endorsed by Goodnotes Ltd. "Goodnotes" is a trademark of Goodnotes Ltd.

## Install

Requires macOS 14+, [Goodnotes for Mac](https://apps.apple.com/app/id1444383602) and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Buttergipfeli/goodnotes-reader && goodnotes-reader/install.sh
```

Click **Grant Read Access** in the dialog, then pick your AI tools by number (`1` = all found). Restart them and ask about your notes.

To skip the list, name the tools: `install.sh all` or e.g. `install.sh claude-code codex`.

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

Edited JSON files keep a `.bak` copy. Any other MCP client: add a stdio server with the command `~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader` and the argument `mcp`.
