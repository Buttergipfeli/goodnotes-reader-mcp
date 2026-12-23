# Goodnotes Reader: MCP server for Goodnotes on Mac

Lets Claude, Claude Code, Codex, Cursor and other AI tools search, read and see your Goodnotes notebooks: handwriting, annotated PDFs, drawings and images. Read-only and local on your Mac.

> Unofficial, not affiliated with or endorsed by Goodnotes Ltd. "Goodnotes" is a trademark of Goodnotes Ltd. Provided as is, without warranty or guaranteed support, use at your own risk ([LICENSE](LICENSE)).

## Quick start

You need a Mac with Apple silicon and [Goodnotes for Mac](https://apps.apple.com/app/id1444383602). Paste the commands into the Terminal app.

### Install

```bash
curl -fsSL https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases/latest/download/get.sh | zsh
```

1. Click **Continue**, then **Grant Read Access** in the window that opens.
2. Choose your AI tools by number, `1` for all.
3. Restart your AI tools and ask about your notes.

### Update

```bash
~/.goodnotes-reader-mcp/update.sh
```

### Uninstall

```bash
~/.goodnotes-reader-mcp/uninstall.sh
```

Choose `1` to remove everything, or only single AI tools. Your notes are never touched.

### Shared notebooks

Notebooks shared by you or with you are visible to your AI tools. Other people can write into them, so you may want to hide them:

```bash
~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader shared off
```

Show them again:

```bash
~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader shared on
```

The setting stays until you change it. Restart your AI tools afterwards.

## Try it

- "Search my Goodnotes for gradient descent and explain my notes on it."
- "Look at page 12 of my statistics notebook. Is my solution correct?"
- "Update Goodnotes Reader."

The [official Goodnotes connector](https://claude.com/marketplace/connectors/goodnotes) creates new documents. Goodnotes Reader reads the ones you already have.

## More options

**Install without shared notebooks**

```bash
curl -fsSL https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases/latest/download/get.sh | zsh -s -- --exclude-shared
```

**Install only for certain AI tools**

```bash
curl -fsSL https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases/latest/download/get.sh | zsh -s -- claude codex
```

**Install into your own folder**

```bash
curl -fsSL https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases/latest/download/get.sh | zsh -s -- --folder ~/Tools/goodnotes-reader
```

The folder holds the scripts, so you update with `~/Tools/goodnotes-reader/update.sh` and uninstall with `~/Tools/goodnotes-reader/uninstall.sh`. The app itself is always `~/Applications/GoodnotesReader.app`.

**Later**

| | |
| --- | --- |
| Add an AI tool | `~/.goodnotes-reader-mcp/install.sh cursor` |
| Remove an AI tool | `~/.goodnotes-reader-mcp/uninstall.sh cursor` |
| Install a certain [release](https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases) | `~/.goodnotes-reader-mcp/update.sh v0.5.0` |
| Continue an interrupted installation | `~/.goodnotes-reader-mcp/install.sh` |

If macOS blocks the app: **System Settings > Privacy & Security > Open Anyway**, then continue the installation.

## Build it yourself

Needs git and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Buttergipfeli/goodnotes-reader-mcp ~/.goodnotes-reader-mcp && ~/.goodnotes-reader-mcp/install.sh
```

`install.sh`, `update.sh` and `uninstall.sh` work as above, but `update.sh` builds the new release from source. After uninstalling, delete the folder yourself. For your own folder, clone into it.

## Supported AI tools

Each name covers the desktop app and the terminal version.

`claude` · `codex` · `gemini` · `antigravity` · `opencode` · `vscode` · `cursor` · `windsurf` · `devin`

<details>
<summary>What the installer changes</summary>

| Name | Covers | Change |
| --- | --- | --- |
| `claude` | Claude app (Chat and Code), Claude Code | App: `~/Library/Application Support/Claude/claude_desktop_config.json`. Terminal: plugin `goodnotes-reader-mcp@goodnotes-reader-mcp` |
| `codex` | ChatGPT app, Codex CLI, IDE extension | `codex mcp add` (`~/.codex/config.toml`) |
| `gemini` | Gemini CLI | `gemini mcp add -s user` |
| `antigravity` | Antigravity app and CLI | `~/.gemini/config/mcp_config.json` |
| `opencode` | OpenCode app and CLI (both need the same major version) | `opencode mcp add` |
| `vscode` | VS Code (Copilot) | `code --add-mcp` |
| `cursor` | Cursor | `~/.cursor/mcp.json` |
| `windsurf` | Windsurf | `~/.codeium/windsurf/mcp_config.json` |
| `devin` | Devin Desktop | `~/.config/devin/mcp_config.json` |

Edited JSON files keep a copy named `<name>.goodnotes-reader-mcp.bak`.

</details>

<details>
<summary>Any other AI tool that supports MCP</summary>

Install only the app:

```bash
curl -fsSL https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases/latest/download/get.sh | zsh -s -- --app-only
```

Then add this to the tool's MCP settings and replace `YOUR_NAME` with the output of `whoami`:

```json
{
  "mcpServers": {
    "goodnotes-reader-mcp": {
      "command": "/Users/YOUR_NAME/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader",
      "args": ["mcp"]
    }
  }
}
```

</details>

## Security

- **Read-only, one folder, no network.** The app runs in the macOS sandbox. It can only read the Goodnotes folder you approve, `~/Library/Containers/com.goodnotesapp.x/Data`. Your AI tools never get access to that folder, only to what the app answers.
- **Never sent:** content of password-protected notebooks, anything in the trash, and shared notebooks if you hide them. Shared notebooks are recognized by the sharing data that Goodnotes keeps on your Mac.
- **Prompt injection.** Text by other people, in shared notebooks or imported PDFs, can try to make your AI tool do something you did not ask for. Goodnotes Reader marks all note content as data and warns about shared notebooks. That lowers the risk but cannot rule it out, so keep your AI tool's confirmation prompts on.
- **Ready-made app.** GitHub builds it from this code for every release, the installer checks its checksum. It is not notarized by Apple. Verify its origin with `gh attestation verify goodnotes-reader-mcp.tar.gz -R Buttergipfeli/goodnotes-reader-mcp`.

## Good to know

- Tested on macOS 27. macOS 26 may work, older versions and Intel Macs are not supported.
- Page images rely on Goodnotes' private file format, which an update can change. Text search keeps working then. [Update](#update) Goodnotes Reader first. If that does not help, [open an issue](https://github.com/Buttergipfeli/goodnotes-reader-mcp/issues) with the message and your Goodnotes version, without note content.
- Pencil strokes look smooth instead of grainy, and tape has no shadow.
