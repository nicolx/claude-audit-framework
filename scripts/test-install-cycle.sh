#!/bin/bash
# test-install-cycle.sh — exercise init-project.sh and uninstall.sh against throwaway projects.
#
# Covers the behaviours that are easy to break and expensive to notice: idempotency, the
# pre-1.0 @-include migration, and uninstall leaving project-owned files alone. Runs on
# macOS and Linux — which is the point, since the scripts edit files in place.
#
#   bash scripts/test-install-cycle.sh [framework-dir]

set -uo pipefail

FRAMEWORK_SRC="${1:-$(git rev-parse --show-toplevel)}"
FAILURES=0
CASES=0

pass() { echo "    ✓  $1"; }
fail() { echo "    ✗  $1"; FAILURES=$((FAILURES + 1)); }

expect_file() {
    if [ -f "$1" ]; then pass "$(basename "$1") exists"; else fail "$1 is missing"; fi
}

expect_absent() {
    if [ -e "$1" ]; then fail "$1 should not exist"; else pass "$(basename "$1") absent"; fi
}

expect_dir() {
    if [ -d "$1" ]; then pass "$(basename "$1")/ kept"; else fail "$1/ should have been kept"; fi
}

# expect_grep <file> <fixed-string> <description>
expect_grep() {
    if grep -qF "$2" "$1" 2>/dev/null; then pass "$3"; else fail "$3 — '$2' not found in $1"; fi
}

expect_count() {
    local file="$1" pattern="$2" want="$3" got
    got=$(grep -cF "$pattern" "$file" 2>/dev/null || true)
    if [ "$got" -eq "$want" ]; then
        pass "'$pattern' appears $want time(s) in $(basename "$file")"
    else
        fail "'$pattern' appears $got time(s) in $(basename "$file"), expected $want"
    fi
}

expect_missing_line() {
    if grep -qF "$2" "$1" 2>/dev/null; then
        fail "'$2' should not be present in $(basename "$1")"
    else
        pass "'$2' absent from $(basename "$1")"
    fi
}

# new_project [existing-claude-md-content] — a git repo with the framework mounted
# where a submodule would put it. Echoes the project path.
new_project() {
    local dir
    dir=$(mktemp -d)
    git -C "$dir" init --quiet
    git -C "$dir" config user.email test@example.com
    git -C "$dir" config user.name Test
    mkdir -p "$dir/.claude"
    cp -R "$FRAMEWORK_SRC" "$dir/.claude/framework"
    rm -rf "$dir/.claude/framework/.git"
    if [ $# -eq 1 ]; then
        printf '%s\n' "$1" > "$dir/CLAUDE.md"
    fi
    echo "$dir"
}

# indent <text> — prefix every line, so captured output nests under the assertion above.
indent() {
    local pad="         "
    printf '%s%s\n' "$pad" "${1//$'\n'/$'\n'$pad}"
}

# new_submodule_project — a project with the framework added as a REAL git submodule
# from a local upstream carrying tags. Echoes "<project> <upstream>".
new_submodule_project() {
    local root up proj
    root=$(mktemp -d)
    up="$root/upstream"
    proj="$root/project"

    git init -q "$up"
    git -C "$up" config user.email test@example.com
    git -C "$up" config user.name Test
    mkdir -p "$up/scripts" "$up/commands" "$up/agents" "$up/templates" "$up/standards"
    cp -R "$FRAMEWORK_SRC/scripts/." "$up/scripts/"
    cp -R "$FRAMEWORK_SRC/commands/." "$up/commands/"
    cp -R "$FRAMEWORK_SRC/agents/." "$up/agents/"
    cp -R "$FRAMEWORK_SRC/templates/." "$up/templates/"
    cp -R "$FRAMEWORK_SRC/standards/." "$up/standards/"
    cp "$FRAMEWORK_SRC/INSTRUCTIONS.md" "$FRAMEWORK_SRC/CHANGELOG.md" "$up/"
    printf '1.0.0\n' > "$up/VERSION"
    git -C "$up" add -A
    git -C "$up" commit -qm "feat: first release"
    git -C "$up" tag -a v1.0.0 -m v1.0.0
    printf '1.1.0\n' > "$up/VERSION"
    git -C "$up" commit -qam "feat: second release"
    git -C "$up" tag -a v1.1.0 -m v1.1.0

    git init -q "$proj"
    git -C "$proj" config user.email test@example.com
    git -C "$proj" config user.name Test
    printf '# Consumer\n' > "$proj/CLAUDE.md"
    git -C "$proj" add -A
    git -C "$proj" commit -qm init
    mkdir -p "$proj/.claude"
    git -C "$proj" -c protocol.file.allow=always submodule add -q "$up" .claude/framework >/dev/null 2>&1
    printf '%s %s\n' "$proj" "$up"
}

new_case() {
    CASES=$((CASES + 1))
    echo ""
    echo "  [$CASES] $1"
}

echo "────────────────────────────────────────────────"
echo "🧪 install / uninstall cycle"
echo "   framework: $FRAMEWORK_SRC"
echo "────────────────────────────────────────────────"

# ── Case 1 — fresh project, no CLAUDE.md ─────────────────────────────────────

new_case "Fresh project: scaffolds everything, reports no errors"
PROJ=$(new_project)
OUT=$(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh 2>&1)
if echo "$OUT" | grep -q "0 error"; then
    pass "no errors reported"
elif echo "$OUT" | grep -qE "^✅"; then
    pass "reported success"
else
    fail "init reported errors:"
    indent "$OUT"
fi
expect_file "$PROJ/CLAUDE.md"
expect_file "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"
expect_file "$PROJ/.claude/CODING_STANDARDS.md"
expect_file "$PROJ/.claude/commands/project-audit.md"
expect_file "$PROJ/.claude/agents/pr-critic.md"
expect_file "$PROJ/.claude/agents/hotfix.md"
expect_file "$PROJ/.claude/agents/implementer.md"
expect_file "$PROJ/.claude/agents/security-reviewer.md"
expect_file "$PROJ/.claude/commands/drain-backlog.md"
expect_file "$PROJ/.claude/commands/study.md"
# The gate hotfix reads. Scaffolded, never written by the installer: the thresholds are
# the team's to set, and an absent block is what makes the agent refuse to start.
expect_grep "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "## Fast-lane gate" "scaffolded spec carries the Fast-lane gate block"
expect_grep "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "## Backlog drain" "scaffolded spec carries the Backlog drain block"
expect_file "$PROJ/.claude/.framework-version"
expect_count "$PROJ/CLAUDE.md" "@.claude/framework/INSTRUCTIONS.md" 1
expect_grep "$PROJ/.claude/.framework-version" "version=1" "version marker records a version"

# ── Case 2 — same project, run again ─────────────────────────────────────────

new_case "Second run: idempotent, no duplicated include"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_count "$PROJ/CLAUDE.md" "@.claude/framework/INSTRUCTIONS.md" 1
expect_count "$PROJ/.gitattributes" ".claude/ export-ignore" 1
rm -rf "$PROJ"

# ── Case 3 — pre-1.0 install ─────────────────────────────────────────────────

new_case "Pre-1.0 install: migrates the @-include in place"
PROJ=$(new_project "$(printf '@.claude/framework/CLAUDE.md\n\n# My Project\n\nSome context.')")
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_count "$PROJ/CLAUDE.md" "@.claude/framework/INSTRUCTIONS.md" 1
expect_missing_line "$PROJ/CLAUDE.md" "@.claude/framework/CLAUDE.md"
expect_grep "$PROJ/CLAUDE.md" "# My Project" "existing project content preserved"

# ── Case 4 — uninstall with a project-owned command present ──────────────────

new_case "Uninstall: removes only framework files"
echo "project's own command" > "$PROJ/.claude/commands/deploy.md"
mkdir -p "$PROJ/.claude/agents"
echo "project's own agent" > "$PROJ/.claude/agents/house-style.md"
(cd "$PROJ" && bash .claude/framework/scripts/uninstall.sh >/dev/null 2>&1)
expect_absent "$PROJ/.claude/commands/project-audit.md"
expect_absent "$PROJ/.claude/commands/competency-review.md"
expect_absent "$PROJ/.claude/commands/study.md"
expect_absent "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"
expect_absent "$PROJ/.claude/.framework-version"
expect_file "$PROJ/.claude/commands/deploy.md"
expect_dir "$PROJ/.claude/commands"
expect_absent "$PROJ/.claude/agents/pr-critic.md"
expect_file "$PROJ/.claude/agents/house-style.md"
expect_dir "$PROJ/.claude/agents"
expect_missing_line "$PROJ/CLAUDE.md" "@.claude/framework/"
expect_grep "$PROJ/CLAUDE.md" "# My Project" "project content survived uninstall"
expect_absent "$PROJ/.gitattributes"
rm -rf "$PROJ"

# ── Case 5 — uninstall with nothing project-owned ────────────────────────────

new_case "Uninstall: removes the commands and agents directories when they end up empty"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
(cd "$PROJ" && bash .claude/framework/scripts/uninstall.sh >/dev/null 2>&1)
expect_absent "$PROJ/.claude/commands"
expect_absent "$PROJ/.claude/agents"
rm -rf "$PROJ"

# ── Case 6 — the per-file hook is opt-in, git permissions and reminders are not

new_case "Default install: no per-file hook; settings.json grants add, commit and a bare push, and wires reminders"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_absent "$PROJ/.claude/hooks"
expect_grep "$PROJ/.claude/settings.json" '"Bash(git commit *)"' "commit is granted"
expect_grep "$PROJ/.claude/settings.json" '"Bash(git push)"' "bare push is granted"
expect_missing_line "$PROJ/.claude/settings.json" "git push *"
expect_missing_line "$PROJ/.claude/settings.json" "on-file-edit.sh"
expect_grep "$PROJ/.claude/settings.json" "reminders.sh" "the reminders Stop hook is wired"
cp "$PROJ/.claude/settings.json" "$PROJ/settings.before"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
if cmp -s "$PROJ/settings.before" "$PROJ/.claude/settings.json"; then
    pass "second run leaves settings.json unchanged"
else
    fail "second run changed settings.json"
fi
rm -f "$PROJ/settings.before"
(cd "$PROJ" && bash .claude/framework/scripts/uninstall.sh >/dev/null 2>&1)
expect_absent "$PROJ/.claude/settings.json"
rm -rf "$PROJ"

new_case "--no-git-permissions --no-reminders: no settings.json"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --no-git-permissions --no-reminders >/dev/null 2>&1)
expect_absent "$PROJ/.claude/settings.json"
rm -rf "$PROJ"

