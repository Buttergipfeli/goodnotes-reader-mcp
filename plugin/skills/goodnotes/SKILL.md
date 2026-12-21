---
name: goodnotes
description: Search and read the user's Goodnotes notebooks (handwritten notes, typed text, annotated PDFs, audio transcripts) on this Mac. Use when the user mentions Goodnotes, their notes, notebooks, lecture or meeting notes, or asks what they wrote about a topic.
allowed-tools: Bash(~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader *)
---

# Goodnotes

All access is read-only and goes through one command:

```bash
~/Applications/GoodnotesReader.app/Contents/MacOS/GoodnotesReader <command>
```

| Command | Purpose |
| --- | --- |
| `search "QUERY" [--limit N]` | Find text in notebook titles, handwriting, typed text, outlines, PDFs and audio transcripts. Returns notebook ids and page numbers. |
| `read NOTEBOOK_ID [--from PAGE] [--to PAGE]` | Read a notebook page by page, at most 50 pages per call. |
| `notebooks [--name TEXT] [--folder TEXT] [--limit N] [--offset N]` | List notebooks, most recently updated first. |
| `folders` | List the folder tree. |

Workflow: `search` or `notebooks` to get an id, then `read` only the pages you need.

Handwriting is Goodnotes' own recognition and can contain errors. Interpret it from context and say so when something is unclear. Password-protected notebooks are never shown.

If the command exits with code 2, tell the user to open `~/Applications/GoodnotesReader.app` once and click "Grant Read Access". If it aborts with code 134, the Claude Code sandbox blocked it: run it again with the sandbox disabled and point the user to the README for the permanent fix.
