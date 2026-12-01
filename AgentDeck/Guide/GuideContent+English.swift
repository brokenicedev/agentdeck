import SwiftUI

/// English help content (default language).
extension GuideTopic {
    var englishSection: GuideSection {
        switch self {
        case .start:
            GuideSection(
                title: "Welcome", symbol: "hand.wave.fill", color: Color(hex: 0x3B82F6),
                intro: "AgentDeck brings together the configuration of every AI assistant installed on your Mac (Claude Code, Cursor, Codex, Claude Desktop): skills, MCP servers, rules, instruction files, agents, commands and memory. You can see it, create and install new items, copy them between projects and tools, clean up and restore.",
                blocks: [
                    .heading("Getting started"),
                    .steps([
                        "Open **Projects** and press **Add Project** (or drop a folder onto the window or the sidebar). You can also add the projects suggested by Claude Code.",
                        "Open a project: you see what each tool uses, both what lives in the project and what it inherits from the global configuration.",
                        "If a tool is missing something, click **+** in its column to copy it over, or use **Import…** to bring items from other projects.",
                        "Use **New…** to create a skill, MCP server, rule, agent or command, or the **Marketplace** to install ready-made ones.",
                        "Click the **eye** next to an item to read it, edit it or open it in your editor.",
                    ]),
                    .tip("AgentDeck saves a backup before every change: anything you do can be undone from **Settings › Backups**."),
                    .heading("Where to find this help"),
                    .bullets([
                        "**Help › AgentDeck Help** in the menu bar, or **⌘?** from anywhere in the app.",
                        "The **?** button at the top right of every page opens the topic for that page.",
                        "The **?** button in the menu bar panel.",
                    ]),
                    .paragraph("New to skills, rules or agents? Start from **Item kinds**: it explains what each one is for."),
                ]
            )
        case .concepts:
            GuideSection(
                title: "Concepts", symbol: "lightbulb.fill", color: Color(hex: 0xF59E0B),
                intro: "A few concepts explain everything you see in the app.",
                blocks: [
                    .heading("Scope: global or project"),
                    .paragraph("Every item lives either **globally** (in your user folder, valid everywhere, e.g. `~/.claude/skills`) or in a **project** (in the project folder, e.g. `.claude/skills`). In a project, a tool uses both: the project's items plus the global ones."),
                    .heading("Item kinds"),
                    .table([
                        ("Skills", "Folders with a SKILL.md: instructions and resources the agent loads when needed."),
                        ("MCP Servers", "External tools (browser, databases, APIs) connected to the agent."),
                        ("Rules", "Rules for the agent, optionally limited to some files (globs/paths)."),
                        ("Instructions", "Files that are always loaded: CLAUDE.md, AGENTS.md."),
                        ("Agents", "Specialized sub-agents defined in markdown."),
                        ("Commands", "Custom (slash) commands."),
                        ("Memory", "What Claude Code learns and remembers about a project."),
                    ]),
                    .heading("Who sees what"),
                    .paragraph("Each tool reads from a list of paths. A path can be read by several tools: for example `AGENTS.md` is read by Cursor and Codex, and Cursor also reads `~/.claude/skills`. The colored checkmarks in the tables show which tools see an item."),
                    .table([
                        ("Filled ✓", "The tool sees it from its native path."),
                        ("✓ with “compat.”", "The tool sees it by reading another tool's path."),
                        ("+", "The tool doesn't see it: click to copy it over."),
                        ("–", "The tool doesn't support that kind of item in this scope."),
                    ]),
                    .heading("Three different places"),
                    .table([
                        ("**Global** (sidebar)", "View and edit skills, MCP servers, rules… in user-level config (`~/.cursor`, `~/.claude`, …)."),
                        ("**Tools**", "Install status, counts and **global paths** per assistant; open **Paths · Global** to see what exists on disk."),
                        ("**Scan paths**", "Technical list of **where AgentDeck looks** (native, compatibility, custom). Not a substitute for Global: it doesn't create files, it only tells the app where to scan."),
                    ]),
                ]
            )
        case .kinds:
            GuideSection(
                title: "Item kinds", symbol: "square.stack.3d.up.fill", color: Color(hex: 0x6366F1),
                intro: "What each kind of item is for, when the assistant uses it, and where each tool reads it.",
                blocks: [
                    .heading("Skills"),
                    .paragraph("A **skill** is a folder with a `SKILL.md` (plus optional scripts, templates, references). Its description tells the assistant **when** it's relevant; the full instructions are loaded **only when needed**, so you can have many skills without filling the context. Use them for procedures and know-how: “how we write release notes”, “how to build a screen with our UI library”."),
                    .table([
                        ("Claude Code", "~/.claude/skills · .claude/skills"),
                        ("Cursor", "~/.cursor/skills · .cursor/skills · .agents/skills (and Claude's and Codex's, see FAQ)"),
                        ("Codex", "~/.agents/skills · .agents/skills (older: ~/.codex/skills)"),
                        ("Shared", "`.agents/skills`: the skills CLI's folder, read by Cursor and Codex. See **Skills CLI**."),
                    ]),
                    .heading("MCP servers"),
                    .paragraph("An **MCP server** gives the assistant new **tools**: a browser, a database, an API, your company's docs. It's either a **local** program the tool starts (command + arguments) or a **remote** service (URL). The assistant calls its tools when the task needs them."),
                    .table([
                        ("Claude Code", "~/.claude.json · .mcp.json (shared) or ~/.claude.json per project (local)"),
                        ("Cursor", "~/.cursor/mcp.json · .cursor/mcp.json"),
                        ("Codex", "~/.codex/config.toml · .codex/config.toml"),
                        ("Claude Desktop", "claude_desktop_config.json (global only, local servers)"),
                    ]),
                    .heading("Rules"),
                    .paragraph("**Rules** are short guidelines the assistant must follow: style, conventions, things to avoid. They can be **always on** or apply **only to some files** (e.g. `src/**/*.ts`). Unlike skills, they're applied automatically, not chosen."),
                    .table([
                        ("Claude Code", ".claude/rules/*.md (paths: limits them to files)"),
                        ("Cursor", ".cursor/rules/*.mdc (globs, alwaysApply)"),
                    ]),
                    .heading("Instructions"),
                    .paragraph("**Instruction files** are loaded at the start of **every** session: the project's context, commands to run, architecture. Keep them short and essential."),
                    .table([
                        ("CLAUDE.md", "Claude Code (global ~/.claude/CLAUDE.md, project CLAUDE.md)"),
                        ("AGENTS.md", "Cursor and Codex (project), Codex also ~/.codex/AGENTS.md"),
                    ]),
                    .heading("Agents"),
                    .paragraph("**Agents** (sub-agents) are specialized assistants the main assistant can **delegate** a task to: a code reviewer, a test fixer, an expert of your framework. Each is a markdown file with a name, a description (when to use it) and its own instructions; it can be limited to some tools and use a different model. It works in a **separate context** and returns only the result, keeping the main conversation clean."),
                    .table([
                        ("Claude Code", "~/.claude/agents · .claude/agents"),
                        ("Cursor", "~/.cursor/agents · .cursor/agents"),
                    ]),
                    .heading("Commands"),
                    .paragraph("**Commands** are saved prompts **you** launch by typing `/name` in the chat (e.g. `/release-notes`). The assistant doesn't pick them on its own: they're shortcuts for requests you repeat."),
                    .table([
                        ("Claude Code", "~/.claude/commands · .claude/commands"),
                        ("Cursor", "~/.cursor/commands · .cursor/commands"),
                    ]),
                    .heading("Memory"),
                    .paragraph("**Memory** is what Claude Code writes down by itself while working (preferences, decisions, project facts) and reads back in later sessions. You can review and correct it in **Memory**."),
                    .heading("Which one should I use?"),
                    .table([
                        ("Always valid, short", "Instructions (CLAUDE.md / AGENTS.md)"),
                        ("A guideline for some files", "Rule"),
                        ("A procedure used now and then", "Skill"),
                        ("A task to hand off", "Agent"),
                        ("A request you repeat", "Command"),
                        ("Access to an external system", "MCP server"),
                    ]),
                ]
            )
        case .agentsExample:
            GuideSection(
                title: "Agents: an example", symbol: "person.crop.square.fill", color: Color(hex: 0x4B6584),
                intro: "An agent is a colleague your assistant can hand a task to. A concrete example shows how it works and why it helps.",
                blocks: [
                    .heading("The problem"),
                    .paragraph("You ask Claude Code to add a feature. When it's done you want a careful review: bugs, security, your conventions. If the same assistant reviews its own work in the same conversation, it's influenced by what it just wrote, and the conversation fills up with the review work."),
                    .heading("The agent"),
                    .paragraph("You create a `code-reviewer` agent once. It's a markdown file like this:"),
                    .code("""
                    ---
                    name: code-reviewer
                    description: Reviews code changes for bugs, security issues and project conventions. Use it after finishing a change, before committing.
                    tools: Read, Grep, Glob, Bash
                    model: sonnet
                    ---
                    You are a senior reviewer. Look at the current changes (git diff) and report:
                    1. Bugs and edge cases, with file and line
                    2. Security problems
                    3. Deviations from the project's conventions
                    Don't edit files: only report, most serious first.
                    """),
                    .table([
                        ("name", "how you and the assistant refer to it"),
                        ("description", "WHEN to use it: this is what makes the assistant pick it"),
                        ("tools", "what it's allowed to do (here: read and run commands, not edit)"),
                        ("model", "optional: a faster or cheaper model than the main one"),
                        ("body", "its instructions, like a briefing for a colleague"),
                    ]),
                    .heading("What happens when you use it"),
                    .steps([
                        "You ask: “add pagination to the orders list”. Claude Code writes the code as usual.",
                        "When it's done, it reads the agent's description (“use it after finishing a change”) and hands the review to `code-reviewer`. You can also ask explicitly: “have code-reviewer check the changes”.",
                        "The agent starts with a **clean context**: only its instructions and its tools. It reads the diff and the files it needs.",
                        "It returns a short report. The main assistant fixes the issues and tells you what changed.",
                    ]),
                    .heading("Why it helps"),
                    .bullets([
                        "**Fresh eyes**: it doesn't see the main conversation, so it isn't biased by it.",
                        "**Clean conversation**: the long review work stays inside the agent; you only get the result.",
                        "**Safe**: with read-only tools it can't change your files.",
                        "**Same every time**: the checklist is written once and reused in every project where you install it.",
                        "**Cheaper**: it can run on a lighter model than the main one.",
                    ]),
                    .heading("Other ideas"),
                    .table([
                        ("test-fixer", "runs the tests, finds why they fail and fixes them"),
                        ("framework-expert", "answers questions about your framework (e.g. Nitrogen) using its skills and docs MCP server"),
                        ("migration-writer", "writes database migrations following your conventions"),
                        ("docs-writer", "updates README and docs after a change"),
                    ]),
                    .heading("Create it in AgentDeck"),
                    .steps([
                        "Open **Agents** and press **New…**.",
                        "Name `code-reviewer`, a description that says **when** to use it, and the instructions as content.",
                        "Choose **where** (Global to have it in every project, or a single project) and **for which tools** (Claude Code, Cursor).",
                        "Press **Install**. To limit its tools or pick a model, open it with the eye › **Edit** and add the `tools:` and `model:` lines to the header.",
                        "In Claude Code, the `/agents` command lists the agents it sees.",
                    ]),
                    .heading("Run it from AgentDeck"),
                    .paragraph("An agent is just a set of instructions: it isn't tied to a tool or a folder. When you run it, you choose **with which tool** and **in which folder**, and AgentDeck passes the agent along, so it works even where it isn't installed."),
                    .steps([
                        "Press **Run…** on the agent's page, or the green **play** button next to it in a project or in the Agents library.",
                        "**With**: pick the tool (any whose command-line tool is installed: Claude Code, Cursor, Codex).",
                        "**In**: pick a project, the home folder or **Other folder…** for any folder.",
                        "Optionally write the **task** (e.g. “format the files changed today”), then press **Run**.",
                        "Terminal opens with the session started: you follow the agent and can keep talking to it. **Command** shows (and copies) the exact command.",
                    ]),
                    .table([
                        ("Claude Code", "runs the session as the agent (`--agents` + `--agent`), with its tools and model"),
                        ("Cursor, Codex", "no agent option: the session starts with the agent's instructions and your task; tool and model limits don't apply"),
                    ]),
                    .tip("Write the description as “use it when… / after…”: a vague description (“a code reviewer”) means the assistant rarely picks the agent on its own."),
                ]
            )
        case .overview:
            GuideSection(
                title: "Overview", symbol: "sparkles.rectangle.stack", color: Color(hex: 0x3B82F6),
                intro: "The summary of everything: how many tools you have, how many skills, MCP servers and rules, how many projects.",
                blocks: [
                    .bullets([
                        "Click a **tile** to go to the matching section.",
                        "The **Tools** section shows whether each assistant is installed and how many global items it has.",
                        "The **Projects** section opens a project directly.",
                    ]),
                ]
            )
        case .projects:
            GuideSection(
                title: "Projects", symbol: "folder.fill", color: Color(hex: 0xF59E0B),
                intro: "Your project folders. For each one AgentDeck reads every tool's configuration.",
                blocks: [
                    .heading("Adding a project"),
                    .steps([
                        "Press **Add Project** (⌘O, or at the bottom of the sidebar) and choose one or more folders,",
                        "or drop folders from Finder onto the window or the sidebar,",
                        "or press **Add** next to a project **suggested by Claude Code**.",
                    ]),
                    .heading("Managing projects"),
                    .bullets([
                        "Right-click a card: **Show in Finder**, **Rename…**, **Remove from List** (the folder itself is not touched).",
                        "Filters: **Configured** shows projects with their own configuration, **Global only** those that only use the global configuration.",
                        "The chips on a card summarize what's in the project (e.g. “4 rules”, “AGENTS.md”); the icons show which tools have something there.",
                    ]),
                ]
            )
        case .projectPage:
            GuideSection(
                title: "Project page", symbol: "folder.badge.gearshape", color: Color(hex: 0xF59E0B),
                intro: "The project's effective configuration: what each tool sees when working here.",
                blocks: [
                    .heading("How to read it"),
                    .bullets([
                        "The **tool tiles** at the top show how many items of the chosen kind each tool sees and which instructions file it uses. Click a tile to highlight only what that tool sees.",
                        "Pick the **kind** (Skills, MCP, Rules…) with the selector.",
                        "**In this project**: what lives in the project folder.",
                        "**Inherited from global**: the global configuration that also applies here.",
                        "If a project item has the same name as a global one, “overrides global” appears: in that project the project version wins.",
                    ]),
                    .heading("Actions"),
                    .bullets([
                        "**+** in a tool's column: makes the item available to that tool (copy with conversion).",
                        "**Import…**: brings items from other projects or from global into the project.",
                        "Click an item: opens its details.",
                        "At the top: **Paths** (where each tool looks in this project), **Memory** (if Claude Code has one for the project), the **…** menu (Finder, Rename, Remove).",
                    ]),
                ]
            )
        case .global:
            GuideSection(
                title: "Global", symbol: "globe", color: Color(hex: 0x14B8A6),
                intro: "The user configuration, valid in every project. It works like a project page: tool tiles, kind selector, New…, Import…, and + to make an item available to another tool.",
                blocks: [
                    .paragraph("Here you find for example `~/.claude/skills`, `~/.cursor/mcp.json`, `~/.codex/config.toml` and the Claude Desktop file."),
                    .tip("Skills built into the tools (e.g. Cursor's ones in `~/.cursor/skills-cursor`) are hidden: show them with the “Show the skills built into the tools” checkbox. They can't be edited or deleted."),
                ]
            )
        case .library:
            GuideSection(
                title: "Skills, MCP, Rules…", symbol: "square.grid.2x2.fill", color: Color(hex: 0x8B5CF6),
                intro: "A library for each kind: every item with the same name grouped together, wherever it is. To learn what each kind is for, see **Item kinds**.",
                blocks: [
                    .bullets([
                        "Each card shows **where** the item is (Global, project names) and which tools see it.",
                        "“**identical copies**” or “**N different versions**”: useful to spot a project with an old version.",
                        "**In several places** filter: only items present in more than one location.",
                        "The **eye** opens a preview; clicking the card opens its details.",
                        "**New…** creates an item of this kind (see Creating and installing).",
                    ]),
                    .tip("To align a skill across projects: open it, look at **Also in**, then use **Copy to…** towards the projects with the old version."),
                ]
            )
        case .item:
            GuideSection(
                title: "Item details", symbol: "doc.text.magnifyingglass", color: Color(hex: 0x6366F1),
                intro: "Everything about a single item.",
                blocks: [
                    .bullets([
                        "**Who sees it**: for each tool, whether and how it sees the item. **Make available** copies it to a tool that doesn't see it.",
                        "**Location**: file or folder, with Show in Finder and Open (in the default editor).",
                        "**Also in**: the same item in other projects, marked “identical” or “different”.",
                        "**Content**: rendered markdown (switch to Source to see the raw text), or the MCP server configuration with tokens hidden. **Edit** changes the file, with a backup.",
                        "**Copy to…**: towards other projects or tools. **Delete…**: with confirmation and backup. For agents, **Run…** starts them in Terminal.",
                    ]),
                    .tip("The eye button, next to items in project pages, libraries and the Copy, Import and Reset sheets, opens a quick preview with Edit, Open in Editor and Show in Finder. Choose the editor in Settings › General."),
                ]
            )
        case .copy:
            GuideSection(
                title: "Copying between projects and tools", symbol: "doc.on.doc.fill", color: Color(hex: 0x3B82F6),
                intro: "Copy to… sends an item to one or more projects (or to global) for a tool, converting it to the right format.",
                blocks: [
                    .steps([
                        "Open the item and press **Copy to…** (or right-click › Copy to…).",
                        "Choose the **destinations** (several projects at once is fine) and the **tool**.",
                        "Check the **preview**: for each destination you see the path and the status (New, Already identical, Exists different, Not possible) with the conversions applied.",
                        "If it already exists, choose **Overwrite**, **Append** (instructions only) or **Skip**, then press **Copy**.",
                    ]),
                    .heading("Automatic conversions"),
                    .table([
                        ("MCP → Claude Code", "adds \"type\": \"http\" to remote servers; ${env:X} → ${X}"),
                        ("MCP → Cursor", "${X} → ${env:X}"),
                        ("MCP → Codex", "writes [mcp_servers.name] to the TOML; headers → http_headers"),
                        ("MCP → Claude Desktop", "local servers only: remote ones are added as connectors"),
                        ("Cursor rule → Claude", ".mdc → .claude/rules/*.md, globs → paths"),
                        ("Claude rule → Cursor", "paths → globs + alwaysApply"),
                        ("CLAUDE.md ↔ AGENTS.md", "copy or append"),
                    ]),
                    .warning("If an MCP server contains plain-text tokens, the preview says so: they are copied as they are. In project files, prefer ${…} variables."),
                ]
            )
        case .importing:
            GuideSection(
                title: "Importing into a project", symbol: "square.and.arrow.down.fill", color: Color(hex: 0x22C55E),
                intro: "The opposite of Copy to…: from a project page, choose what to bring in.",
                blocks: [
                    .steps([
                        "On the project page press **Import…**.",
                        "Pick the kind and tick the items, grouped by source (Global and other projects).",
                        "Choose the destination tool, check the preview and press **Import**.",
                    ]),
                ]
            )
        case .creating:
            GuideSection(
                title: "Creating and installing", symbol: "plus.square.fill", color: Color(hex: 0x22C55E),
                intro: "Create new skills, MCP servers, rules, agents and commands, and install them for several tools and projects at once.",
                blocks: [
                    .steps([
                        "Press **New…** in a library (e.g. Skills) or on a project page.",
                        "Fill in the fields. Skills can be **written** in the app, taken **from a folder** with a SKILL.md, or downloaded **from GitHub** (a link to the skill folder).",
                        "Choose **where** (Global and/or projects) and **for which tools**.",
                        "Check the **preview**: each tool gets its own format and location. Press **Install**.",
                    ]),
                    .table([
                        ("MCP server", "local (command, arguments, variables) or remote (URL, headers)"),
                        ("Rule", "always on, or only for some files (patterns such as src/**/*.ts)"),
                        ("Skill", "name, description and instructions in markdown (SKILL.md)"),
                        ("Agent / Command", "name, description and markdown content"),
                    ]),
                    .tip("Write tokens as `${NAME}` instead of their value: they're converted to each tool's syntax and don't end up in project files."),
                ]
            )
        case .marketplace:
            GuideSection(
                title: "Marketplace", symbol: "shippingbox.fill", color: Color(hex: 0xF97316),
                intro: "Skills from GitHub repositories and MCP servers from the Claude Marketplace (connectors) and the official MCP registry, installable in one step.",
                blocks: [
                    .steps([
                        "Open **Marketplace** and pick **Skills** or **MCP Servers**.",
                        "Search, then use the eye to **preview** (a skill's SKILL.md) or the arrow to open the source page.",
                        "Press **Install…**: the New sheet opens already filled in. Choose where and for which tools, then **Install**.",
                    ]),
                    .bullets([
                        "Skill sources are GitHub repositories (`anthropics/skills` by default). Add more in **Settings › General**, e.g. `owner/repo` or a link to a folder.",
                        "**MCP Servers** lists Claude's official connectors (e.g. Spark, Gmail, Notion) and results from registry.modelcontextprotocol.io. Desktop extensions such as **Spark** download a `.mcpb` into Application Support; Spark Mail must be running with **Spark CLI** enabled (Settings › AI Agents).",
                        "“Installed” means an item with that name already exists somewhere.",
                        "The marketplace uses the network only while it's open. You can turn it off in Settings › General. (Apart from it, AgentDeck only checks for its own updates.)",
                    ]),
                    .heading("GitHub limits"),
                    .paragraph("Without a token GitHub allows about 60 listings per hour; file contents aren't limited and listings are cached, so normal use stays well below. If the limit is reached, the marketplace says until when and keeps showing saved data. To raise the limit, log in with the GitHub CLI (`gh auth login`, used automatically) or paste a token in Settings › General (it's stored in the Keychain)."),
                    .warning("Third-party items: skills can contain scripts and MCP servers run code on your Mac. Check the content before installing."),
                ]
            )
        case .skillsCLI:
            GuideSection(
                title: "Skills CLI", symbol: "shippingbox.circle.fill", color: Color(hex: 0x10B981),
                intro: "The `skills` command-line tool (skills.sh, `npx skills add …`) installs skills into a folder shared by several assistants: `.agents/skills` in a project, `~/.agents/skills` globally. This section appears when the CLI was used on this Mac or a shared folder exists.",
                blocks: [
                    .heading("Who reads the shared folder"),
                    .table([
                        ("Cursor", "Always: `.agents/skills` is one of its own folders. (Cursor's command line doesn't load `~/.agents/skills` yet, a known bug.)"),
                        ("Codex", "Always: it's where Codex looks for skills."),
                        ("Claude Code", "Only where you turn on **Claude Code reads it**."),
                    ]),
                    .heading("Making Claude Code read it"),
                    .steps([
                        "Open **Skills CLI**. Each shared folder (global and per project) has its own section.",
                        "Turn on **Claude Code reads it**: AgentDeck adds a link for each skill in `.claude/skills` (the same thing the CLI does when you pick Claude Code).",
                        "At every refresh AgentDeck links new skills and removes links of skills that are gone.",
                        "Turn it off to remove the links: only links pointing into `.agents/skills` are removed (with backup); the skills stay where they are.",
                    ]),
                    .bullets([
                        "Links are relative (`../../.agents/skills/name`), so a project's links still work if you move it or commit them.",
                        "If `.claude/skills` already has a real skill with the same name, AgentDeck leaves it alone and marks it “name taken”.",
                        "Cursor also reads `.claude/skills` for compatibility, so with links on it may see the same skill twice.",
                    ]),
                    .heading("Skills and their origin"),
                    .bullets([
                        "**owner/repo** badge: installed by the CLI (recorded in its lock file, `~/.agents/.skill-lock.json` or the project's `skills-lock.json`). Hover it for the source, commit and date.",
                        "**added by hand**: in the folder but not in the lock file; the CLI can't update it.",
                        "The eye previews and edits SKILL.md; the `…` menu opens details, shows the folder in Finder, or removes the skill with the CLI.",
                    ]),
                    .heading("Running the CLI"),
                    .paragraph("**Install Skills…**, **Check for Updates**, **Update All** and **Remove with the CLI…** open Terminal with the `skills` command (through `npx` if it isn't installed globally), so you can answer its questions. Refresh AgentDeck (⌘R) when it's done. AgentDeck itself doesn't use the network for this."),
                    .warning("Third-party skills can contain scripts: check what you install."),
                ]
            )
        case .memory:
            GuideSection(
                title: "Memory", symbol: "brain.head.profile", color: Color(hex: 0xEC4899),
                intro: "What Claude Code remembers between sessions, for each project (`~/.claude/projects/<project>/memory`).",
                blocks: [
                    .bullets([
                        "Each card is a project with its number of memories by type (user, feedback, project, reference).",
                        "Open a project: **MEMORY.md** is the index loaded in every session; the single memories are below.",
                        "Click a memory to **read and edit it** (Save), or **Delete** it (its line in the index is removed too).",
                        "**Clear Memory…** deletes every memory of the project (with backup).",
                    ]),
                    .paragraph("Fixed instructions (CLAUDE.md) are not memory: you find them under **Instructions**."),
                    .tip("Cursor and Codex don't keep memory in manageable files (Cursor keeps it in its database or in the cloud), so only Claude Code is shown here."),
                ]
            )
        case .tools:
            GuideSection(
                title: "Tools", symbol: "wrench.and.screwdriver.fill", color: Color(hex: 0x64748B),
                intro: "The installed assistants and the global paths they read.",
                blocks: [
                    .bullets([
                        "Each card shows whether the tool is installed and how many global skills, MCP servers, rules and instructions it sees.",
                        "Below, for each tool, its **global paths** (green dot = exists) and what it looks for in every project.",
                        "The card's **…** menu: **Show Paths** (scope-specific view) and **Factory Reset…**.",
                        "From **Paths · Global** you can open **Scan paths** (compatibility and custom rules).",
                    ]),
                    .tip("To **add or change** global skills/MCP, use the **Global** page—not Scan paths."),
                ]
            )
        case .reset:
            GuideSection(
                title: "Factory reset", symbol: "arrow.counterclockwise", color: Color(hex: 0xEF4F5A),
                intro: "Brings a tool back to its initial state by removing what you added: skills, MCP servers, rules, agents, commands, instructions and (for Claude Code) memory.",
                blocks: [
                    .steps([
                        "In **Tools**, open the tool's **…** menu and choose **Factory Reset…**.",
                        "Choose **where** (Global and/or projects) and **what**: nothing is preselected.",
                        "Check the **Will be removed** list. “Also gone for…” marks items shared with other tools.",
                        "Type the **tool name** to confirm and press **Remove**.",
                    ]),
                    .bullets([
                        "Only what belongs to the tool is removed. Other tools' items read through compatibility stay (e.g. Claude's skills seen by Cursor).",
                        "From shared files such as `~/.claude.json` only the server entry is removed: the rest of the file stays intact.",
                        "Skills built into the tools are never touched.",
                    ]),
                    .tip("Everything goes into a single backup: **Settings › Backups › Restore** puts everything back."),
                ]
            )
        case .reads:
            GuideSection(
                title: "Scan paths", symbol: "folder.badge.gearshape", color: Color(hex: 0x06B6D4),
                intro: "Which folders AgentDeck checks for each tool. To edit global skills and MCP, use **Global** and **Tools**; here you tune discovery (compatibility and custom paths).",
                blocks: [
                    .table([
                        ("native", "A path the tool reads on its own."),
                        ("compatibility", "Another tool's path this tool can read (e.g. Cursor → .claude/skills)."),
                        ("custom", "Added by you."),
                    ]),
                    .bullets([
                        "Use the switch to turn a path on or off: AgentDeck rescans right away.",
                        "**Add scan path**: tool, scope, kind (skill, MCP, …) and a relative or absolute path.",
                    ]),
                    .heading("Path scope"),
                    .table([
                        ("**Global**", "A single location under your home folder, e.g. `~/.claude/rules`. Use `~/` or an absolute path."),
                        ("**Every project**", "The same **relative** path in **every** project in AgentDeck's list, e.g. `.claude/skills`."),
                        ("**Selected projects**", "Like every project, but only in the project folders you tick (handy when you have many repos and the path applies to just a few)."),
                    ]),
                    .paragraph("Having an app installed (e.g. Spark Mail) does **not** add anything here by itself: you need a path or the Marketplace; Scan paths only describes where **AgentDeck** looks on disk."),
                    .heading("Paths on the project page"),
                    .paragraph("The **Paths** link inside a project shows what AgentDeck checks **in that project** (not the full list or custom rules). For the full map and compatibility, use **Scan paths** in the sidebar."),
                    .heading("Default paths"),
                    .table([
                        ("Claude Code · global", "~/.claude.json (MCP), ~/.claude/skills, agents, commands, rules, CLAUDE.md"),
                        ("Claude Code · project", ".mcp.json, .claude/skills, agents, commands, rules, CLAUDE.md, CLAUDE.local.md"),
                        ("Cursor · global", "~/.cursor/mcp.json, ~/.cursor/skills, ~/.agents/skills, agents, commands (+ ~/.claude/skills, ~/.codex/skills, compatibility)"),
                        ("Cursor · project", ".cursor/mcp.json, .cursor/rules, skills, agents, commands, .agents/skills, AGENTS.md (+ .claude/skills, .codex/skills)"),
                        ("Codex · global", "~/.codex/config.toml (MCP), ~/.agents/skills, ~/.codex/skills (legacy), ~/.codex/AGENTS.md"),
                        ("Codex · project", ".codex/config.toml, .agents/skills, .codex/skills (legacy), AGENTS.md"),
                        ("Claude Desktop", "~/Library/Application Support/Claude/claude_desktop_config.json"),
                    ]),
                    .warning("Scan paths tell AgentDeck what to look for: they don't change the tools' configuration. To change what Cursor actually reads, use its own setting (see FAQ)."),
                ]
            )
        case .backup:
            GuideSection(
                title: "Backups and undo", symbol: "clock.arrow.circlepath", color: Color(hex: 0x22C55E),
                intro: "Every edit, copy, deletion or reset first saves the touched files in `~/Library/Application Support/AgentDeck/Backups`.",
                blocks: [
                    .steps([
                        "Open **Settings** (⌘,) › **Backups**.",
                        "Find the operation (e.g. “Factory reset · Cursor”) and press **Restore**.",
                    ]),
                    .bullets([
                        "Before restoring, the current state is saved in a new backup too.",
                        "From the menu bar: **Last change › Cancel** restores the latest backup.",
                    ]),
                ]
            )
        case .appearance:
            GuideSection(
                title: "Settings", symbol: "gearshape.fill", color: Color(hex: 0x8B5CF6),
                intro: "Settings (⌘,) has three tabs: General, Appearance and Backups.",
                blocks: [
                    .heading("General"),
                    .bullets([
                        "**Language**: English (default) or Italiano. The whole interface, this help included, switches immediately.",
                        "**Open files with**: the editor used by Open and Open in Editor (Cursor, VS Code, Xcode… when installed), or the system default.",
                        "**Menu bar**: shows or hides the AgentDeck icon at the top of the screen.",
                        "**Marketplace**: turn it on or off (when off, it never uses the network).",
                        "**Updates**: check automatically (once a day) for a new version of AgentDeck, or **Check for Updates…** now (also in the AgentDeck menu). The update is downloaded and installed only after you confirm.",
                        "**GitHub access**: shows which token is used; paste a token (stored in the Keychain) or let AgentDeck use the GitHub CLI login.",
                        "**Skill sources**: the GitHub repositories the marketplace reads skills from; **Clear cache** removes downloaded data.",
                    ]),
                    .heading("Appearance"),
                    .bullets([
                        "**Theme**: pick a preset from the previews.",
                        "**Color scheme**: System (follows the Mac), Light or Dark (forced).",
                        "**Density**: Compact or Comfortable.",
                        "**Reduce transparency**: solid cards and a plain background.",
                        "**Reduce motion**: no animations.",
                    ]),
                    .heading("Backups"),
                    .paragraph("Every operation that changed files, with **Restore**. See **Backups and undo**."),
                ]
            )
        case .menuBar:
            GuideSection(
                title: "Menu bar", symbol: "menubar.rectangle", color: Color(hex: 0x14B8A6),
                intro: "The AgentDeck icon at the top right opens a quick panel, even with the window closed.",
                blocks: [
                    .bullets([
                        "**Tools**: what each assistant sees globally.",
                        "**Projects**: click to open the project in AgentDeck.",
                        "**Add Project** and **Refresh**.",
                        "**Last change › Cancel**: restores the latest backup (with confirmation).",
                        "**Help**, **Settings**, **Quit**.",
                    ]),
                    .paragraph("With the menu bar icon on, closing the window also removes AgentDeck from the Dock, leaving only the icon at the top; opening a window brings the Dock icon back."),
                    .tip("Turn it on or off in Settings › General › Menu bar."),
                ]
            )
        case .shortcuts:
            GuideSection(
                title: "Shortcuts", symbol: "keyboard.fill", color: Color(hex: 0x64748B),
                intro: "Keyboard shortcuts.",
                blocks: [
                    .table([
                        ("⌘O", "Add project"),
                        ("⌘R", "Refresh (rescan everything)"),
                        ("⌘F", "Search in the page"),
                        ("⌘[", "Back"),
                        ("⌘,", "Settings"),
                        ("⌘?", "Help (opens the topic of the current page)"),
                        ("⌘S", "Save, in the preview's Edit mode"),
                        ("Return", "Confirm the main button of a sheet"),
                        ("Esc", "Close a sheet or the preview"),
                    ]),
                ]
            )
        case .faq:
            GuideSection(
                title: "FAQ", symbol: "questionmark.bubble.fill", color: Color(hex: 0xF97316),
                intro: "Common questions.",
                blocks: [
                    .heading("Why does Cursor see Claude Code's skills?"),
                    .paragraph("Cursor has a fixed list of folders it reads skills from. Its own are `.cursor/skills` and `.agents/skills` (also in your home folder); then, for compatibility, `.claude/skills`, `.claude/plugins`, `.codex/skills` and others. Other tools' folders depend on a single Cursor setting, on by default: **Cursor Settings › Third-Party Imports › Include Third-Party Plugins, Skills, and Other Configs**. Turning it off makes Cursor stop reading them (and stop importing Claude Code hooks and other configs too)."),
                    .heading("How do I share a skill between Claude Code and Cursor without duplicating it?"),
                    .paragraph("Put it in Claude's folder (`~/.claude/skills` or the project's `.claude/skills`): with Third-Party Imports on, Cursor reads it too. In AgentDeck its row shows both tools, Cursor marked “compat.”. Copying it to `.cursor/skills` as well would create a second copy to keep in sync."),
                    .heading("What's the difference between rules, instructions and skills?"),
                    .paragraph("Instructions are always loaded, rules are applied automatically (to all files or some), skills are loaded only when the assistant decides they're relevant. See **Item kinds**."),
                    .heading("I changed something but the tool doesn't see it"),
                    .paragraph("Most tools read their configuration when a session starts: start a new Claude Code / Codex session, or reload the Cursor window. New MCP servers may also need the tool to be restarted."),
                    .heading("Why can't I add a remote MCP server to Claude Desktop?"),
                    .paragraph("Claude Desktop's configuration file only accepts local servers (a command to run). Remote servers are added as connectors from the Claude app's settings."),
                    .heading("Does AgentDeck send my data anywhere?"),
                    .paragraph("No. Everything is read and written on your Mac. The only network requests are the marketplace's (listing GitHub sources and searching the MCP registry), only while its page is open, and the update check (GitHub Releases of the AgentDeck repository), which you can turn off in Settings › General. Tokens stay in the Keychain."),
                    .heading("Why is an item marked “built-in”?"),
                    .paragraph("It ships with the tool (e.g. Cursor's skills in `~/.cursor/skills-cursor`): it can be read but not edited, included in a reset or deleted."),
                    .heading("I deleted something by mistake"),
                    .paragraph("Settings › Backups › Restore on that operation, or **Last change › Cancel** from the menu bar."),
                    .heading("A tool doesn't show up"),
                    .paragraph("AgentDeck detects Claude Code, Cursor, Codex and Claude Desktop from their folders and apps. If you installed one recently, press ⌘R."),
                ]
            )
        }
    }
}