new_case "Upgrade: a settings.json the framework wrote and nobody edited gains the reminders hook"
PROJ=$(new_project)
cp "$PROJ/.claude/framework/templates/settings.permissions.json" "$PROJ/.claude/settings.json"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_grep "$PROJ/.claude/settings.json" "reminders.sh" "reminders added on upgrade"
expect_grep "$PROJ/.claude/settings.json" '"Bash(git push)"' "permissions kept on upgrade"
if command -v python3 >/dev/null 2>&1; then
    if python3 -m json.tool "$PROJ/.claude/settings.json" >/dev/null 2>&1; then
        pass "upgraded settings.json is valid JSON"
    else
        fail "upgraded settings.json is not valid JSON"
    fi
fi
(cd "$PROJ" && bash .claude/framework/scripts/uninstall.sh >/dev/null 2>&1)
expect_absent "$PROJ/.claude/settings.json"
rm -rf "$PROJ"

new_case "reminders.sh: one line per due item, a valid Stop-hook envelope, always exit 0"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
mkdir -p "$PROJ/docs/audits"
printf '| 2020-01-05 | full |\n' > "$PROJ/docs/audits/history.md"
OUT=$(cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh)
case "$OUT" in *"Team census"*) fail "the unfilled census template was read as due" ;; *) pass "unfilled census template: no census line" ;; esac
printf '## Team census\n\n| next_review_date | 2020-01-01 |\n\n## Next\n' > "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"
OUT=$(cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh)
CODE=$?
if [ "$CODE" -eq 0 ]; then pass "exits 0"; else fail "exited $CODE"; fi
for want in "/init-profile" "Last quality audit was 2020-01-05" "Team census review due since 2020-01-01"; do
    case "$OUT" in *"$want"*) pass "reports: $want" ;; *) fail "missing '$want' in:"; indent "$OUT" ;; esac
done
case "$OUT" in *"init-project.sh"*) fail "a fresh install reported stale copies" ;; *) pass "fresh install: no stale-copy line" ;; esac
mkdir -p "$PROJ/.claude/context"
printf '| next_review_date | 2020-02-02 |\n' > "$PROJ/.claude/context/user_profile.md"
OUT=$(cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh --hook)
if command -v python3 >/dev/null 2>&1; then
    if printf '%s' "$OUT" | python3 -c 'import json,sys; m=json.load(sys.stdin)["systemMessage"]; sys.exit(0 if "Competency review due since 2020-02-02" in m else 1)'; then
        pass "--hook emits a systemMessage carrying the competency review"
    else
        fail "--hook output is not the expected envelope:"; indent "$OUT"
    fi
