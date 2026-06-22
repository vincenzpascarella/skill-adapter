---
name: skill-adapter
description: Install and manage external skills from GitHub with project-specific adaptations. Analyzes your codebase to detect deployment targets, SDK constraints, and established patterns, then adapts skill recommendations to match your project's actual capabilities.
when_to_use: When installing a skill from GitHub that needs adaptation to the project's constraints, updating an adapted skill, or listing installed adapted skills.
argument-hint: <install|update|list> [github-url-or-skill-name]
arguments: [action, target]
allowed-tools: Read Grep Bash Agent WebSearch WebFetch AskUserQuestion
---

# Skill Adapter

Route based on `$action`:
- **install** → Install Flow
- **update** → Update Flow
- **list** → List Flow
- Missing or unrecognized → AskUserQuestion to choose an action

---

## Install Flow

**Input**: `$target` must be a GitHub URL. If missing or not a valid URL, AskUserQuestion to request it.

### Step 1: Fetch & Preview

1. Generate a timestamp: `date +%s`
2. Clone the repository:
   ```
   git clone --depth 1 <url> /tmp/skill-adapter-<timestamp>
   ```
3. Find all `SKILL.md` files in the cloned repo.
   - None found → report error, clean up temp directory, stop.
   - Multiple found → AskUserQuestion to select which one.
4. Read the selected SKILL.md. Extract the skill name (from frontmatter `name` field, or from the parent directory name) and description.
5. List all other files in the skill's directory (supporting files, subdirectories).
6. Present a summary to the user:
   - Skill name and description
   - Brief content overview (what the skill covers)
   - Count of supporting files
7. AskUserQuestion: "Do you want to install this skill?" with options Yes / No.
   - No → clean up temp directory, stop.

### Step 2: Select Scope

AskUserQuestion with options:
- **Project (Recommended)**: installs to `.claude/skills/<skill-name>/` in the current project
- **Personal**: installs to `~/.claude/skills/<skill-name>/`

Store the chosen scope and determine the full target installation path.

### Step 3: Install Original Files

1. Create the target skill directory if it doesn't exist.
2. Copy **all files and subdirectories** from the original skill's directory to the target path.
3. Create a `.skill-adapter/` subdirectory inside the target skill directory.
4. **Move** the `SKILL.md` from the target root to `.skill-adapter/original-SKILL.md`.
5. Retrieve the current commit SHA and default branch name from the cloned repo:
   ```
   git -C /tmp/skill-adapter-<timestamp> rev-parse HEAD
   git -C /tmp/skill-adapter-<timestamp> rev-parse --abbrev-ref HEAD
   ```
6. Write `.skill-adapter/source.json`:
   ```json
   {
     "skill_name": "<name>",
     "repository": "<github-url>",
     "branch": "<default-branch>",
     "commit_sha": "<full-sha>",
     "installed_date": "<ISO-8601>",
     "last_updated": "<ISO-8601>",
     "installation_scope": "<project|personal>"
   }
   ```

### Step 4: Run Researcher Agent

1. Read three files and store their contents:
   - **Agent prompt:** `${CLAUDE_SKILL_DIR}/agents/full-mode-skill-adapter-researcher.md`
   - **Adaptations template:** `${CLAUDE_SKILL_DIR}/templates/adaptations-template.md`
   - **Original skill:** `<installation-path>/.skill-adapter/original-SKILL.md` (use the full path determined in Step 3)

2. Spawn an Agent (subagent_type: `general-purpose`) with a prompt assembled in exactly this format:

   ```
   <full content of the agent prompt file>

   ---

   ## Inputs for This Run

   ### Original Skill Content

   <full text of original-SKILL.md>

   ### Project Root Path

   <absolute path to the project root directory>

   ### Installation Path

   <absolute path where the adapted skill was installed, determined in Step 3>

   ### Adaptations Template

   <full text of adaptations-template.md>
   ```

   Replace each `<placeholder>` with the actual content. Do not add, remove, or reorder sections.

3. Wait for the agent to complete and collect its output (the adaptations document).

### Step 5: Review Adaptations

1. Present a summary of the agent's findings:
   - Number of incompatible items (with replacements)
   - Number of partially compatible items
   - Number of compatible items
   - Number of items resolved via search or user input
   - Overall confidence level
2. AskUserQuestion: "Do you approve these adaptations?" with options:
   - **Approve:** Proceed with the merge
   - **Modify:** Ask what to change, apply modifications, re-confirm
3. Write the confirmed adaptations to `<installation-path>/.skill-adapter/adaptations.md`.

### Step 6: Static Merge

1. Read `<installation-path>/.skill-adapter/original-SKILL.md` and `<installation-path>/.skill-adapter/adaptations.md`.
2. Create a new `SKILL.md` at the skill directory root that integrates the original with all adaptations applied:
   - **Preserve** the original's frontmatter structure. Update the `description` to note it has been adapted if appropriate.
   - **Replace** every incompatible API/pattern/feature with its documented replacement throughout the entire content.
   - **Modify** partially compatible sections per the adaptation notes.
   - **Rewrite** sections flagged for rewriting in the adaptations.
   - The result must be a **clean, self-consistent document** that reads as if it was written natively for this project. No "originally X but we use Y" annotations. No contradictions.
3. Write the merged `SKILL.md`.

### Step 7: Cleanup

1. Remove the temporary clone: `rm -rf /tmp/skill-adapter-<timestamp>`
2. Report to the user:
   - Skill name and installation path
   - Total adaptations applied (incompatible replacements + partial modifications + section rewrites)
   - The skill is now available for use

