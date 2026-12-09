#!/bin/bash
# reminders.sh — what is due in this project's framework install, in one line each.
#
# Implements the session-start conditions of INSTRUCTIONS.md — stale command copies,
# a newer framework tag, the developer profile and its competency review, open
# items in the learning backlog, audit freshness, the team census review — as a mechanical check, so they are visible
# without relying on a session to remember them.
#
#   bash .claude/framework/scripts/reminders.sh           one line per reminder
#   bash .claude/framework/scripts/reminders.sh --hook    a Stop-hook systemMessage
#
# Runs after every reply when wired as a Stop hook, so it stays cheap. Nothing
# due → no output. It never writes to the project. With --hook, and at most once a
# day, it starts a background `git fetch --tags` in the framework submodule so a new
# release can be seen at all; the result shows from the next reply on. Set
# CLAUDE_AUDIT_NO_FETCH=1 (e.g. in settings.json "env") to keep it fully offline.
# Without --hook it is always offline.
#
# Exit code is always 0. A Stop hook exiting 2 would stop Claude from finishing
# its turn, so no failure here may ever surface as an exit code.

set -u

HOOK=0
[ "${1:-}" = "--hook" ] && HOOK=1

SCRIPT_DIR=$(cd "$(dirname "$0")" 2>/dev/null && pwd) || exit 0
FRAMEWORK_DIR=$(dirname "$SCRIPT_DIR")
# Only a consumer install has anything to remind about; the framework's own
# checkout, or a copy in an unexpected place, says nothing.
[ "$(basename "$FRAMEWORK_DIR")" = "framework" ] || exit 0
[ "$(basename "$(dirname "$FRAMEWORK_DIR")")" = ".claude" ] || exit 0
PROJECT_ROOT=$(cd "$FRAMEWORK_DIR/../.." 2>/dev/null && pwd) || exit 0
[ -f "$SCRIPT_DIR/lib/framework-paths.sh" ] || exit 0
# shellcheck source=scripts/lib/framework-paths.sh
. "$SCRIPT_DIR/lib/framework-paths.sh"

PROFILE="$HOME/.claude/context/user_profile.md"
BACKLOG="$HOME/.claude/context/learning_backlog.md"
SPEC="$PROJECT_ROOT/.claude/PROJECT_AUDIT_FRAMEWORK.md"
AUDITS="$PROJECT_ROOT/docs/audits"
TODAY=$(date +%Y-%m-%d)

LINES=""
add() { LINES="$LINES${LINES:+
}$1"; }

# first_date <text> — the first YYYY-MM-DD in the text, or nothing.
first_date() {
    printf '%s\n' "$1" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1
}

# months_ago <n> — the date n months before today, on BSD or GNU date; nothing if neither.
months_ago() {
    date -v-"$1"m +%Y-%m-%d 2>/dev/null || date -d "$1 months ago" +%Y-%m-%d 2>/dev/null
}

# ── Command copies vs the pinned submodule ───────────────────────────────────

PINNED=$(read_framework_version)
INSTALLED=$(read_marker_version)
if [ -z "$INSTALLED" ]; then
    add "⚠ Framework installed without a version marker — run \`bash .claude/framework/scripts/init-project.sh\`."
elif [ "$INSTALLED" != "$PINNED" ]; then
    add "⚠ Framework commands are from $INSTALLED, the submodule is at $PINNED — run \`bash .claude/framework/scripts/init-project.sh\` to refresh them."
fi

# ── A newer release among the tags already fetched ───────────────────────────
# Read from local refs, like INSTRUCTIONS.md § Upstream drift; the daily fetch
# below is what keeps them current. check-updates.sh is the deliberate version.
# `git -C` walks up to a parent repository, so the toplevel must be the framework.

FW_TOP=$(git -C "$FRAMEWORK_DIR" rev-parse --show-toplevel 2>/dev/null || true)
FW_PHYS=$(cd -P "$FRAMEWORK_DIR" 2>/dev/null && pwd -P)
FW_IS_REPO=0
[ -n "$FW_TOP" ] && [ "$(cd -P "$FW_TOP" 2>/dev/null && pwd -P)" = "$FW_PHYS" ] && FW_IS_REPO=1
if [ "$FW_IS_REPO" -eq 1 ]; then
    NEWEST=$(git -C "$FRAMEWORK_DIR" tag -l 'v*' 2>/dev/null | sort -V | tail -1)
    if is_release_tag "$NEWEST" && [ "$NEWEST" != "v$PINNED" ] &&
       [ "$(printf '%s\n%s\n' "v$PINNED" "$NEWEST" | sort -V | tail -1)" = "$NEWEST" ]; then
        add "ℹ Framework $NEWEST is available, this project pins $PINNED — run \`bash .claude/framework/scripts/check-updates.sh\` to see what changed."
    fi
fi

# ── Daily tag fetch, hook mode only ──────────────────────────────────────────
# The stamp lives in the submodule's git directory, outside any working tree, and
# is touched before the fetch, so a failing remote is retried tomorrow rather than
# after every reply. Detached with every stream closed: the hook returns at once.
# Nothing may prompt — no terminal, ssh in batch mode unless the developer set
# their own ssh command — and a stalled https transfer gives up.