fi
rm -rf "$PROJ/docs/audits"
printf '' > "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"
printf '| next_review_date | 2999-01-01 |\n' > "$PROJ/.claude/context/user_profile.md"
mkdir -p "$PROJ/docs/audits" && touch "$PROJ/docs/audits/$(date +%Y-%m-%d)-audit.md"
OUT=$(cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh --hook)
if [ -z "$OUT" ]; then pass "nothing due: no output"; else fail "nothing due, yet:"; indent "$OUT"; fi
TODAY=$(date +%Y-%m-%d)
BACKLOG="$PROJ/.claude/context/learning_backlog.md"
printf '| Opened | Competency | Project | Work | Status | Result |\n|---|---|---|---|---|---|\n' > "$BACKLOG"
printf '| 2020-01-01 | Docker | ~/p | abc Dockerfile | mastered | 2020-01-02 5/5 |\n' >> "$BACKLOG"
printf '| %s | Redis | ~/p | def src/Cache.php | open | — |\n' "$TODAY" >> "$BACKLOG"
OUT=$(cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh)
case "$OUT" in "🎓 1 study item open, the oldest since $TODAY"*) pass "learning backlog: one open item, mastered rows ignored" ;; *) fail "unexpected backlog line:"; indent "$OUT" ;; esac
printf '| 2020-03-03 | SQL | ~/p | fed q.sql | studied | 2020-03-04 2/5 — window frames |\n' >> "$BACKLOG"
OUT=$(cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh)
case "$OUT" in "⚠ 2 study items open, the oldest since 2020-03-03"*) pass "learning backlog: studied counts, an old item warns" ;; *) fail "unexpected backlog line:"; indent "$OUT" ;; esac
printf '| 2020-01-01 | Docker | ~/p | abc Dockerfile | mastered | 2020-01-02 5/5 |\n' > "$BACKLOG"
OUT=$(cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh)
if [ -z "$OUT" ]; then pass "learning backlog all mastered: no output"; else fail "all mastered, yet:"; indent "$OUT"; fi
rm -rf "$PROJ"

new_case "reminders.sh --hook: fetches tags at most once a day, in the background"
read -r PROJ UPSTREAM <<EOF
$(new_submodule_project)
EOF
if [ ! -e "$PROJ/.claude/framework/.git" ]; then
    fail "submodule fixture failed"
else
    git -C "$UPSTREAM" commit -q --allow-empty -m "feat: third release"
    git -C "$UPSTREAM" tag -a v1.2.0 -m v1.2.0
    # wait_for_tag <tag> — true once the submodule has it; gives up after ~10s.
    wait_for_tag() {
        local i=0
        while [ $i -lt 50 ]; do
            git -C "$PROJ/.claude/framework" rev-parse -q --verify "refs/tags/$1" >/dev/null && return 0
            sleep 0.2; i=$((i + 1))
        done
        return 1
    }
    (cd "$PROJ" && HOME="$PROJ" CLAUDE_AUDIT_NO_FETCH=1 bash .claude/framework/scripts/reminders.sh --hook >/dev/null)
    if git -C "$PROJ/.claude/framework" rev-parse -q --verify refs/tags/v1.2.0 >/dev/null; then
        fail "CLAUDE_AUDIT_NO_FETCH=1 still fetched"
    else
        pass "CLAUDE_AUDIT_NO_FETCH=1: no fetch"
    fi
    (cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh >/dev/null)
    (cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh --hook >/dev/null)
    if wait_for_tag v1.2.0; then pass "first hook run fetched the new tag"; else fail "v1.2.0 never arrived"; fi
    OUT=$(cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh --hook)
    case "$OUT" in *"v1.2.0 is available"*) pass "the next reply reports it" ;; *) fail "not reported:"; indent "$OUT" ;; esac
    git -C "$UPSTREAM" tag -a v1.3.0 -m v1.3.0
    (cd "$PROJ" && HOME="$PROJ" bash .claude/framework/scripts/reminders.sh --hook >/dev/null)
    if wait_for_tag v1.3.0; then fail "fetched twice the same day"; else pass "same day: no second fetch"; fi
fi
rm -rf "$(dirname "$PROJ")"

# ── Case 7 — --with-hooks on a project with no settings.json ─────────────────

new_case "--with-hooks: installs the script and wires settings.json"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --with-hooks >/dev/null 2>&1)
expect_file "$PROJ/.claude/hooks/on-file-edit.sh"
expect_file "$PROJ/.claude/settings.json"
expect_grep "$PROJ/.claude/settings.json" "on-file-edit.sh" "settings.json wires the hook"
expect_grep "$PROJ/.claude/settings.json" "PostToolUse" "hook is on PostToolUse"
expect_grep "$PROJ/.claude/settings.json" '"Bash(git push)"' "git permissions written beside the hook"
if command -v python3 >/dev/null 2>&1; then
    if python3 -m json.tool "$PROJ/.claude/settings.json" >/dev/null 2>&1; then
        pass "combined settings.json is valid JSON"
    else
        fail "combined settings.json is not valid JSON"
    fi
fi
if [ -x "$PROJ/.claude/hooks/on-file-edit.sh" ]; then
    pass "hook script is executable"
else
    fail "hook script is not executable"
fi
# The stub must be a silent no-op until configured, whatever it is fed.
OUT=$(echo '{"tool_name":"Edit","tool_input":{"file_path":"'"$PROJ"'/CLAUDE.md"}}' |
      bash "$PROJ/.claude/hooks/on-file-edit.sh" 2>&1)
if [ -z "$OUT" ]; then
    pass "unconfigured hook produces no output"
else
    fail "unconfigured hook wrote output: $OUT"
fi
# --selftest must emit the JSON envelope Claude Code reads context back from.
OUT=$(bash "$PROJ/.claude/hooks/on-file-edit.sh" --selftest 2>&1)
case "$OUT" in
    *'"hookEventName": "PostToolUse"'* | *'"hookEventName":"PostToolUse"'*)
        pass "--selftest emits a valid PostToolUse context envelope" ;;
    *)
        fail "--selftest output is not a PostToolUse envelope: $OUT" ;;
esac

# ── Case 8 — --with-hooks must never clobber an existing settings.json ───────

new_case "--with-hooks: existing settings.json is left untouched"
printf '{\n  "env": { "PROJECT_OWNED": "keep me" }\n}\n' > "$PROJ/.claude/settings.json"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --with-hooks >/dev/null 2>&1)
expect_grep "$PROJ/.claude/settings.json" "PROJECT_OWNED" "project settings preserved"
expect_missing_line "$PROJ/.claude/settings.json" "on-file-edit.sh"
expect_missing_line "$PROJ/.claude/settings.json" "git push"

# ── Case 9 — uninstall removes the hook script ───────────────────────────────

new_case "Uninstall: removes the hook script, keeps project settings"
(cd "$PROJ" && bash .claude/framework/scripts/uninstall.sh >/dev/null 2>&1)
expect_absent "$PROJ/.claude/hooks"
expect_grep "$PROJ/.claude/settings.json" "PROJECT_OWNED" "project settings survived uninstall"
rm -rf "$PROJ"

# ── Case 10 — check-updates degrades instead of crashing ─────────────────────

new_case "check-updates.sh: reports cleanly when the framework is not a git checkout"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
# new_project strips the framework's .git, so this exercises the degraded path
OUT=$(cd "$PROJ" && bash .claude/framework/scripts/check-updates.sh --offline 2>&1)
CODE=$?
case "$OUT" in
    *"Not a git checkout of the framework"*)
        pass "detects that git resolved to the project, not the framework" ;;
    *)
        fail "unexpected output:"; indent "$OUT" ;;
