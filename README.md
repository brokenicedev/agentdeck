# AgentDeck

A native macOS app (SwiftUI) to see and manage the configuration of every AI coding assistant
installed on your Mac — **Claude Code**, **Cursor**, **Codex** and **Claude Desktop** — globally and per project:
skills, MCP servers, rules, instruction files (CLAUDE.md / AGENTS.md), agents, commands and Claude Code's memory.

- See **who sees what**: which tool reads each item, in each project, including global items inherited by projects.
- **Copy** items between projects and between tools, with automatic format conversion.
- **Create and install** skills, MCP servers, rules, agents and commands for several tools and projects at once.
- **Marketplace**: skills from GitHub repositories; MCP servers from the **Claude Marketplace** (hosted connectors and `.mcpb` extensions such as Spark) plus the official MCP registry.
- **Preview and edit** any markdown item (skills, rules, agents…) from anywhere, or open it in your editor.
- **Clean up** a tool (factory reset) and **undo** anything from the backups.
- Interface in **English** (default) or **Italian**.

## Documentation

The full user guide is built into the app. You can open it in four ways:

| How | Where |
|---|---|
| **⌘?** | From anywhere in the app. Opens the topic of the page you're on. |
| **Help › AgentDeck Help** | The standard macOS Help menu. |
| **? button** | Top right of every page: opens the help topic for that page. |
| **? in the menu bar panel** | From the AgentDeck icon at the top of the screen, even with the window closed. |

The guide has a searchable list of topics: Welcome, Concepts, one topic per section of the app
(Overview, Projects, Project page, Global, Libraries, Item details, Memory, Marketplace, Tools, Reads),
how-tos (copying, importing, creating and installing, factory reset, backups and undo), Appearance and language,
Menu bar, Shortcuts and FAQ. It follows the interface language.

## What each section does

