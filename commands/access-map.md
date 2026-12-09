---
description: Map every point where production can be read — monitoring, logs, errors, servers, deploys, database, analytics, reports — into the Production access block, and the read path that reaches each.
allowed-tools: [Read, Write, Edit, Bash]
---

> **Execution constraints:** Run entirely in this conversation. Do NOT spawn subagents.

## Purpose

Fill in — or refresh — the **Production access** block of `.claude/PROJECT_AUDIT_FRAMEWORK.md`.

Every point the block maps is a question a session answers from production itself: what the logs
said at 14:02, whether the deploy finished, how many orders failed yesterday, which page lost its
traffic. Every point it leaves out is the same question answered through a person, from an excerpt.
That holds for an audit — 9.9 is scored against this block, and 7.9 and 9.8 can use its database —
and for the ordinary work of running the project.

**Reads through a declared path need no approval**, so the developer should grant as many as exist.
Say that plainly at the start: this command is the way to give that access, not a form to fill. What
a session may then do with each path is in `.claude/framework/INSTRUCTIONS.md` § *Production
access*; this command does not restate it.

**This command never turns on writes.** The block's first line, `Production writes:`, is set by
`bash .claude/framework/scripts/init-project.sh --production-writes`. Report the line as it is.

---

## Step 1 — Find the file, the block, and what is already granted

```bash
test -f .claude/PROJECT_AUDIT_FRAMEWORK.md && echo "---SPEC_EXISTS---" || echo "---SPEC_MISSING---"
grep -n '^## Production access' .claude/PROJECT_AUDIT_FRAMEWORK.md 2>/dev/null && echo "---BLOCK_EXISTS---" || echo "---BLOCK_MISSING---"
grep -n '^Production writes:' .claude/PROJECT_AUDIT_FRAMEWORK.md 2>/dev/null
cat .claude/settings.json 2>/dev/null
cat .mcp.json 2>/dev/null
```

**`SPEC_MISSING`:** stop, and tell the developer to run `bash .claude/framework/scripts/init-project.sh`
first — it scaffolds the file with this block in it.

**`BLOCK_EXISTS` with real rows:** this is a refresh. Say what the block claims, run Steps 2 to 4,
and present the difference — points that appeared, paths that no longer resolve. Do not re-ask what
the block already answers.

**Already granted elsewhere:** read the project's `CLAUDE.md`, the allow-list in
`.claude/settings.json` and the servers in `.mcp.json`. Anything they already open stays open: the
block you write records it, and never narrows it.

---

## Step 2 — Find the points the repository already names

Do not ask what the repository answers. Read it.

- **Deploy:** `.github/workflows/`, `.gitlab-ci.yml`, `deploy.php`, `Capfile`, `fly.toml`,
  `vercel.json`, `netlify.toml`, `Procfile`, Kubernetes manifests, Terraform, `docker-compose*.yml`
- **Servers and processes:** hosts and services named in deploy config, Supervisor or systemd units,
  the orchestrator the manifests target
- **Monitoring and errors:** SDKs in the dependency manifest (Sentry, Bugsnag, Datadog, New Relic,
  OpenTelemetry, Prometheus client), their config, any health endpoint
- **Database:** the driver and the connection variable's *name* in `.env.example` or config
- **Analytics and reports:** tags and SDKs (Google Analytics, Plausible, PostHog, Matomo, Mixpanel),
  BI tools named in the docs
- **Queues and jobs:** the queue driver, the scheduler, a jobs dashboard
- **Third parties that hold production state:** payments, email delivery, storage, CDN
- **Project commands:** `Makefile`, `package.json` scripts, `composer.json` scripts — any `prod-*`
  target

Never open `.env` or any file that holds a value rather than a name. A credential you come across is
a finding about where it is kept, not a path.

---

## Step 3 — Walk the points with the developer

Use the rows of the **Production access** example in
`.claude/framework/templates/PROJECT_AUDIT_FRAMEWORK.md` as the checklist, plus any point Step 2 found
that the example does not list. Present them in one table — what the repository suggests for each,
and what is still unknown — then ask only the unknowns, grouped, never one point per message.

For each point the project has, settle three things:

1. **Where it is** — the host, the dashboard, the account, the database
2. **The read path for a session** — in order of preference: an MCP server for the tool with a
   read-scoped token; the tool's CLI or API with a read-only token; a project command that wraps the
   read (`make prod-logs`); a database role that cannot write (`default_transaction_read_only`, a
   read replica). A personal admin login is not a read path: propose the scoped alternative
3. **Who creates it, and where the credential lives** — the operator's environment or a secrets
   manager, never the repository

Where a point exists but has no read path yet, give the developer the concrete steps to create one
for that tool, then record it as "none" until they have. A point the project does not have is
deleted from the table, not left empty.

---

## Step 4 — Check that each path resolves

One cheap read per path, and nothing else: `SELECT 1` on the database, the server list of an MCP
server, `make prod-health`, `gh run list --limit 1`. Announce each before running it. A path that
does not resolve is reported and written as declared-but-unreachable — it is the most useful line in
the block. Never write anything to prove a path works.

---

## Step 5 — Write the block and the allow-list

Write the block in the template's shape: `Production writes:` as its first line, unchanged; one row
per point; the credential variables by name; the agent path. Replace the bracketed template paragraph
entirely.

Then propose, as one diff for the developer to accept, the `permissions.allow` entries that let the
read paths run without a prompt — each project command, CLI read subcommand and read-only MCP tool,
as narrow as its pattern allows. Add, never remove: an entry already there stays. Add a mutating
command only while `Production writes: enabled`, and never one the block lists under *Never*.

---

## Step 6 — Report

- Each point: mapped and resolving, mapped and unreachable, or not mapped — and for the last, what a
  session cannot answer without it
- The `Production writes:` line as it stands, and how it changes if the developer wants it to
- Whether the **Database access for query analysis** block can now point at the database row