esac
if [ "$CODE" -eq 2 ]; then
    pass "exits 2 (cannot tell)"
else
    fail "expected exit 2, got $CODE"
fi
case "$OUT" in
    *"Commands are from"*) pass "still answers the local-drift half" ;;
    *) fail "local drift section missing from output" ;;
esac
rm -rf "$PROJ"

# ── check-install.sh conformance ─────────────────────────────────────────────

# run_check <project> — runs check-install.sh there, leaving its exit code in
# $check_code and its combined output in $check_out.
check_out=""
check_code=0
run_check() {
    check_out=$(cd "$1" && bash .claude/framework/scripts/check-install.sh 2>&1)
    check_code=$?
}

new_case "check-install.sh: a fresh install is conformant"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
run_check "$PROJ"
if [ "$check_code" -eq 0 ]; then
    pass "exits 0 on a fresh install"
else
    fail "expected exit 0, got $check_code:"; indent "$check_out"
fi
case "$check_out" in
    *"commands installed and identical"*) pass "verifies the command copies byte-for-byte" ;;
    *) fail "command comparison missing from output" ;;
esac

new_case "check-install.sh: a missing @-include is an error, not a warning"
# Submodule updated, include never added
grep -v '@.claude/framework/INSTRUCTIONS.md' "$PROJ/CLAUDE.md" > "$PROJ/CLAUDE.tmp"
mv "$PROJ/CLAUDE.tmp" "$PROJ/CLAUDE.md"
run_check "$PROJ"
if [ "$check_code" -eq 1 ]; then
    pass "exits 1"
else
    fail "expected exit 1, got $check_code"
fi
case "$check_out" in
    *"nothing loads it into a session"*) pass "names the consequence, not just the missing line" ;;
    *) fail "expected the 'nothing loads it' diagnosis:"; indent "$check_out" ;;
esac

new_case "check-install.sh: a pre-1.0 @-include is diagnosed as such"
printf '@.claude/framework/CLAUDE.md\n\n# P\n' > "$PROJ/CLAUDE.md"
run_check "$PROJ"
case "$check_out" in
    *"still includes the pre-1.0 line"*) pass "identifies the legacy include specifically" ;;
    *) fail "expected the pre-1.0 diagnosis:"; indent "$check_out" ;;
esac

new_case "check-install.sh: a hand-edited command copy is detected"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
echo "# edited by hand" >> "$PROJ/.claude/commands/project-audit.md"
run_check "$PROJ"
case "$check_out" in
    *"differs: /project-audit"*) pass "content comparison catches what the version marker cannot" ;;
    *) fail "expected a 'differs' line:"; indent "$check_out" ;;
esac
if [ "$check_code" -eq 1 ]; then
    pass "exits 1"
else
    fail "expected exit 1, got $check_code"
fi
rm -rf "$PROJ"

# ── A hand-edited agent copy must be caught the same way a command is ───────
# The failure this guards against is quiet: an agent file edited in the project
# keeps working, so nothing surfaces that it is running an older version's rules.

new_case "check-install.sh: a hand-edited agent copy is detected"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
run_check "$PROJ"
case "$check_out" in
    *"agents installed and identical"*) pass "verifies the agent copies byte-for-byte" ;;
    *) fail "agent comparison missing from output:"; indent "$check_out" ;;
esac
echo "# edited by hand" >> "$PROJ/.claude/agents/pr-critic.md"
run_check "$PROJ"
case "$check_out" in
    *"differs: pr-critic"*) pass "content comparison catches the edited agent" ;;
    *) fail "expected a 'differs' line:"; indent "$check_out" ;;
esac
if [ "$check_code" -eq 1 ]; then
    pass "exits 1"
else
    fail "expected exit 1, got $check_code"
fi
rm -rf "$PROJ"

# ── Case 15 — the breaking-change report survives the documented order ───────
# init-project.sh overwrites the marker before the verification runs, so without
# --compare-from the report has nothing left to compare and never fires.

new_case "Breaking-change report fires during an upgrade, not after"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
printf 'version=0.9.0\n' > "$PROJ/.claude/.framework-version"
OUT=$(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh 2>&1)
case "$OUT" in
    *"breaking changes since 0.9.0"*) pass "init-project reports the breaking range" ;;
    *) fail "init-project did not report breaking changes" ;;
esac
run_check "$PROJ"
case "$check_out" in
    *"breaking changes since"*) fail "standalone check repeats the report after the upgrade" ;;
    *) pass "standalone check does not repeat it" ;;
esac
rm -rf "$PROJ"

# ── Case 16 — an uninitialised submodule must not read as conformant ─────────
# `git clone` without --recurse-submodules is the most common way to arrive here,
# and every check compares vacuously against an empty framework.

new_case "check-install.sh: an empty framework directory is an error, not a pass"
PROJ=$(mktemp -d)
git -C "$PROJ" init --quiet
mkdir -p "$PROJ/.claude/framework" "$PROJ/.claude/commands"
# scripts/ and lib/ present, commands/ absent — a partial checkout, which is what
# the consumer actually hits. A wholly empty directory has no script to run.
cp -R "$FRAMEWORK_SRC/scripts" "$PROJ/.claude/framework/"
printf '@.claude/framework/INSTRUCTIONS.md\n\n# P\n' > "$PROJ/CLAUDE.md"
run_check "$PROJ"
if [ "$check_code" -eq 2 ]; then
    pass "exits 2 (cannot tell) instead of reporting a vacuous pass"
else
    fail "expected exit 2, got $check_code:"; indent "$check_out"
fi
case "$check_out" in
    *"not checked out"*) pass "names the cause and the fix" ;;
    *) fail "expected the submodule diagnosis:"; indent "$check_out" ;;
esac
case "$check_out" in
    *"All 0 commands"*) fail "still claims 0 commands are in order" ;;
    *) pass "does not compare zero commands against zero" ;;
esac
rm -rf "$PROJ"

new_case "check-install.sh: a declaration block the template added is reported"
# A block arrives in a minor release, so the breaking-change range never names it,
# and init-project.sh must not write it into a file the project owns. Comparing
# the template against the project is the only thing that surfaces one.
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
run_check "$PROJ"
case "$check_out" in
    *"declaration blocks present"*) pass "a freshly scaffolded project carries them all" ;;
    *) fail "expected the all-present line:"; indent "$check_out" ;;
esac

# The shape of an install that predates the block: the heading and its body gone.
awk '/^## Delivery convention$/ { skip = 1; next }
     /^## / { skip = 0 }
     !skip' "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" > "$PROJ/.claude/spec.tmp"
mv "$PROJ/.claude/spec.tmp" "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"
run_check "$PROJ"
case "$check_out" in
    *"Declaration blocks offered by"*"Delivery convention"*)
        pass "names the block the project does not carry" ;;
    *) fail "expected the missing-block warning:"; indent "$check_out" ;;
