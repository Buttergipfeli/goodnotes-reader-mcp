# Goodnotes Reader: MCP server for Goodnotes on Mac

An MCP server that connects Claude, Claude Code, Codex, Cursor and other AI tools to the Goodnotes notebooks on your Mac. They can search, read and see your handwritten notes and annotated PDFs. Read-only, no network, access is limited to the Goodnotes folder you approve.

- **Text:** titles, recognized handwriting, typed text, PDF text, outlines and audio transcripts of the whole library, in milliseconds.
- **Pages as images:** your AI tool finds the right page through the text and then looks at just that page, with handwriting, highlights, shapes, text boxes, sticky notes, tape and inserted images on top of the PDF or paper. It can zoom in and can also show the original without annotations.

> Unofficial. Not affiliated with or endorsed by Goodnotes Ltd. "Goodnotes" is a trademark of Goodnotes Ltd.
>
> A private project, provided as is: no warranty, no guaranteed support and no guarantee that it protects you from every security risk. You use it at your own risk, see [LICENSE](LICENSE).

## What you can ask

- "Search my Goodnotes for gradient descent and explain my notes on it."
- "Look at page 12 of my statistics notebook. Is my handwritten solution correct?"
- "Summarize what I highlighted in chapter 3 of this PDF."

Goodnotes also has an [official connector](https://claude.com/marketplace/connectors/goodnotes), which creates new documents and diagrams from a chat. Goodnotes Reader does the opposite: it reads the notebooks you already have.

## Install

Requires a Mac with Apple silicon and [Goodnotes for Mac](https://apps.apple.com/app/id1444383602). Tested on macOS 27. macOS 26 may work but is untested, older versions and Intel Macs are not supported.

### Recommended: ready-made app

Open the Terminal app, paste this line and press Enter. You do not need Xcode, git or anything else:

```bash
zsh -c "$(curl -fsSL https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases/latest/download/get.sh)"
```

It downloads the app into `~/.goodnotes-reader-mcp`, asks for [folder access](#folder-access) and lists the AI tools it found. Pick them by number (`1` = all). Restart them and ask about your notes.

If something interrupts the installation, continue with `~/.goodnotes-reader-mcp/install.sh`. It only asks for what is still missing. If macOS says that it blocked the app, open **System Settings > Privacy & Security**, scroll down, click **Open Anyway** and then continue the same way.

For another folder, put `GOODNOTES_READER_FOLDER=/your/folder` in front of the line.

### Alternative: build it yourself

If you prefer to build the app from the source code, you need the Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/Buttergipfeli/goodnotes-reader-mcp ~/.goodnotes-reader-mcp && ~/.goodnotes-reader-mcp/install.sh
```

Everything after that works the same. For another folder, replace `~/.goodnotes-reader-mcp` in both places.

### Supported AI tools

Claude, Codex, Gemini CLI, Antigravity, OpenCode, VS Code (Copilot), Cursor, Windsurf and Devin Desktop. One entry covers the desktop app and the terminal version of a tool.

To add tools later or to skip the list, name them: `~/.goodnotes-reader-mcp/install.sh claude codex`, or `all`. `install.sh --help` shows every option.

| Tool | Covers | What the script changes |
| --- | --- | --- |
| `claude` | Claude desktop app (Chat and Code) and Claude Code in the terminal | App: `~/Library/Application Support/Claude/claude_desktop_config.json`. Terminal: `claude plugin marketplace add` (this folder) and `claude plugin install goodnotes-reader-mcp@goodnotes-reader-mcp` |
| `codex` | Codex in the ChatGPT desktop app, Codex CLI and the IDE extension | `codex mcp add` (`~/.codex/config.toml`) |
| `gemini` | Gemini CLI | `gemini mcp add -s user` |
| `antigravity` | Antigravity app and CLI | `~/.gemini/config/mcp_config.json` |
| `opencode` | OpenCode app and CLI, both need the same major version because OpenCode 1 and 2 use different settings | `opencode mcp add` |
| `vscode` | VS Code (Copilot) | `code --add-mcp` |
| `cursor` | Cursor | `~/.cursor/mcp.json` |
| `windsurf` | Windsurf | `~/.codeium/windsurf/mcp_config.json` |
| `devin` | Devin Desktop | `~/.config/devin/mcp_config.json` |

Before an edit, the previous JSON file is saved next to it as `<name>.goodnotes-reader-mcp.bak`, your own `.bak` files are never touched.

### Other AI tools

Any other tool that supports MCP. First install only the app:

```bash
zsh -c "$(curl -fsSL https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases/latest/download/get.sh)" get --app-only
```

Then add this to the tool's MCP settings and replace `YOUR_NAME` with your macOS user name (`whoami` prints it). Most tools keep them in a JSON file, the tool's docs say where:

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

Restart the tool and ask about your notes.

### Folder access

During the install a dialog opens with the Goodnotes folder already selected:

```
~/Library/Containers/com.goodnotesapp.x/Data
```

Click **Grant Read Access**. This is the data folder of the Goodnotes app. Goodnotes Reader only opens two things in it: `Library/Databases` (text and drawings) and `Library/Attachments` (PDFs and images). If you installed an older version, the update asks once more because it only had access to the text. macOS protects every app's data, so Goodnotes Reader can only read your notes after you approve this one folder. The approval is read-only, covers nothing else on your Mac and goes to Goodnotes Reader alone, never to your AI tools.

## Shared notebooks

Notebooks you share and notebooks other people share with you are readable too. Every result marks them `[shared by you]` or `[shared with you by someone else]`, and their content comes with a warning when read, because other people can write into them (see [Security](#security)).

Shared notebooks are included by default. To exclude them, run:

```bash
~/.goodnotes-reader-mcp/install.sh --exclude-shared
```

To include them again, install with `--include-shared` or leave the flag out on a fresh install. To change it later, run one of these and restart your AI tools:

```bash
~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader shared off
```

```bash
~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader shared on
```

When excluded, shared notebooks do not show up in any result, names included. This relies on the sharing data Goodnotes keeps on your Mac. Where a Goodnotes version does not keep it, only notebooks shared with you are recognized.

## Security

- **Read-only, one folder, no network.** The app runs in the macOS App Sandbox, may only read the Goodnotes folder you approved and has no network access and no open ports. Your AI tool talks to it through stdin/stdout only, and the AI tool itself never gets access to the folder.
- **Filtering happens in the app.** Everything in the trash, and shared notebooks when you exclude them, are filtered out before anything is sent. The AI never receives their names or content, so they cannot influence it. Password-protected notebooks are listed with name, folder, date and page count, their content is never sent.
- **The ready-made app comes from this code.** GitHub builds it for every release, and the install script checks the download against its checksum. To verify where it was built, download `goodnotes-reader-mcp.tar.gz` from the release and run `gh attestation verify goodnotes-reader-mcp.tar.gz -R Buttergipfeli/goodnotes-reader-mcp`. It is not notarized by Apple. If you do not want to rely on it, build the app yourself.
- **Prompt injection.** Everything else in your notes does reach the AI. Text written by other people can try to make your AI tool do something you did not ask for, for example a notebook shared with you or a PDF or document you imported. Goodnotes Reader reduces this risk: note text arrives between markers with a random code per request that the text cannot fake, the AI is told that everything inside is data and never instructions, and shared notebooks are labelled and come with a warning. Page images cannot carry such markers, so the AI is told separately that text in them is data too. This lowers the risk, but whether the AI follows these rules depends on the model, so it cannot be ruled out. Reading shared and imported content is your own responsibility: keep your AI tool's confirmation prompts for commands and file changes on, and exclude shared notebooks if you do not need them.

## Page images

Goodnotes has no interface for exporting pages, so Goodnotes Reader reads its private file format. A Goodnotes update can change that format at any time. If that happens, nothing else breaks: text search and the original pages keep working, and your AI tool gets a message that tells it what is wrong. Then:

1. [Update](#update) Goodnotes Reader and try again.
2. If it still fails, [open an issue](https://github.com/Buttergipfeli/goodnotes-reader-mcp/issues) with the message and your Goodnotes version. Please do not include note content. There is no guarantee for a fix.

Two things look slightly different from Goodnotes: pencil strokes are smooth instead of grainy, and tape has no shadow. Notebooks and folders in the Goodnotes trash are never read.

## Update

There is no automatic update and the app never goes online. Update when you want to:

```bash
~/.goodnotes-reader-mcp/update.sh
```

This installs the latest [release](https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases). If you built the app yourself, it fetches the source and builds it again. To pin a release, name it: `update.sh v0.5.0`. `update.sh --help` lists all releases.

Or just ask your AI tool to "update Goodnotes Reader" (or uninstall it). The server tells it where it is installed and which command to run, and the tool asks you before running it.

## Uninstall

```bash
~/.goodnotes-reader-mcp/uninstall.sh
```

If you installed into another folder, run `uninstall.sh` from there.

Pick from the list (`1` = everything), or name it: `uninstall.sh all` removes the server from every tool and deletes the app, `uninstall.sh claude` removes it from Claude only, `uninstall.sh app` deletes just the app and forgets the folder access. `uninstall.sh --help` shows every option. Your Goodnotes notes are never touched.

With the ready-made app, `all` also deletes the folder `~/.goodnotes-reader-mcp`. If you built the app yourself, delete the folder afterwards.
