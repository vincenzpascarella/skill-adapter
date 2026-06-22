# skill-adapter

A Claude Code plugin that installs external skills from GitHub and adapts them to your project's specific constraints.

## Problem

Community-maintained skills often assume the latest platform versions and APIs. When working on projects with older deployment targets or different constraints, these skills provide incorrect or unusable guidance. For example, a SwiftUI skill might recommend `@Observable` (iOS 17+) when your project targets iOS 15, or a React skill might use Server Components when your project runs on React 17.

## Solution

Skill Adapter creates a compatibility layer between the original skill and your project:

1. **Installs** the original skill from GitHub
2. **Analyzes** your project's constraints (deployment targets, SDK versions, established patterns, existing AI documentation)
3. **Generates** a structured adaptations document listing every incompatibility and its replacement
4. **Produces** a merged SKILL.md that reads as if it was written natively for your project

The original skill is preserved for future updates. The adaptations document is structured and editable, so you can manually refine it.

---

## Installation

### Any agent (universal)

Works with Claude Code, Codex, Cursor, Gemini CLI, Kimi Code, OpenCode, Pi, and [60+ other agents](https://github.com/vercel-labs/skills):

```bash
npx skills add vincenzpascarella/skill-adapter
```

### Claude Code

#### From GitHub (recommended)

```
/plugin marketplace add vincenzpascarella/skill-adapter
/plugin install skill-adapter@skill-adapter
/reload-plugins
```

#### From a local clone

```
/plugin marketplace add /path/to/skill-adapter
/plugin install skill-adapter@skill-adapter-local
/reload-plugins
```

### OpenCode

Add to your `opencode.json`:

```json
{
  "plugin": ["skill-adapter@git+https://github.com/vincenzpascarella/skill-adapter.git"]
}
```

### Other agents

Follow your tool's official documentation on installing Agent Skills. The skill content lives in `skill-adapter/SKILL.md`.

---

## Usage

```
/skill-adapter install <github-url>
/skill-adapter update <skill-name-or-github-url>
/skill-adapter list
```

### Install a skill

```
/skill-adapter install https://github.com/someone/swiftui-patterns
```

Fetches the skill, shows a summary, asks for confirmation and scope (project or personal), then runs a researcher agent that analyzes your project and adapts the skill.

### Update an adapted skill

```
/skill-adapter update swiftui-patterns
```

Checks for new commits on the original repository, shows what changed, and re-evaluates adaptations. Minor updates use a focused delta analysis (faster, preserves existing adaptations). Disruptive updates trigger a full re-analysis.

### List installed adapted skills

```
/skill-adapter list
```

Shows all adapted skills with their source repository, installation scope, and version info.

---

## Detailed Flows

### Install Flow

```
Step 1: Fetch & Preview
  |-- Clone the skill repository from GitHub (shallow clone)
  |-- Locate SKILL.md (if multiple found, ask which one)
  |-- Display summary: name, description, content overview, supporting files
  |-- Ask for confirmation to proceed
  v
Step 2: Select Scope
  |-- Ask: Project scope (recommended) or Personal scope
  v
Step 3: Install Original Files
  |-- Copy all skill files to the chosen scope path
  |-- Move SKILL.md to .skill-adapter/original-SKILL.md
  |-- Write source.json with repository URL, commit SHA, dates
  v
Step 4: Run Researcher Agent (full mode)
  |-- Agent detects: platform, language, framework, version constraints
  |-- Agent reads: CLAUDE.md, .cursorrules, existing skills, other AI config
  |-- Agent scans: codebase patterns, APIs in use, architecture
  |-- Agent catalogs: every recommendation in the skill
  |-- Agent cross-references: each recommendation against project constraints
  |-- Agent resolves uncertainties: WebSearch for docs, then AskUserQuestion
  |-- Agent outputs: structured adaptations document
  v
Step 5: Review Adaptations
  |-- Present summary: incompatible, partially compatible, compatible counts
  |-- Ask for approval (with option to modify)
  |-- Write confirmed adaptations to .skill-adapter/adaptations.md
  v
Step 6: Static Merge
  |-- Read original skill + adaptations
  |-- Create a clean, adapted SKILL.md with all replacements applied
  |-- No contradictions, no "originally X but we use Y" annotations
  v
Step 7: Cleanup
  |-- Remove temporary clone
  |-- Report: skill name, path, adaptation count
```

### Update Flow

```
Step 1: Identify Skill
  |-- Match by name or URL against installed .skill-adapter/source.json files
  |-- If no target given, list installed skills and ask
  v
Step 2: Fetch & Diff
  |-- Clone latest version from the stored repository URL
  |-- Compare commit SHAs (if identical, report "up to date" and stop)
  |-- Diff the stored original against the new version
  |-- Assess disruption level: Minor / Moderate / Disruptive
  |-- Present change summary, ask for confirmation
  v
Step 3: Run Researcher Agent (mode depends on disruption)
  |-- Minor/Moderate -> delta-mode agent:
  |     |-- Focuses only on changed sections
  |     |-- Preserves existing adaptations that still apply
  |     |-- Marks entries as [unchanged], [updated], [new], [removed], [verify]
  |-- Disruptive -> full-mode agent:
  |     |-- Re-analyzes the entire skill from scratch
  |     |-- Uses existing adaptations as reference only
  v
Step 4: Review Updated Adaptations
  |-- Present what changed vs previous adaptations
  |-- Ask for confirmation
  v
Step 5: Apply Update
  |-- Replace stored original with new version
  |-- Write updated adaptations
  |-- Create new merged SKILL.md
  |-- Update source.json (new SHA, new timestamp)
  |-- Copy any changed supporting files from the original
  |-- Cleanup and report
```

---

## Directory Structure

### Plugin (this repository)

```
skill-adapter/                              Repo root
├── .claude-plugin/
│   ├── marketplace.json                    Marketplace entry
│   └── plugin.json                         Plugin manifest
├── .codex-plugin/
│   └── plugin.json                         Codex plugin manifest
├── .cursor-plugin/
│   └── plugin.json                         Cursor plugin manifest
├── .kimi-plugin/
│   └── plugin.json                         Kimi plugin manifest
├── .opencode/
│   └── plugins/
│       └── skill-adapter.js                OpenCode plugin entry point
├── skill-adapter/
│   ├── SKILL.md                            Main skill with install/update/list flows
│   ├── agents/
│   │   ├── full-mode-skill-adapter-researcher.md    Agent for complete analysis
│   │   └── delta-mode-skill-adapter-researcher.md   Agent for focused update analysis
│   ├── hooks/
│   │   └── check-updates.sh                Optional SessionStart update-notification hook
│   └── templates/
│       └── adaptations-template.md          Schema for the adaptations document
├── package.json
├── LICENSE
└── README.md
```

### Adapted Skill (created per installed skill)

```
.claude/skills/<skill-name>/
├── .skill-adapter/
│   ├── original-SKILL.md          Unmodified SKILL.md from GitHub
│   ├── adaptations.md             Structured adaptations with reasons and sources
│   └── source.json                Repository URL, commit SHA, dates, scope
└── SKILL.md                       Merged result (what Claude actually uses)
```

### source.json Schema

```json
{
  "skill_name": "swiftui-patterns",
  "repository": "https://github.com/someone/swiftui-patterns",
  "branch": "main",
  "commit_sha": "a1b2c3d4e5f6...",
  "installed_date": "2026-05-15T10:30:00Z",
  "last_updated": "2026-05-15T10:30:00Z",
  "installation_scope": "project"
}
```

---

## Update Check Hook

An optional SessionStart hook checks for available updates every 12 hours. It queries GitHub for new commits on tracked repositories and prints a notification. It does **not** auto-update; updates only happen when you explicitly run `/skill-adapter update`.

### Setup

Add to your `.claude/settings.json` or `.claude/settings.local.json`:

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup",
        "hooks": [
          {
            "type": "command",
            "command": "bash <path-to-skill-adapter>/hooks/check-updates.sh"
          }
        ]
      }
    ]
  }
}
```

Replace `<path-to-skill-adapter>` with the path to the installed skill directory:
- Project scope: `.claude/skills/skill-adapter`
- Personal scope: `~/.claude/skills/skill-adapter`

### Requirements

- `gh` (GitHub CLI) installed and authenticated
- `python3` available (pre-installed on macOS)

### Throttle

The hook stores a timestamp at `~/.claude/.skill-adapter-last-check`. It exits immediately if less than 12 hours have passed since the last check, keeping session startup fast.

---

## Design Principles

**Preserve the original.** The source SKILL.md is never modified. It lives in `.skill-adapter/original-SKILL.md` and is used as the diff baseline for updates.

**Structured adaptations.** Every incompatibility is recorded with a reason, replacement, confidence level, and source (documentation URL or user confirmation). This makes the adaptation logic auditable and manually editable.

**Clean merged output.** The final SKILL.md reads as if it was written natively for the project. No annotations like "originally X but we use Y", no contradictions.

**Minimal disruption on updates.** Delta mode reuses existing adaptations where the underlying content hasn't changed, avoiding unnecessary re-analysis for minor upstream fixes.

**No auto-updates.** The hook notifies; the user decides. Updates are always explicit and reviewed before applying.

---

## License

MIT. See [LICENSE](LICENSE).