| Section | What you can do |
|---|---|
| **Overview** | Summary of tools, skills, MCP servers, rules and projects. |
| **Projects** | Add project folders (⌘O, drag & drop, or suggestions from Claude Code); rename, remove. |
| **Project page** | The effective configuration: per tool, what it sees in the project, both the project's own items and the ones inherited from global. `+` makes an item available to a tool; **Import…** brings items from other projects. |
| **Global** | The user-level configuration, valid in every project. |
| **Skills / MCP Servers / Rules / Instructions / Agents / Commands** | A library per kind: every item grouped by name, where it lives, and whether copies are identical or different. |
| **Item details** | Who sees it, location, other copies, content (tokens hidden), **Copy to…**, **Delete…**; for agents, **Run…**. |
| **Run agent** | Starts an agent in Terminal **with any installed tool and in any folder**, chosen at launch; the agent doesn't need to be installed there. Claude Code gets the definition inline (`claude --agents '<json>' --agent <name> "<task>"`, with its tools and model); Cursor (`cursor-agent`) and Codex (`codex`) start with the agent's instructions plus the task. Shows and copies the exact command. |
| **Memory** | Read, edit and delete Claude Code's per-project memories, or clear a project's memory. |
| **Marketplace** | Skills from GitHub sources (`anthropics/skills` by default) and MCP servers from the official registry: preview, then **Install…** for the tools and projects you choose. |
| **New…** | In every library and project page: create a skill (written, from a folder or from a GitHub link), an MCP server (local or remote), a rule, an agent or a command. |
| **Preview (eye button)** | Next to items in project pages, libraries and the Copy/Import/Reset sheets: rendered markdown, Edit (with backup), Open in Editor, Show in Finder. |
| **Skills CLI** | Shown when the `skills` CLI (skills.sh, `npx skills`) was used or a `.agents/skills` folder exists. Lists the shared skills (global and per project) with their origin from the CLI's lock file; Cursor and Codex read them natively, and a per-folder switch makes **Claude Code** read them too (relative links in `.claude/skills`, kept in sync at every refresh). Install, check, update and remove run the CLI in Terminal. |
| **Tools** | Installed assistants, their global paths, and **Factory Reset…** (in the card's `…` menu). |
| **Reads** | Where each tool looks for configuration: native, compatibility (e.g. Cursor reading `.claude/skills`) and custom paths. |
| **Settings (⌘,)** | **General**: language, editor used to open files, menu bar icon, marketplace (on/off, GitHub access, skill sources, cache). **Appearance**: theme, color scheme (System / Light / Dark), density, reduce transparency/motion. **Backups**: restore any previous operation. |
| **Menu bar icon** | Tools, projects, add project, refresh, undo the last change, help, settings. |

### Conversions when copying

| From → to | What changes |
|---|---|
| MCP → Claude Code | adds `"type": "http"` to remote servers; `${env:X}` → `${X}` |
| MCP → Cursor | `${X}` → `${env:X}` (keeps `${workspaceFolder}` and similar) |
| MCP → Codex | writes a `[mcp_servers.name]` table to the TOML; `headers` → `http_headers` |
| MCP → Claude Desktop | local servers only (remote ones are added as connectors in the app) |
| Cursor rule `.mdc` → Claude `.claude/rules/*.md` | `globs` → `paths` |
| Claude rule → Cursor | `paths` → `globs` + `alwaysApply` |
| `CLAUDE.md` ↔ `AGENTS.md` | copy or append |

### Marketplace and network

The marketplace is the only part of the app that uses the network, and only while its page is open (no background
requests). It can be turned off in Settings › General.

- **MCP servers**: `registry.modelcontextprotocol.io` (no account needed).
- **Skills**: GitHub repositories. Listing a repository costs one GitHub API request and is cached (ETag): unchanged
  data costs nothing. File contents come from `raw.githubusercontent.com`, which doesn't count against the API limit.
- **Without a token** GitHub allows about 60 API requests per hour, enough for normal use. If the limit is reached the
  page shows until when and keeps showing cached data.
- **To raise the limit** (or use private repositories): log in with the GitHub CLI (`gh auth login`, used
  automatically), or paste a read-only token in Settings › General (stored in the Keychain).
- The cache lives in `~/Library/Caches/it.brokenice.agentdeck/marketplace` and can be cleared from Settings.

### Safety

- JSON files (including `~/.claude.json`) are rewritten **preserving key order and every field** the app doesn't know.
- Before writing, the app checks the file hasn't changed since the preview.
- Every change is backed up to `~/Library/Application Support/AgentDeck/Backups/<date>/<original path>`
  and can be restored from **Settings › Backups** or the menu bar (**Last change › Cancel**).
- A factory reset requires choosing scope and kinds explicitly and typing the tool's name.
- Installing from the marketplace always shows the content and the source first: third-party skills can contain
  scripts and MCP servers run code on your Mac.

## Development

```bash
swift test                 # core tests (AgentDeckKit)
swift run AgentDeck        # quick launch without a bundle
scripts/build-app.sh       # builds dist/AgentDeck.app (release, ad-hoc signed)
open Package.swift         # opens the project in Xcode
```

Requirements: macOS 14+, Xcode with Swift 6. No third-party dependencies.

### Layout

- `Sources/AgentDeckKit` — pure logic, no UI:
  - `Catalog/Catalog.swift` — **the map of where each tool reads**. Adding a tool or a path happens here.
  - `Scanning/` — reading from disk. `Copying/` — copy planning, conversions, writing.
  - `Removing/`, `Memory/`, `Backup/` — deletion/factory reset, Claude Code memory, backups and restore.
  - `Marketplace/` — GitHub client (cache, rate limits, Keychain/gh token), skill catalog, MCP registry.
  - `Copying/Creator.swift` — new items are built as virtual Claude Code items and installed through the copy engine.
  - `JSON/`, `Parsing/` — order-preserving JSON, minimal TOML, lenient frontmatter.
  - `Localization/` — in-app localization (`tr`) and the Italian dictionary.
- `Sources/AgentDeck` — the SwiftUI app (`Views/`, `Guide/`).

### Localization

The language is chosen inside the app (Settings › General › Language), independently of macOS.
English text is the key in code; other languages are dictionaries.

- In code, wrap every user-facing string in `tr("English text")`. Use `{1}`, `{2}`… for values:
  `tr("Copied {1} items", String(count))`, and `trCount(count, one:, other:)` for plurals.
- Add the Italian translation to `Sources/AgentDeckKit/Localization/ItalianStrings.swift`
  (missing keys fall back to English).
- The help content lives in `Sources/AgentDeck/Guide/GuideContent+English.swift` and
  `GuideContent+Italian.swift`: **when you add or change a feature, update both.**

## Sharing with colleagues

`dist/AgentDeck.app` is ad-hoc signed: on another Mac, open it the first time with right-click › Open.
To avoid that, sign it with a Developer ID and notarize it. Updates can be added with Sparkle.
# agentdeck
# agentdeck
