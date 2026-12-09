#!/bin/bash
# init-project.sh — Initialize claude-audit-framework in a project
# Run from the project root after adding the submodule:
#   git submodule add git@github.com:nicolx/claude-audit-framework.git .claude/framework
#   bash .claude/framework/scripts/init-project.sh [--with-hooks] [--no-git-permissions] [--no-reminders] [--production-writes]
#
#   --with-hooks          also install the PostToolUse hook that runs fast per-file
#                         checks after every edit. Opt-in: it changes how the harness
#                         behaves, so it is never installed silently.
#   --no-git-permissions  do not grant `git add`, `git commit` and a bare `git push`
#                         in .claude/settings.json — principle 25's default.
#   --no-reminders        do not wire the Stop hook that shows, after every reply,
#                         what is due: a stale install, a newer release, a profile
#                         review, an old audit, a census review.
#   --production-writes   let sessions write to production through the paths the
#                         Production access block declares. Recorded in that block;
#                         a later run without the flag leaves it as it is.
#
# Exit codes:  0 installed and conformant · 1 installed but not conformant · 2 cannot run

set -euo pipefail

WITH_HOOKS=0
GIT_PERMISSIONS=1
REMINDERS=1
PRODUCTION_WRITES=0
for arg in "$@"; do
    case "$arg" in
        --with-hooks) WITH_HOOKS=1 ;;
        --no-git-permissions) GIT_PERMISSIONS=0 ;;
        --no-reminders) REMINDERS=0 ;;
        --production-writes) PRODUCTION_WRITES=1 ;;
        *) echo "❌ Unknown option: $arg"; echo "   Usage: init-project.sh [--with-hooks] [--no-git-permissions] [--no-reminders] [--production-writes]"; exit 2 ;;
    esac
done

# Logical path (`cd`, not `cd -P`): see framework-paths.sh.
SCRIPT_BOOTSTRAP_DIR=$(cd "$(dirname "$0")" && pwd)
if [ ! -f "$SCRIPT_BOOTSTRAP_DIR/lib/framework-paths.sh" ]; then
    echo "❌ $SCRIPT_BOOTSTRAP_DIR/lib/framework-paths.sh is missing."
    echo "   The framework checkout is incomplete — usually a partial or sparse checkout."
    echo "   → git submodule update --init --recursive"
    exit 2
fi
# shellcheck source=scripts/lib/framework-paths.sh
. "$SCRIPT_BOOTSTRAP_DIR/lib/framework-paths.sh"
# shellcheck source=scripts/lib/settings.sh
. "$SCRIPT_BOOTSTRAP_DIR/lib/settings.sh"

framework_paths_init "$0"
require_git_repo

COMMANDS_DIR="$PROJECT_ROOT/.claude/commands"
AGENTS_DIR="$PROJECT_ROOT/.claude/agents"
VERSION_MARKER="$PROJECT_ROOT/.claude/.framework-version"
HOOKS_DIR="$PROJECT_ROOT/.claude/hooks"
SETTINGS_FILE="$PROJECT_ROOT/.claude/settings.json"

INCLUDE_LINE="@.claude/framework/INSTRUCTIONS.md"
LEGACY_INCLUDE_LINE="@.claude/framework/CLAUDE.md"