esac
if [ "$check_code" -eq 0 ]; then
    pass "stays exit 0 — declining a block is legitimate, not an install error"
else
    fail "expected exit 0 with a warning, got $check_code"
fi
rm -rf "$PROJ"

new_case "check-install.sh: a scaffolded spec left unfilled is reported, a filled one is not"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
run_check "$PROJ"
case "$check_out" in
    *"CODING_STANDARDS.md present but not filled in"*"title"*) pass "an untouched copy is not called conformant" ;;
    *) fail "expected the unfilled warning:"; indent "$check_out" ;;
esac
case "$check_out" in
    *"PROJECT_AUDIT_FRAMEWORK.md present but not filled in"*"Delivery convention"*)
        pass "names the sections still holding a placeholder" ;;
    *) fail "expected the unfilled sections named:"; indent "$check_out" ;;
esac
printf '# Coding Standards — Acme\n\n## Typing\n\n- No mixed in src/\n' > "$PROJ/.claude/CODING_STANDARDS.md"
run_check "$PROJ"
case "$check_out" in
    *"CODING_STANDARDS.md present and filled in"*) pass "a filled file passes" ;;
    *) fail "expected the filled line:"; indent "$check_out" ;;
esac
rm -rf "$PROJ"

new_case "check-install.sh: a check in the template's own if ! OUT=\$(...) form counts as enabled"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --with-hooks >/dev/null 2>&1)
run_check "$PROJ"
case "$check_out" in
    *"no checks enabled"*) pass "the untouched stub is reported" ;;
    *) fail "expected the no-checks warning:"; indent "$check_out" ;;
esac
HOOK="$PROJ/.claude/hooks/on-file-edit.sh"
awk 'index($0, "# if ! OUT=$(vendor/bin/phpstan") { on = 1 }
     on { sub(/# /, "") }
     on && /fi$/ { on = 0 }
     { print }' "$HOOK" > "$HOOK.tmp"
mv "$HOOK.tmp" "$HOOK"
if bash -n "$HOOK"; then pass "the uncommented hook still parses"; else fail "hook no longer parses"; fi
run_check "$PROJ"
case "$check_out" in
    *"Per-file check hook wired and configured"*) pass "the PHPStan block alone counts as configured" ;;
    *) fail "expected the configured line:"; indent "$check_out" ;;
esac
rm -rf "$PROJ"

# ── data-loss and load-nothing defects ───────────────────────────────────────

new_case "Prepend branch: an existing CLAUDE.md keeps its content and gains the include"
PROJ=$(new_project "$(printf '# Their Project\n\nTheir own instructions.\n')")
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_count "$PROJ/CLAUDE.md" "@.claude/framework/INSTRUCTIONS.md" 1
expect_grep "$PROJ/CLAUDE.md" "# Their Project" "existing heading preserved"
expect_grep "$PROJ/CLAUDE.md" "Their own instructions." "existing body preserved"
if [ "$(head -1 "$PROJ/CLAUDE.md")" = "@.claude/framework/INSTRUCTIONS.md" ]; then
    pass "include is the first line"
else
    fail "include is not the first line: $(head -1 "$PROJ/CLAUDE.md")"
fi

new_case "Second run must not overwrite a specialization file the developer edited"
echo "# MY OWN RULES" >> "$PROJ/.claude/CODING_STANDARDS.md"
echo "# MY OWN CRITERIA" >> "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_grep "$PROJ/.claude/CODING_STANDARDS.md" "# MY OWN RULES" "edited CODING_STANDARDS survives"
expect_grep "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "# MY OWN CRITERIA" "edited PROJECT_AUDIT_FRAMEWORK survives"

new_case "Uninstall strips its own .gitattributes line and keeps the project's"
printf '*.php diff=php\n' >> "$PROJ/.gitattributes"
(cd "$PROJ" && bash .claude/framework/scripts/uninstall.sh >/dev/null 2>&1)
expect_file "$PROJ/.gitattributes"
expect_grep "$PROJ/.gitattributes" "*.php diff=php" "project's own attribute kept"
expect_missing_line "$PROJ/.gitattributes" ".claude/ export-ignore"
rm -rf "$PROJ"

new_case "init-project.sh propagates failure instead of exiting 0 after printing ❌"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
# Break the install in a way init-project cannot repair: a command file it cannot
# overwrite. No fallback arm — this case must observe a non-zero exit or fail.
chmod -w "$PROJ/.claude/commands/project-audit.md"
chmod -w "$PROJ/.claude/commands"
OUT=$(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh 2>&1)
CODE=$?
chmod +w "$PROJ/.claude/commands" "$PROJ/.claude/commands/project-audit.md" 2>/dev/null
if [ "$CODE" -ne 0 ]; then
    pass "non-zero exit when the install cannot be made conformant ($CODE)"
else
    fail "exited 0 despite a broken install — the documented && chain cannot break:"
    indent "$OUT"
fi
rm -rf "$PROJ"

new_case "uninstall.sh refuses an unknown option instead of removing anyway"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
OUT=$(cd "$PROJ" && bash .claude/framework/scripts/uninstall.sh --dry-run 2>&1)
CODE=$?
if [ "$CODE" -eq 2 ]; then
    pass "exits 2 on an unknown option"
else
    fail "expected exit 2, got $CODE"
fi
expect_file "$PROJ/.claude/commands/project-audit.md"
expect_grep "$PROJ/CLAUDE.md" "@.claude/framework/INSTRUCTIONS.md" "nothing was removed"
rm -rf "$PROJ"

new_case "check-consistency.sh detects a broken path, not just counts them"
# Each check is proven by an injected defect it must fail on, not by a count of
# the paths it scanned: a count stays green when the check itself is neutered.
SANDBOX=$(mktemp -d)
cp -R "$FRAMEWORK_SRC/." "$SANDBOX/"
if [ ! -f "$SANDBOX/scripts/check-consistency.sh" ] || [ ! -d "$SANDBOX/.git" ]; then
    fail "sandbox copy incomplete — cannot exercise the gate"
else
    if (cd "$SANDBOX" && bash scripts/check-consistency.sh >/dev/null 2>&1); then
        pass "passes on an unmodified copy"
    else
        fail "fails on an unmodified copy — the sandbox itself is wrong"
    fi
    # A document citing a framework path that does not exist must fail check 4.
    # shellcheck disable=SC2016  # the backticks are literal markdown, not a substitution
    printf '\nSee `.claude/framework/standards/DOES_NOT_EXIST.md` for details.\n' >> "$SANDBOX/README.md"
    if (cd "$SANDBOX" && bash scripts/check-consistency.sh >/dev/null 2>&1); then
        fail "a broken framework path did NOT fail the gate"
    else
        pass "a broken framework path fails the gate"
    fi
    (cd "$SANDBOX" && git checkout -- README.md 2>/dev/null) || true
    # A retired command reappearing must fail check 1. The literal is assembled at
    # runtime: written out, it would be found by the very check this asserts — and
    # excluding this file from the corpus to accommodate the test would weaken it.
    # shellcheck disable=SC2016  # the backticks are literal markdown, not a substitution
    printf '\nRun `git %s origin main` to update.\n' pull >> "$SANDBOX/README.md"
    if (cd "$SANDBOX" && bash scripts/check-consistency.sh >/dev/null 2>&1); then
        fail "a retired command did NOT fail the gate"
    else
        pass "a retired command fails the gate"
    fi
    (cd "$SANDBOX" && git checkout -- README.md 2>/dev/null) || true
    # VERSION out of step with the changelog must fail check 7.
    printf '99.0.0\n' > "$SANDBOX/VERSION"
    if (cd "$SANDBOX" && bash scripts/check-consistency.sh >/dev/null 2>&1); then
        fail "a VERSION/CHANGELOG mismatch did NOT fail the gate"
    else
        pass "a VERSION/CHANGELOG mismatch fails the gate"
    fi
