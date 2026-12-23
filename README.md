# Goodnotes Reader

Lets your AI coding tool search and read your Goodnotes notebooks on your Mac. Read-only, no network, access is limited to the Goodnotes folder you approve.

> Unofficial. Not affiliated with or endorsed by Goodnotes Ltd. "Goodnotes" is a trademark of Goodnotes Ltd.

## Install

Requires macOS 14+, [Goodnotes for Mac](https://apps.apple.com/app/id1444383602) and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Buttergipfeli/goodnotes-reader && goodnotes-reader/install.sh
```

Click **Grant Read Access** in the dialog. The script then registers the MCP server with every tool it finds: Claude Code, Claude Desktop, Codex, Gemini CLI, Antigravity, OpenCode, VS Code (Copilot), Cursor, Windsurf and Devin Desktop. Restart them and ask about your notes.

Any other MCP client: add a stdio server with the command `~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader` and the argument `mcp`.