if [ "$HOOK" -eq 1 ] && [ "$FW_IS_REPO" -eq 1 ] && [ -z "${CLAUDE_AUDIT_NO_FETCH:-}" ]; then
    FW_GITDIR=$(git -C "$FRAMEWORK_DIR" rev-parse --absolute-git-dir 2>/dev/null || true)
    STAMP="$FW_GITDIR/reminders-last-fetch"
    if [ -n "$FW_GITDIR" ] && [ -z "$(find "$STAMP" -mtime -1 2>/dev/null)" ] &&
       touch "$STAMP" 2>/dev/null; then
        (
            export GIT_TERMINAL_PROMPT=0 GIT_HTTP_LOW_SPEED_LIMIT=1000 GIT_HTTP_LOW_SPEED_TIME=20
            if [ -z "${GIT_SSH_COMMAND:-}" ] &&
               [ -z "$(git -C "$FRAMEWORK_DIR" config core.sshCommand 2>/dev/null)" ]; then
                export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"
            fi
            git -C "$FRAMEWORK_DIR" fetch --quiet --tags --no-recurse-submodules origin
        ) </dev/null >/dev/null 2>&1 &
    fi
fi

# ── Developer profile and its competency review ──────────────────────────────

if [ ! -f "$PROFILE" ]; then
    add "💡 No developer profile — run \`/init-profile\` to calibrate proposals to your skill level."
else
    REVIEW=$(first_date "$(grep -m1 'next_review_date' "$PROFILE" 2>/dev/null)")
    if [ -z "$REVIEW" ]; then
        add "📋 Competency review due — the profile has no next_review_date. Run \`/competency-review\`."
    elif [ ! "$TODAY" \< "$REVIEW" ]; then
        add "📋 Competency review due since $REVIEW — run \`/competency-review\`."
    fi
fi

# ── Learning backlog ─────────────────────────────────────────────────────────
# Rows whose Status column (the fifth) is open or studied, in the format
# commands/study.md defines. Past two weeks the oldest raises the line to a warning.

if [ -f "$BACKLOG" ]; then
    PENDING=$(awk -F'|' '$2 ~ /^[[:space:]]*[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][[:space:]]*$/ {
                  st=$6; gsub(/[[:space:]]/, "", st); d=$2; gsub(/[[:space:]]/, "", d)
                  if (st == "open" || st == "studied") print d
              }' "$BACKLOG" 2>/dev/null | sort)
    if [ -n "$PENDING" ]; then
        COUNT=$(printf '%s\n' "$PENDING" | wc -l | tr -d ' ')
        OLDEST=$(printf '%s\n' "$PENDING" | head -1)
        ITEMS="items"; [ "$COUNT" -eq 1 ] && ITEMS="item"
        MARK="🎓"
        STALE=$(date -v-14d +%Y-%m-%d 2>/dev/null || date -d "14 days ago" +%Y-%m-%d 2>/dev/null)
        [ -n "$STALE" ] && [ "$OLDEST" \< "$STALE" ] && MARK="⚠"
        add "$MARK $COUNT study $ITEMS open, the oldest since $OLDEST — run \`/study\`."
    fi
fi

# ── Audit freshness ──────────────────────────────────────────────────────────
# The newest date among the dated reports and the history rows: an audit kept as
# a history row alone still counts.

if [ ! -d "$AUDITS" ]; then
    add "📋 No quality audit yet — run \`/project-audit\` to get a baseline."
else
    LAST=$( { find "$AUDITS" -maxdepth 1 -name '[0-9]*-audit*.md' -print 2>/dev/null |
                  sed 's|.*/||' | cut -c1-10
              sed -E 's/^\|[[:space:]]*//' "$AUDITS/history.md" 2>/dev/null | cut -c1-10
            } | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' | sort | tail -1)
    CUTOFF=$(months_ago 3)
    if [ -z "$LAST" ]; then
        add "📋 No quality audit recorded in docs/audits/ — run \`/project-audit\`."
    elif [ -n "$CUTOFF" ] && [ "$LAST" \< "$CUTOFF" ]; then
        add "📋 Last quality audit was $LAST, over three months ago — run \`/project-audit\`."
    fi
fi

# ── Team census review ───────────────────────────────────────────────────────
# Only a declared census can fall due; a project without one is not asked for it.
# A section still opening with the template's [bracketed] paragraph is unfilled,
# and the dates in its examples are not this project's.

if [ -f "$SPEC" ]; then
    CENSUS=$(awk '/^## Team census/{on=1; next} /^## /{on=0} on' "$SPEC" 2>/dev/null)
    case "$(printf '%s\n' "$CENSUS" | grep -m1 .)" in \[*) CENSUS="" ;; esac
    CENSUS_DUE=$(first_date "$(printf '%s\n' "$CENSUS" | grep -m1 'next_review_date')")
    if [ -n "$CENSUS_DUE" ] && [ ! "$TODAY" \< "$CENSUS_DUE" ]; then
        add "📋 Team census review due since $CENSUS_DUE — run \`/team-census\`."
    fi
fi

[ -n "$LINES" ] || exit 0

if [ "$HOOK" -eq 0 ]; then
    printf '%s\n' "$LINES"
    exit 0
fi

# JSON string: escape backslash and quote, join lines with \n. The text is the
# script's own plus dates and versions already reduced to safe characters.
ESCAPED=$(printf '%s\n' "$LINES" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | awk 'NR>1{printf "\\n"} {printf "%s", $0}')
printf '{"systemMessage": "%s"}\n' "$ESCAPED"
exit 0