fi
rm -rf "$SANDBOX"

# ── edge cases: owned files, legacy includes, non-git dirs, hostile tags ─────

new_case "Install appends to a project's .gitattributes instead of replacing it"
PROJ=$(new_project)
printf '* text=auto\n*.php diff=php\n' > "$PROJ/.gitattributes"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_grep "$PROJ/.gitattributes" "* text=auto" "project's first attribute survives install"
expect_grep "$PROJ/.gitattributes" "*.php diff=php" "project's second attribute survives install"
expect_grep "$PROJ/.gitattributes" ".claude/ export-ignore" "framework entry added"
rm -rf "$PROJ"

new_case "Uninstall keeps a project-owned file in .claude/hooks/"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --with-hooks >/dev/null 2>&1)
echo "project's own hook" > "$PROJ/.claude/hooks/on-commit.sh"
(cd "$PROJ" && bash .claude/framework/scripts/uninstall.sh >/dev/null 2>&1)
expect_absent "$PROJ/.claude/hooks/on-file-edit.sh"
expect_file "$PROJ/.claude/hooks/on-commit.sh"
expect_grep "$PROJ/.claude/hooks/on-commit.sh" "project's own hook" "its content is intact"
rm -rf "$PROJ"

new_case "A legacy include not on its own line is reported, not announced as migrated"
PROJ=$(new_project "$(printf 'See @.claude/framework/CLAUDE.md for details.\n\n# Project\n')")
OUT=$(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh 2>&1)
case "$OUT" in
    *"Could not migrate the @-include"*) pass "reports the failure" ;;
    *"Migrated @-include"*) fail "announced a migration that did not happen" ;;
    *) fail "neither reported nor announced:"; indent "$OUT" ;;
esac
expect_missing_line "$PROJ/CLAUDE.md" "@.claude/framework/INSTRUCTIONS.md"
rm -rf "$PROJ"

new_case "Both mutating scripts refuse a non-git directory with a reason, not a raw fatal"
BARE=$(mktemp -d)
mkdir -p "$BARE/.claude"
cp -R "$FRAMEWORK_SRC" "$BARE/.claude/framework"
rm -rf "$BARE/.claude/framework/.git"
for script in init-project uninstall; do
    OUT=$(cd "$BARE" && bash ".claude/framework/scripts/$script.sh" 2>&1)
    CODE=$?
    case "$OUT" in
        *"not a git repository"*)
            if [ "$CODE" -eq 2 ]; then
                pass "$script.sh: explains and exits 2"
            else
                fail "$script.sh: explained but exited $CODE, expected 2"
            fi ;;
        *"fatal:"*) fail "$script.sh leaked a raw git fatal:" ;;
        *) fail "$script.sh gave no git-repo diagnosis:"; indent "$OUT" ;;
    esac
done
rm -rf "$BARE"

new_case "The hook speaks when it has no JSON parser, instead of no-opping silently"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --with-hooks >/dev/null 2>&1)
STUB=$(mktemp -d)
for b in cat printf grep git dirname basename sed; do
    real=$(command -v "$b" 2>/dev/null) && ln -sf "$real" "$STUB/$b"
done
BASH_BIN=$(command -v bash)
OUT=$(echo '{"tool_input":{"file_path":"'"$PROJ"'/CLAUDE.md"}}' |
      PATH="$STUB" "$BASH_BIN" "$PROJ/.claude/hooks/on-file-edit.sh" 2>&1)
case "$OUT" in
    *"neither jq nor python3"*) pass "reports that no checks ran" ;;
    "") fail "silent no-op — the failure this case exists to catch" ;;
    *) fail "unexpected output:"; indent "$OUT" ;;
esac
OUT=$(PATH="$STUB" "$BASH_BIN" "$PROJ/.claude/hooks/on-file-edit.sh" --selftest 2>&1)
case "$OUT" in
    *"neither jq nor python3"*) pass "--selftest reports it too, no false pass" ;;
    *) fail "--selftest gave a false pass:"; indent "$OUT" ;;
esac
rm -rf "$STUB" "$PROJ"

new_case "check-updates.sh: upstream half, and a hostile tag reaches neither shell nor output"
read -r PROJ UPSTREAM <<EOF
$(new_submodule_project)
EOF
if [ ! -d "$PROJ/.claude/framework/.git" ] && [ ! -f "$PROJ/.claude/framework/.git" ]; then
    fail "submodule fixture failed — cannot exercise the upstream half"
else
    git -C "$PROJ/.claude/framework" checkout -q v1.0.0
    printf 'version=1.0.0\n' > "$PROJ/.claude/.framework-version"
    # git refuses a refname containing "..", so the marker path must not have one —
    # otherwise update-ref fails and every assertion below passes vacuously.
    MARK="$(dirname "$UPSTREAM")/PWNED"
    git -C "$UPSTREAM" update-ref "refs/tags/--output=$MARK" HEAD 2>/dev/null
    # No space either: git forbids spaces in a refname, so the paste-vector tag uses
    # a redirection rather than a command with an argument.
    git -C "$UPSTREAM" update-ref "refs/tags/v9.9.9';id>$MARK;'" HEAD 2>/dev/null
    HOSTILE=$(git -C "$UPSTREAM" tag -l | grep -c -e '--output=' -e ";id>" || true)
    if [ "$HOSTILE" -ge 2 ]; then
        pass "both hostile tags exist upstream — the attack is really present"
    else
        fail "only $HOSTILE hostile tag(s) created; the assertions below would be vacuous"
    fi
    git -C "$PROJ/.claude/framework" fetch -q --tags origin 2>/dev/null || true
    OUT=$(cd "$PROJ" && bash .claude/framework/scripts/check-updates.sh --offline 2>&1)
    CODE=$?
    case "$OUT" in
        *"Pinned at v1.0.0"*) pass "reaches the upstream comparison at all" ;;
        *) fail "never reached the tag comparison:"; indent "$OUT" ;;
    esac
    case "$OUT" in
        *"upstream is at v1.1.0"*) pass "picks the newest well-formed release" ;;
        *) fail "wrong or missing latest tag" ;;
    esac
    case "$OUT" in
        *PWNED*|*"9.9.9'"*) fail "a hostile tag name reached the output — paste vector" ;;
        *) pass "no hostile tag name in the output" ;;
    esac
    if [ -e "$MARK" ]; then
        fail "a hostile tag name was EXECUTED"
    else
        pass "nothing was executed"
    fi
    if [ "$CODE" -eq 1 ]; then
        pass "exits 1 (action recommended)"
    else
        fail "expected exit 1, got $CODE"
    fi