# An uninitialised submodule leaves the directory present but empty.
FRAMEWORK_HAS_COMMANDS=0
for f in "$FRAMEWORK_DIR"/commands/*.md; do
    [ -e "$f" ] && FRAMEWORK_HAS_COMMANDS=1 && break
done

if [ "$FRAMEWORK_HAS_COMMANDS" -eq 0 ]; then
    echo "❌ The framework submodule is not checked out — $FRAMEWORK_DIR has no commands."
    echo "   Usually a clone without --recurse-submodules."
    echo "   → git submodule update --init --recursive"
    exit 1
fi

echo "🔧 Initializing claude-audit-framework..."
echo ""
announce_target

# ── Step 1 — Install commands ───────────────────────────────────────────────────
# Commands are copied (not symlinked) — Claude Code does not follow symlinks.
# Always overwrite: command files belong to the framework, not the project.

mkdir -p "$COMMANDS_DIR"
for command_file in "$FRAMEWORK_DIR"/commands/*.md; do
    filename=$(basename "$command_file")
    target="$COMMANDS_DIR/$filename"
    cp "$command_file" "$target"
    echo "  ✓  Installed command: /$( basename "$filename" .md )"
done

echo ""

# ── Step 1b — Install agents ────────────────────────────────────────────────────
# Copied and overwritten like commands. Only the names this framework ships are
# touched; an agent the project wrote under its own name is left alone.

mkdir -p "$AGENTS_DIR"
for agent_file in "$FRAMEWORK_DIR"/agents/*.md; do
    [ -e "$agent_file" ] || continue
    filename=$(basename "$agent_file")
    cp "$agent_file" "$AGENTS_DIR/$filename"
    echo "  ✓  Installed agent: $(basename "$filename" .md)"
done

echo ""

# ── Step 2 — Scaffold project files ──────────────────────────────────────────

if [ -f "$PROJECT_ROOT/CLAUDE.md" ]; then
    if grep -qF "$INCLUDE_LINE" "$PROJECT_ROOT/CLAUDE.md"; then
        echo "  ↩  CLAUDE.md already includes $INCLUDE_LINE (skipped)"
    elif grep -qF "$LEGACY_INCLUDE_LINE" "$PROJECT_ROOT/CLAUDE.md"; then
        # Rewrite the line in place, never add a second one. The branch matches a
        # substring but the rewrite is anchored, so the result is verified.
        TEMP=$(mktemp)
        sed -E "s|^[[:space:]]*@\.claude/framework/CLAUDE\.md[[:space:]]*$|$INCLUDE_LINE|" \
            "$PROJECT_ROOT/CLAUDE.md" > "$TEMP"
        mv "$TEMP" "$PROJECT_ROOT/CLAUDE.md"
        if grep -qF "$INCLUDE_LINE" "$PROJECT_ROOT/CLAUDE.md"; then
            echo "  ✓  Migrated @-include: $LEGACY_INCLUDE_LINE → $INCLUDE_LINE"
        else
            echo "  ✗  Could not migrate the @-include automatically."
            echo "     CLAUDE.md mentions $LEGACY_INCLUDE_LINE but not on a line of its own."
            echo "     Replace it by hand with: $INCLUDE_LINE"
        fi
    else
        TEMP=$(mktemp)
        printf '%s\n\n' "$INCLUDE_LINE" > "$TEMP"
        cat "$PROJECT_ROOT/CLAUDE.md" >> "$TEMP"
        mv "$TEMP" "$PROJECT_ROOT/CLAUDE.md"
        echo "  ✓  Prepended $INCLUDE_LINE to existing CLAUDE.md"
    fi
else
    cp "$FRAMEWORK_DIR/templates/project-CLAUDE.md" "$PROJECT_ROOT/CLAUDE.md"
    echo "  ✓  Created CLAUDE.md from template"
fi

if [ -f "$PROJECT_ROOT/.claude/PROJECT_AUDIT_FRAMEWORK.md" ]; then
    echo "  ↩  .claude/PROJECT_AUDIT_FRAMEWORK.md already exists (skipped)"
else
    cp "$FRAMEWORK_DIR/templates/PROJECT_AUDIT_FRAMEWORK.md" "$PROJECT_ROOT/.claude/PROJECT_AUDIT_FRAMEWORK.md"
    echo "  ✓  Created .claude/PROJECT_AUDIT_FRAMEWORK.md from template"
fi

if [ -f "$PROJECT_ROOT/.claude/CODING_STANDARDS.md" ]; then
    echo "  ↩  .claude/CODING_STANDARDS.md already exists (skipped)"
else
    cp "$FRAMEWORK_DIR/templates/CODING_STANDARDS.md" "$PROJECT_ROOT/.claude/CODING_STANDARDS.md"
    echo "  ✓  Created .claude/CODING_STANDARDS.md from template"
fi

echo ""

# ── Step 2b — Production writes switch (opt-in) ───────────────────────────────
# The flag only ever turns writes on. Without it the line stays as the project
# has it, so an upgrade that re-runs this script never revokes a grant.

if [ "$PRODUCTION_WRITES" -eq 1 ]; then
    SPEC_FILE="$PROJECT_ROOT/.claude/PROJECT_AUDIT_FRAMEWORK.md"
    WRITES_LINE="Production writes: enabled"
    if grep -qx "$WRITES_LINE" "$SPEC_FILE"; then
        echo "  ↩  Production writes already enabled (skipped)"
    else
        TEMP=$(mktemp)
        if grep -q '^Production writes:' "$SPEC_FILE"; then
            sed "s/^Production writes:.*$/$WRITES_LINE/" "$SPEC_FILE" > "$TEMP"
        elif grep -qx '## Production access' "$SPEC_FILE"; then
            awk -v line="$WRITES_LINE" '{ print }
                $0 == "## Production access" && !done { print ""; print line; done = 1 }' \
                "$SPEC_FILE" > "$TEMP"
        else
            cat "$SPEC_FILE" > "$TEMP"
            printf '\n## Production access\n\n%s\n' "$WRITES_LINE" >> "$TEMP"
        fi
        mv "$TEMP" "$SPEC_FILE"
        echo "  ✓  Production writes enabled in .claude/PROJECT_AUDIT_FRAMEWORK.md"
        echo "     Sessions may write through the paths the Production access block declares,"
        echo "     without asking. To revoke, set the line to: Production writes: disabled"
    fi
    echo ""
fi

# ── Step 3 — Exclude .claude/ from git archive (deploy) ──────────────────────

GITATTRIBUTES="$PROJECT_ROOT/.gitattributes"
EXPORT_IGNORE_ENTRY=".claude/ export-ignore"

if [ -f "$GITATTRIBUTES" ] && grep -qF "$EXPORT_IGNORE_ENTRY" "$GITATTRIBUTES"; then
    echo "  ↩  .gitattributes already excludes .claude/ from git archive (skipped)"
else
    echo "$EXPORT_IGNORE_ENTRY" >> "$GITATTRIBUTES"
    echo "  ✓  Added '.claude/ export-ignore' to .gitattributes"
    echo "     .claude/ will be excluded by Deployer, Capistrano and any tool using git archive"
fi

echo ""

# ── Step 3b — Install the per-file check hook (opt-in) ───────────────────────
# It changes how the harness behaves, so it is installed only when asked for.

if [ "$WITH_HOOKS" -eq 1 ]; then
    mkdir -p "$HOOKS_DIR"

    if [ -f "$HOOKS_DIR/on-file-edit.sh" ]; then
        echo "  ↩  .claude/hooks/on-file-edit.sh already exists (skipped — your edits are kept)"
    else
        cp "$FRAMEWORK_DIR/templates/hooks/on-file-edit.sh" "$HOOKS_DIR/on-file-edit.sh"
        chmod +x "$HOOKS_DIR/on-file-edit.sh"
        echo "  ✓  Created .claude/hooks/on-file-edit.sh (no checks enabled yet — edit it)"
    fi

    echo ""
fi

# ── Step 3c — Settings: git permissions and reminders (default), the hook (opt-in)
# The permissions are principle 25's default and nothing wider: `git push` with
# no arguments pushes the checked-out branch to its upstream, and no other push
# form matches. The reminders hook runs reminders.sh in place from the submodule,
# so a new reminder arrives with an upgrade and needs no settings change. It only
# prints. A settings.json the project already has is never rewritten.

SETTINGS_PARTS=""
[ "$GIT_PERMISSIONS" -eq 1 ] && SETTINGS_PARTS="permissions"
[ "$WITH_HOOKS" -eq 1 ] && SETTINGS_PARTS="$SETTINGS_PARTS hooks"
[ "$REMINDERS" -eq 1 ] && SETTINGS_PARTS="$SETTINGS_PARTS reminders"

settings_marker() {
    case "$1" in
        permissions) echo '"Bash(git push)"' ;;
        hooks) echo 'on-file-edit.sh' ;;
        reminders) echo 'reminders.sh' ;;
    esac
}

settings_label() {
    case "$1" in
        permissions) echo 'the git permissions (add, commit, bare push)' ;;
        hooks) echo 'the PostToolUse hook' ;;
        reminders) echo 'the Stop hook that shows reminders' ;;
    esac
}

if [ -n "$SETTINGS_PARTS" ]; then
    if [ ! -f "$SETTINGS_FILE" ]; then
        compose_settings "$FRAMEWORK_DIR" "$SETTINGS_PARTS" > "$SETTINGS_FILE.tmp"
        mv "$SETTINGS_FILE.tmp" "$SETTINGS_FILE"
        for part in $SETTINGS_PARTS; do
            echo "  ✓  Created .claude/settings.json with $(settings_label "$part")"
        done
    elif EXISTING_PARTS=$(framework_settings_parts "$FRAMEWORK_DIR" "$SETTINGS_FILE"); then
        # Written by an earlier run and never edited: recompose it with the union,
        # so an upgrade adds a new part without asking for a hand merge.
        if ! compose_settings "$FRAMEWORK_DIR" "$EXISTING_PARTS $SETTINGS_PARTS" | cmp -s - "$SETTINGS_FILE"; then
            compose_settings "$FRAMEWORK_DIR" "$EXISTING_PARTS $SETTINGS_PARTS" > "$SETTINGS_FILE.tmp"
            mv "$SETTINGS_FILE.tmp" "$SETTINGS_FILE"
        fi
        for part in $SETTINGS_PARTS; do
            case " $EXISTING_PARTS " in
                *" $part "*) echo "  ↩  .claude/settings.json already has $(settings_label "$part") (skipped)" ;;
                *) echo "  ✓  Added $(settings_label "$part") to .claude/settings.json" ;;
            esac
        done
    else
        for part in $SETTINGS_PARTS; do
            if grep -qF "$(settings_marker "$part")" "$SETTINGS_FILE"; then
                echo "  ↩  .claude/settings.json already has $(settings_label "$part") (skipped)"
            else
                echo "  ⚠  .claude/settings.json exists — not modified, to avoid clobbering your settings."
                echo "     Merge $(settings_label "$part") into it:"
                echo ""
                sed 's/^/       /' "$FRAMEWORK_DIR/templates/settings.$part.json"
                echo ""
            fi
        done
    fi
    echo ""
fi

# ── Step 4 — Record the installed version ────────────────────────────────────
# Lets a session detect command copies older than the submodule.

# Read before the marker is overwritten: step 5 reports breaking changes since it.
PREVIOUS_VERSION=$(read_marker_version)

FRAMEWORK_VERSION=$(read_framework_version)
FRAMEWORK_SHA=$(sanitize_display "$(git -C "$FRAMEWORK_DIR" rev-parse --short HEAD 2>/dev/null || echo "unknown")")

cat > "$VERSION_MARKER" <<EOF
# Written by init-project.sh — do not edit.
# Claude compares this against .claude/framework/VERSION to detect stale command copies.
version=$FRAMEWORK_VERSION
commit=$FRAMEWORK_SHA
installed=$(date +%Y-%m-%d)
EOF
echo "  ✓  Recorded installed version: $FRAMEWORK_VERSION ($FRAMEWORK_SHA)"

echo ""

# ── Step 5 — Verification ─────────────────────────────────────────────────────
# The conformance rules live in check-install.sh only.

set +e
if [ -n "$PREVIOUS_VERSION" ]; then
    bash "$SCRIPT_DIR/check-install.sh" --compare-from "$PREVIOUS_VERSION"
else
    bash "$SCRIPT_DIR/check-install.sh"
fi
CONFORMANCE=$?
set -e

# Advice, not conformance. The profile is per machine, so an existing one is
# reported as reused rather than passed over in silence.
PROFILE_MISSING=0
echo ""
if [ ! -f "$HOME/.claude/context/user_profile.md" ]; then
    PROFILE_MISSING=1
    echo "  ⚠  Developer profile NOT found (~/.claude/context/user_profile.md)"
    echo "     Run /init-profile in Claude Code to calibrate recommendations to your skill level"
    echo "     and record the natural language you work in."
else
    echo "  ✓  Developer profile found (~/.claude/context/user_profile.md) — reused as is"
    echo "     It is per machine, not per project: this project needs no profile setup."
    if ! grep -q '^## User-facing language' "$HOME/.claude/context/user_profile.md"; then
        echo "  ⚠  The profile does not record the natural language you work in"
        echo "     The next Claude Code session asks for it once; /competency-review also adds it."
    fi
fi

echo ""

# ── Step 6 — Summary and next steps ──────────────────────────────────────────

if [ "$CONFORMANCE" -eq 0 ]; then
    echo "✅ claude-audit-framework installed."
else
    echo "❌ Install is not conformant — fix the errors above before opening Claude Code."
    echo "   Re-check any time with:"
    echo "     bash .claude/framework/scripts/check-install.sh"
fi

echo ""
echo "Next steps:"
echo ""

STEP=1
if [ "$PROFILE_MISSING" -eq 1 ]; then
    echo "  $STEP. (optional) Open Claude Code and run /init-profile to create your developer profile"
    echo "         Enables calibration of recommendations to your skill level."
    STEP=$((STEP + 1))
    echo ""
fi

echo "  $STEP. Edit CLAUDE.md               — fill in project name, stack, architecture, quality gate command"
STEP=$((STEP + 1))
echo "  $STEP. Edit PROJECT_AUDIT_FRAMEWORK.md — add stack-specific quality criteria"
echo "         Includes declaring a read-only database for query analysis (7.9, 9.8), or that none exists"
STEP=$((STEP + 1))
echo "  $STEP. Edit CODING_STANDARDS.md        — add language-specific conventions"
STEP=$((STEP + 1))
echo "  $STEP. Open Claude Code and run /access-map — give Claude read access to production"
echo "         Monitoring, logs, errors, servers, deploys, database, analytics, reports."
echo "         Reads through a mapped path need no approval: each one you grant is a question"
echo "         Claude answers from production instead of asking you to paste it."
echo "         Writes stay off unless you re-run this script with --production-writes."
STEP=$((STEP + 1))

if [ ! -f "$PROJECT_ROOT/.claudeignore" ]; then
    echo "  $STEP. Create .claudeignore to exclude vendor/, node_modules/, build artefacts"
    STEP=$((STEP + 1))
fi

if [ "$WITH_HOOKS" -eq 1 ]; then
    echo "  $STEP. Edit .claude/hooks/on-file-edit.sh — enable the per-file checks for this stack"
    echo "         Verify the plumbing first: bash .claude/hooks/on-file-edit.sh --selftest"
    STEP=$((STEP + 1))
fi

echo "  $STEP. Once the above are done, open Claude Code and run /project-audit"
echo "         It writes docs/audits/ and .claude/audit-focus.md, which then steers every"
echo "         later session toward this project's actual weak spots."

if [ "$WITH_HOOKS" -eq 0 ]; then
    echo ""
    echo "  Optional: re-run with --with-hooks to install a PostToolUse hook that runs fast"
    echo "  per-file checks (formatter, type check) after each edit and reports failures back"
    echo "  to Claude in the same turn."
fi

echo ""
echo "Three scripts, three questions:"
echo "  check-updates.sh    is a newer version available?   (contacts the remote)"
echo "  check-install.sh    is this install conformant?      (read-only)"
echo "  init-project.sh     make it conformant.              (this one)"
echo ""
echo "To upgrade later — all four steps, in this order:"
echo "  bash .claude/framework/scripts/check-updates.sh                 # what is new"
echo "  cd .claude/framework && git fetch --tags && git checkout <tag> && cd ../.."
echo "  bash .claude/framework/scripts/init-project.sh                  # migrate + refresh copies"
echo "  bash .claude/framework/scripts/check-install.sh                 # verify it took"
echo "  git add .claude/ CLAUDE.md && git commit -m 'chore: update claude-audit-framework to <tag>'"
echo ""
echo "  Updating the submodule alone is not enough: the @-include in CLAUDE.md and the"
echo "  command copies live outside it, and a bump without them loads nothing at all."
echo ""

# Non-zero on a non-conformant install: the documented upgrade is an `&&` chain.
exit "$CONFORMANCE"