---

## Update Flow

**Input**: `$target` is a skill name or GitHub URL. If missing, run the List Flow internally to display installed skills and AskUserQuestion to select one.

### Step 1: Identify Skill

1. Search for `.skill-adapter/source.json` files in:
   - `.claude/skills/*/` (current project)
   - `~/.claude/skills/*/` (personal scope)
2. If `$target` is a URL → match against the `repository` field.
3. If `$target` is a name → match against the `skill_name` field.
4. If no match found → report error listing available adapted skills, stop.
5. Read the matched `source.json`.

### Step 2: Fetch & Diff

1. Generate a timestamp and clone the latest version:
   ```
   git clone --depth 1 <stored-repository-url> /tmp/skill-adapter-<timestamp>
   ```
2. Get the latest commit SHA:
   ```
   git -C /tmp/skill-adapter-<timestamp> rev-parse HEAD
   ```
3. If the SHA matches the stored `commit_sha` → report "Already up to date", clean up, stop.
4. Locate the SKILL.md in the cloned repo (same path as originally installed).
5. Diff the stored original against the new SKILL.md:
   ```
   diff -u <installation-path>/.skill-adapter/original-SKILL.md /tmp/skill-adapter-<timestamp>/<path>/SKILL.md
   ```
6. Assess the disruption level based on the diff:
   - **Minor**: Wording changes, small additions, no structural changes, <20% of lines changed.
   - **Moderate**: New sections added, existing recommendations modified, some restructuring, 20-50% of lines changed.
   - **Disruptive**: Major restructuring, sections removed, fundamentally different approach, >50% of lines changed.
7. Present to the user:
   - Summary of what changed (additions, removals, modifications)
   - Disruption level assessment
8. AskUserQuestion: "Proceed with the update?" with options Yes / No.
   - No → clean up, stop.

### Step 3: Run Researcher Agent

1. Read the following files and store their contents (use the full installation path identified in Step 1):
   - **Existing adaptations:** `<installation-path>/.skill-adapter/adaptations.md`
   - **Adaptations template:** `${CLAUDE_SKILL_DIR}/templates/adaptations-template.md`
   - **New skill content:** The SKILL.md from the cloned repo at `/tmp/skill-adapter-<timestamp>/`
   - **Diff output:** The diff produced in Step 2

2. Choose the agent prompt based on disruption level:
   - **Minor or Moderate** → read `${CLAUDE_SKILL_DIR}/agents/delta-mode-skill-adapter-researcher.md`
   - **Disruptive** → read `${CLAUDE_SKILL_DIR}/agents/full-mode-skill-adapter-researcher.md`

3. Spawn an Agent (subagent_type: `general-purpose`) with a prompt assembled in exactly one of these formats:

   **If delta mode (minor/moderate):**

   ```
   <full content of delta-mode-skill-adapter-researcher.md>

   ---

   ## Inputs for This Run

   ### Diff Between Old and New Skill

   <full diff output from Step 2>

   ### Existing Adaptations

   <full text of the current adaptations.md>

   ### Full New Skill Content

   <full text of the new SKILL.md from the cloned repo>

   ### Project Root Path

   <absolute path to the project root directory>

   ### Adaptations Template

   <full text of adaptations-template.md>
   ```

   **If full mode (disruptive):**

   ```
   <full content of full-mode-skill-adapter-researcher.md>

   ---

   ## Inputs for This Run

   ### Original Skill Content

   <full text of the new SKILL.md from the cloned repo>

   ### Project Root Path

   <absolute path to the project root directory>

   ### Installation Path

   <absolute path where the adapted skill is installed>

   ### Previous Adaptations (reference only, not authoritative for the new version)

   <full text of the existing adaptations.md>

   ### Adaptations Template

   <full text of adaptations-template.md>
   ```

   Replace each `<placeholder>` with the actual content. Do not add, remove, or reorder sections.

4. Wait for the agent to complete and collect its output.

### Step 4: Review Updated Adaptations

1. Present what changed compared to the previous adaptations:
   - New adaptations added
   - Existing adaptations updated
   - Adaptations removed (original content no longer exists)
   - Items flagged for re-verification
2. AskUserQuestion to confirm the updated adaptations.

### Step 5: Apply Update

1. Replace `<installation-path>/.skill-adapter/original-SKILL.md` with the new version from the cloned repo.
2. Write the updated `<installation-path>/.skill-adapter/adaptations.md`.
3. Create a new merged `<installation-path>/SKILL.md` following the same merge process as Install Step 6.
4. Update `<installation-path>/.skill-adapter/source.json`:
   - Set `commit_sha` to the new SHA
   - Set `last_updated` to the current ISO-8601 timestamp
5. Also update any other files from the original skill that changed (copy new/modified supporting files, remove deleted ones).
6. Remove the temporary clone directory.
7. Report to the user: what changed, adaptations added/updated/removed.

---

## List Flow

1. Search for `.skill-adapter/source.json` files in:
   - `.claude/skills/*/` (current project)
   - `~/.claude/skills/*/` (personal scope)
2. For each found, read the file and display:
   | Field | Value |
   |---|---|
   | Skill name | `skill_name` |
   | Repository | `repository` |
   | Scope | `installation_scope` |
   | Installed | `installed_date` |
   | Last updated | `last_updated` |
   | Commit | first 7 characters of `commit_sha` |
3. If none found → "No adapted skills are currently installed."