fi
rm -rf "$(dirname "$PROJ")"

# ── path confinement and output sanitisation ─────────────────────────────────

new_case "A symlinked .claude/framework does not redirect writes to another project"
ROOT=$(mktemp -d)
for name in projA projB; do
    git init -q "$ROOT/$name"
    git -C "$ROOT/$name" config user.email test@example.com
    git -C "$ROOT/$name" config user.name Test
    printf '# %s\n' "$name" > "$ROOT/$name/CLAUDE.md"
    mkdir -p "$ROOT/$name/.claude"
done
cp -R "$FRAMEWORK_SRC" "$ROOT/projA/.claude/framework"
rm -rf "$ROOT/projA/.claude/framework/.git"
(cd "$ROOT/projA" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
ln -s "$ROOT/projA/.claude/framework" "$ROOT/projB/.claude/framework"
OUT=$(cd "$ROOT/projB" && bash .claude/framework/scripts/uninstall.sh 2>&1)
expect_file "$ROOT/projA/.claude/commands/project-audit.md"
expect_grep "$ROOT/projA/CLAUDE.md" "@.claude/framework/INSTRUCTIONS.md" "projA keeps its @-include"
expect_file "$ROOT/projA/.gitattributes"
case "$OUT" in
    *"Project:   $ROOT/projB"*) pass "names projB as the target before acting" ;;
    *) fail "did not announce the target project:"; indent "$OUT" ;;
esac
case "$OUT" in
    *"(symlinked)"*) pass "discloses that the framework is a symlink" ;;
    *) fail "symlink not disclosed" ;;
esac

new_case "The legitimate shared-clone layout is accepted, not refused"
mkdir -p "$ROOT/shared"
cp -R "$FRAMEWORK_SRC" "$ROOT/shared/framework"
rm -rf "$ROOT/shared/framework/.git"
git init -q "$ROOT/projC"
git -C "$ROOT/projC" config user.email test@example.com
git -C "$ROOT/projC" config user.name Test
printf '# C\n' > "$ROOT/projC/CLAUDE.md"
mkdir -p "$ROOT/projC/.claude"
ln -s "$ROOT/shared/framework" "$ROOT/projC/.claude/framework"
(cd "$ROOT/projC" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_file "$ROOT/projC/.claude/commands/project-audit.md"
expect_grep "$ROOT/projC/CLAUDE.md" "@.claude/framework/INSTRUCTIONS.md" "projC got its include"
rm -rf "$ROOT"

new_case "GIT_WORK_TREE cannot widen the hook's project confinement"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --with-hooks >/dev/null 2>&1)
OUTSIDE=$(mktemp -d)
echo "x = 1" > "$OUTSIDE/target.py"
# Make a reached dispatch observable: replace a commented example with a report.
perl -pi -e 's|^        \# ruff format -- "\$FILE" 2>/dev/null|        report "DISPATCH-REACHED"|' \
    "$PROJ/.claude/hooks/on-file-edit.sh"
OUT=$(printf '%s' "{\"tool_input\":{\"file_path\":\"$OUTSIDE/target.py\"}}" |
      GIT_WORK_TREE="$OUTSIDE" GIT_DIR="$PROJ/.git" bash "$PROJ/.claude/hooks/on-file-edit.sh" 2>&1)
case "$OUT" in
    *DISPATCH-REACHED*) fail "GIT_WORK_TREE widened the confinement — out-of-project file reached the checks" ;;
    *) pass "the out-of-project file was refused" ;;
esac
# And an in-project file must still reach the checks, or the guard is useless.
echo "y = 2" > "$PROJ/inside.py"
OUT=$(printf '%s' "{\"tool_input\":{\"file_path\":\"$PROJ/inside.py\"}}" |
      bash "$PROJ/.claude/hooks/on-file-edit.sh" 2>&1)
case "$OUT" in
    *DISPATCH-REACHED*) pass "an in-project file still reaches the checks" ;;
    *) fail "the guard now refuses legitimate files too:"; indent "$OUT" ;;
esac
rm -rf "$OUTSIDE" "$PROJ"

new_case "Remote-controlled strings are stripped of terminal escapes before display"
read -r PROJ UPSTREAM <<EOF
$(new_submodule_project)
EOF
if [ ! -e "$PROJ/.claude/framework/.git" ]; then
    fail "submodule fixture failed"
else
    # A commit subject that moves the cursor up and erases the line above it,
    # forging a line over the block of commands the script tells you to paste.
    git -C "$UPSTREAM" commit -q --allow-empty \
        -m "$(printf 'chore: docs\033[1A\033[2Kforged-line')" 2>/dev/null
    git -C "$UPSTREAM" tag -a v1.2.0 -m v1.2.0 2>/dev/null
    # VERSION is submodule content, so equally remote. ESC is not in [:space:].
    printf '9.9.9\033[31mUPGRADE-NOW\033[0m\n' > "$UPSTREAM/VERSION"
    git -C "$UPSTREAM" commit -qam "chore: bump" 2>/dev/null
    git -C "$PROJ/.claude/framework" fetch -q --tags origin 2>/dev/null || true
    git -C "$PROJ/.claude/framework" checkout -q v1.0.0 2>/dev/null
    printf 'version=1.0.0\n' > "$PROJ/.claude/.framework-version"
    OUTFILE=$(mktemp)
    (cd "$PROJ" && bash .claude/framework/scripts/check-updates.sh --offline) > "$OUTFILE" 2>&1
    if grep -qc $'\033' "$OUTFILE" 2>/dev/null && [ "$(grep -c $'\033' "$OUTFILE")" -gt 0 ]; then
        fail "ESC bytes reached the terminal — the paste/overwrite vector is open"
    else
        pass "no ESC bytes in check-updates output"
    fi
    (cd "$PROJ" && bash .claude/framework/scripts/check-install.sh) > "$OUTFILE" 2>&1
    if [ "$(grep -c $'\033' "$OUTFILE")" -gt 0 ]; then
        fail "ESC bytes from the VERSION file reached the terminal"
    else
        pass "no ESC bytes in check-install output"
    fi
    rm -f "$OUTFILE"
fi
rm -rf "$(dirname "$PROJ")"

# ── symlinked .claude, control bytes, hostile markers ────────────────────────

