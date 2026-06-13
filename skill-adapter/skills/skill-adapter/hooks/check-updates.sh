#!/bin/bash
# Skill Adapter: Update Check Hook
#
# SessionStart hook that checks for available updates to adapted skills.
# Runs at most once every 12 hours (throttled via timestamp file).
# Outputs a notification for Claude to relay to the user. Does not auto-update.
#
# Requirements: git, gh (GitHub CLI, authenticated)
#
# Configuration: add to .claude/settings.json or .claude/settings.local.json:
#
#   {
#     "hooks": {
#       "SessionStart": [
#         {
#           "matcher": "startup",
#           "hooks": [
#             {
#               "type": "command",
#               "command": "bash <path-to-skill-adapter>/hooks/check-updates.sh"
#             }
#           ]
#         }
#       ]
#     }
#   }

TIMESTAMP_FILE="${HOME}/.claude/.skill-adapter-last-check"
TWELVE_HOURS=43200

# Throttle: skip if last check was less than 12 hours ago
if [ -f "$TIMESTAMP_FILE" ]; then
    LAST_CHECK=$(cat "$TIMESTAMP_FILE")
    NOW=$(date +%s)
    ELAPSED=$((NOW - LAST_CHECK))
    if [ "$ELAPSED" -lt "$TWELVE_HOURS" ]; then
        exit 0
    fi
fi

# Require gh CLI
if ! command -v gh &> /dev/null; then
    exit 0
fi

# Require gh authentication
if ! gh auth status &> /dev/null 2>&1; then
    exit 0
fi

# Collect search paths
SEARCH_PATHS=()
if [ -d ".claude/skills" ]; then
    SEARCH_PATHS+=(".claude/skills")
fi
if [ -d "${HOME}/.claude/skills" ]; then
    SEARCH_PATHS+=("${HOME}/.claude/skills")
fi

if [ ${#SEARCH_PATHS[@]} -eq 0 ]; then
    date +%s > "$TIMESTAMP_FILE"
    exit 0
fi

# Find all adapted skills and check for updates
UPDATES=""
CHECKED=0

for source_file in $(find "${SEARCH_PATHS[@]}" -path "*/.skill-adapter/source.json" -maxdepth 4 2>/dev/null); do
    # Parse source.json fields using python3 (available on macOS and most Linux)
    SKILL_NAME=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['skill_name'])" "$source_file" 2>/dev/null)
    REPO_URL=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['repository'])" "$source_file" 2>/dev/null)
    STORED_SHA=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['commit_sha'])" "$source_file" 2>/dev/null)
    BRANCH=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('branch','main'))" "$source_file" 2>/dev/null)

    if [ -z "$REPO_URL" ] || [ -z "$STORED_SHA" ]; then
        continue
    fi

    # Extract owner/repo from GitHub URL
    REPO_PATH=$(echo "$REPO_URL" | sed -E 's|https?://github\.com/||' | sed 's/\.git$//' | sed 's|/$||')

    if [ -z "$REPO_PATH" ]; then
        continue
    fi

    # Query GitHub for the latest commit on the tracked branch
    LATEST_SHA=$(gh api "repos/${REPO_PATH}/commits/${BRANCH}" --jq '.sha' 2>/dev/null)

    if [ -n "$LATEST_SHA" ] && [ "$LATEST_SHA" != "$STORED_SHA" ]; then
        SHORT_OLD="${STORED_SHA:0:7}"
        SHORT_NEW="${LATEST_SHA:0:7}"
        UPDATES="${UPDATES}
- ${SKILL_NAME}: ${SHORT_OLD} -> ${SHORT_NEW} (run /skill-adapter update ${SKILL_NAME})"
    fi

    CHECKED=$((CHECKED + 1))
done

# Update the throttle timestamp
date +%s > "$TIMESTAMP_FILE"

# Output for Claude to relay to the user
if [ -n "$UPDATES" ]; then
    echo "skill-adapter: Updates available for adapted skills:${UPDATES}"
fi