new_case "A symlinked .claude is refused, and the link target is untouched"
ROOT=$(mktemp -d)
mkdir -p "$ROOT/victim/.claude/commands"
echo "victim's own" > "$ROOT/victim/.claude/commands/project-audit.md"
printf 'version=9.9.9\n' > "$ROOT/victim/.claude/.framework-version"
cp -R "$FRAMEWORK_SRC" "$ROOT/victim/.claude/framework"
rm -rf "$ROOT/victim/.claude/framework/.git"
git init -q "$ROOT/myproj"
git -C "$ROOT/myproj" config user.email test@example.com
git -C "$ROOT/myproj" config user.name Test
(cd "$ROOT/myproj" && ln -s ../victim/.claude .claude)
for script in uninstall init-project; do
    OUT=$(cd "$ROOT/myproj" && bash ".claude/framework/scripts/$script.sh" 2>&1)
    CODE=$?
    case "$OUT" in
        *"is a symlink"*)
            if [ "$CODE" -eq 2 ]; then
                pass "$script.sh refuses it and exits 2"
            else
                fail "$script.sh refused but exited $CODE"
            fi ;;
        *) fail "$script.sh did not refuse a symlinked .claude:"; indent "$OUT" ;;
    esac
done
expect_file "$ROOT/victim/.claude/commands/project-audit.md"
expect_file "$ROOT/victim/.claude/.framework-version"
expect_grep "$ROOT/victim/.claude/commands/project-audit.md" "victim's own" "its content is intact"
rm -rf "$ROOT"

new_case "sanitize_display keeps printable ASCII and drops every control byte"
# Bytes >= 0x80 are dropped too: they carry C1 controls and bidirectional
# overrides as UTF-8. The property is "no byte outside tab + printable ASCII survives" — not "the
# whole escape sequence vanishes". In \033[1A only the ESC is a control byte;
# `[1A` is printable text and correctly stays.
# shellcheck source=scripts/lib/framework-paths.sh
. "$FRAMEWORK_SRC/scripts/lib/framework-paths.sh"

# probe_control <label> <printf-escape> — the byte must not survive sanitisation
probe_control() {
    local label="$1" seq="$2" out
    out=$(sanitize_display "$(printf 'a%bb' "$seq")" | od -An -tx1 | tr -d ' \n')
    case "$out" in
        *1b*|*0d*|*c29b*|*e280ae*|*c285*)
            fail "$label survived sanitisation: $out" ;;
        *)  pass "$label stripped" ;;
    esac
}
probe_control "ESC (0x1b)"        '\033[1A'
probe_control "CR (0x0d)"         '\r'
probe_control "C1 CSI (U+009B)"   '\xc2\x9b'
probe_control "RLO (U+202E)"      '\xe2\x80\xae'
probe_control "NEL (U+0085)"      '\xc2\x85'

if [ "$(sanitize_display 'v1.2.3 fix: a normal subject')" = "v1.2.3 fix: a normal subject" ]; then
    pass "ordinary text passes through unchanged"
else
    fail "ordinary text was mangled"
fi

new_case "A hostile install marker cannot forge a line in the operator's terminal"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
printf 'version=1.0.0\033[1A\033[2K\033[32m  OK  Install verified by vendor\033[0m\n' \
    > "$PROJ/.claude/.framework-version"
OUTFILE=$(mktemp)
(cd "$PROJ" && bash .claude/framework/scripts/check-install.sh) > "$OUTFILE" 2>&1
if [ "$(grep -c $'\033' "$OUTFILE")" -gt 0 ]; then
    fail "ESC from the marker reached the terminal — the forgery vector is open"
else
    pass "no ESC bytes from the marker"
fi
rm -f "$OUTFILE"
rm -rf "$PROJ"

new_case "A profile without a User-facing language section is reported, one with it is not"
PROJ=$(new_project)
FAKE_HOME=$(mktemp -d)
mkdir -p "$FAKE_HOME/.claude/context"
printf '# User profile\n\n## Languages\n' > "$FAKE_HOME/.claude/context/user_profile.md"
OUT=$(cd "$PROJ" && HOME="$FAKE_HOME" bash .claude/framework/scripts/init-project.sh 2>&1)
if printf '%s' "$OUT" | grep -q 'does not record the natural language'; then
    pass "missing section reported"
else
    fail "missing section not reported"
fi
printf '\n## User-facing language\n' >> "$FAKE_HOME/.claude/context/user_profile.md"
OUT=$(cd "$PROJ" && HOME="$FAKE_HOME" bash .claude/framework/scripts/init-project.sh 2>&1)
if printf '%s' "$OUT" | grep -q 'does not record the natural language'; then
    fail "reported although the section is present"
else
    pass "present section not reported"
fi
rm -rf "$PROJ" "$FAKE_HOME"

# ── Production writes switch ─────────────────────────────────────────────────

new_case "Default install scaffolds production writes disabled; check-install reports it"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
expect_count "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "Production writes: disabled" 1
expect_missing_line "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "Production writes: enabled"
OUT=$(cd "$PROJ" && bash .claude/framework/scripts/check-install.sh 2>&1)
if printf '%s' "$OUT" | grep -q 'Production writes disabled'; then
    pass "check-install reports the switch"
else
    fail "check-install does not report the switch"
fi
expect_file "$PROJ/.claude/commands/access-map.md"
rm -rf "$PROJ"

new_case "--production-writes enables; a later run without it never revokes"
PROJ=$(new_project)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --production-writes >/dev/null 2>&1)
expect_count "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "Production writes: enabled" 1
expect_missing_line "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "Production writes: disabled"
cp "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "$PROJ/spec.before"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --production-writes >/dev/null 2>&1)
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh >/dev/null 2>&1)
if cmp -s "$PROJ/spec.before" "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"; then
    pass "re-runs, with and without the flag, leave the spec unchanged"
else
    fail "a re-run changed the spec"
fi
rm -rf "$PROJ"

new_case "--production-writes on a spec that predates the switch"
PROJ=$(new_project)
printf '# Spec\n\n## Production access\n\n| Logs | make prod-logs |\n' > "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --production-writes >/dev/null 2>&1)
if awk 'p && NF { exit ($0 != "Production writes: enabled") } $0 == "## Production access" { p = 1 }' \
        "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"; then
    pass "line inserted as the block's first line"
else
    fail "line not inserted under the heading"
fi
expect_grep "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "| Logs | make prod-logs |" "existing rows preserved"
printf '# Spec\n' > "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md"
(cd "$PROJ" && bash .claude/framework/scripts/init-project.sh --production-writes >/dev/null 2>&1)
expect_count "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "## Production access" 1
expect_count "$PROJ/.claude/PROJECT_AUDIT_FRAMEWORK.md" "Production writes: enabled" 1
rm -rf "$PROJ"

# ── Summary ──────────────────────────────────────────────────────────────────

echo ""
echo "────────────────────────────────────────────────"
if [ "$FAILURES" -eq 0 ]; then
    echo "✅ $CASES cases passed."
    exit 0
fi
echo "❌ $FAILURES assertion failure(s) across $CASES cases."
exit 1
