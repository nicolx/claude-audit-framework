# Quality specializations — [Project Name]

> Extends `.claude/framework/standards/PROJECT_AUDIT_FRAMEWORK.md`. Apply the global standard in full;
> the entries below add project-specific context where needed.
>
> Only include categories that need grounding for this stack. If a category applies without
> modification, omit it. A healthy project file is 30–80 lines.

---

## Category 0 — Product Strategy & Delivery Documentation

[Optional but the most useful entry in this file: name where the product documentation lives and the
exact status vocabulary in use, so 0.2, 0.4 and 0.5 are scored against this project's convention
rather than the standard's example.
Example:

| Field | Value |
|---|---|
| Documentation home | `docs/` — `docs/product/` specs, `docs/adr/` decisions, `docs/design/` mockups |
| Spec format | `docs/product/NNN-slug.md`, YAML frontmatter |
| Status vocabulary | `todo`, `in-progress`, `implemented`, `superseded`, `abandoned` |
| Per-requirement status | `- [ ]` / `- [x]` under `## Acceptance criteria` |
| Outstanding work | `grep -rl 'status: todo' docs/product/` |
| Spec threshold | anything beyond a bugfix or a one-file change |

]

## Category 1 — OOP & Design Patterns

[Optional: list the building blocks in use and their expected roles in this project.
Example: Entity, Value Object, Repository, Domain Event, Application Service — what they are, where they live.]

## Category 3 — Domain-Driven Design

[Optional: describe the layer structure and any tooling that enforces it.
Example: Domain ← Application ← Infrastructure ← Http, enforced by deptrac.]

## Category 4 — Testing

[Optional: list the test kinds in use and how they map to Cat 4 subcriteria.
Example:

```text
| Kind        | I/O  | Logging    | Network | Tag               | Runs in CI |
|-------------|------|------------|---------|-------------------|------------|
| Unit        | None | None       | None    | (default)         | Always     |
| Functional  | None | NullLogger | None    | (default)         | Always     |
| Integration | Real | Real       | Real    | @group integration| Excluded   |
```

]

## Database access for query analysis

[Required by precondition 4. Subcriteria 7.9 and 9.8 cannot be answered from configuration, so
declare how to reach a database with representative volume — or state that none is available and
accept that both are capped at 8.

The grant must be **read-only**. Query analysis itself reads schema and statistics —
`information_schema`, index inventory, `EXPLAIN`, row counts, the engine's own statement statistics
— so a grant limited to those is enough for the audit. A production read replica has the most
representative volume of all; if the **Production access** block already maps one, point at that
row instead of declaring a second path.

Example:

| Field | Value |
|---|---|
| Command | `make db-analyse` (wraps `psql "$AUDIT_DB_URL"`) |
| Environment | staging, restored nightly from an anonymised production dump |
| Volume | representative — ~2M rows in `orders`, ~400k in `invoices` |
| Grant | `audit_ro`: `USAGE` on schema, `SELECT` on `information_schema` and `pg_catalog`, `pg_read_all_stats` |
| Credentials | `AUDIT_DB_URL` in the developer's environment; never in the repo |
| Out of bounds | `EXPLAIN ANALYZE` on anything but a plain `SELECT`, any statement that writes |

If no such database exists: "Not available — 7.9 and 9.8 are scored from configuration only."]

## Category 7 — Tooling & Quality Standards

[Specify the quality gate command and what it runs.
Example:
Quality gate command: `composer qa` — runs in sequence:

1. `vendor/bin/phpstan analyse` — level 6
2. `vendor/bin/php-cs-fixer check` — PSR-12
3. `vendor/bin/deptrac analyse` — layer boundaries
4. `vendor/bin/phpunit` — unit + functional suites
]

## Category 8 — Application Security

[Optional: list security concerns that must be handled manually because no framework handles them automatically.
Example: security headers, CSRF, input sanitisation — implemented in custom Router/middleware.]

## Security verification

[Declares what 8.7 is scored against. The ASVS version must be one the framework ships under
`.claude/framework/standards/asvs/`. Choose the level from the data the product holds and what its
users expect — L1 for anything with users, L2 for personal, financial or account data, L3 where the
highest assurance must be demonstrated — and list every chapter the application does not expose,
with the reason.

Example:

| Field | Value |
|---|---|
| ASVS version | 5.0.0 |
| Target level | L2 — the product stores customers' addresses and order history |
| Out of scope | V10 OAuth and OIDC — no delegated login; V17 WebRTC — no real-time media |
| Exceptions | `v5.0.0-11.2.3` — accepted until the key-management migration, ADR-0014 |
| Last reviewed | 2026-10-18 |

If there is none: 8.7 is scored against L1 in every exposed chapter, and capped at 6.]

## Production access

Production writes: disabled

[Maps every point where the running system can be read, and the path that reaches each — `/access-map`
writes this block. Reads through a declared path are always allowed; every point left out is a
question a session answers through a person, so map all the ones that exist. Writes are allowed only
when the line above reads `enabled`, which `bash .claude/framework/scripts/init-project.sh
--production-writes` sets; keep that line when you replace this paragraph.

One row per point. Delete a row the project does not have, and write "none" where it has the point
but no path a session may use. Declares what 9.9 is scored against.

Example:

| Point | Path | Access |
|---|---|---|
| Logs | `make prod-logs SINCE=1h` — wraps `ssh observer@app-1 journalctl -u app`; no shell, no write | read |
| Metrics and monitoring | Grafana `https://grafana.example.com`, dashboard `app / oncall` — MCP server `grafana`, viewer token | read |
| Errors | Sentry org `acme`, project `app` — MCP server `sentry`, read-scoped token | read |
| Uptime and alerting | Better Stack — API token, read scope | read |
| Servers and processes | `make prod-status` — container state and resource use on every host | read |
| Deploy pipeline | `gh run list --workflow deploy`, `gh run view` | read |
| Database | `psql "$PROD_RO_URL"` — read replica, role `claude_ro` with `default_transaction_read_only` | read |
| Analytics | Plausible — Stats API key for `app.example.com` | read |
| Reports and BI | Metabase — API key in the `Viewers` group | read |
| Queues and scheduled jobs | `make prod-queues` — Horizon status and failed-job count | read |
| Payments | Stripe — restricted key, read on charges and subscriptions | read |
| Mutating actions | `make prod-restart`, `make prod-rollback`, `make migrate-prod` | write — only while writes are enabled |
| Never | `DROP`, `TRUNCATE`, a `DELETE` or `UPDATE` without `WHERE`, deleting a backup | — |
| Credentials | `PROD_OBSERVER_KEY`, `PROD_RO_URL`, `SENTRY_TOKEN` in the operator's environment; never in the repo | — |
| Agent path | the commands above allow-listed in `.claude/settings.json`; the MCP servers in the operator's user config | — |

If there is none: "Not available — no production path is open to a session; 9.9 is scored on what a
person can reach."]

## Team census

[Who writes, who reviews, who releases, and who consumes a version of this project. Required by
precondition 5, and read by the proportionality rule at the top of Category 10 — it is what decides
whether 10.12, 10.13 and 10.14 are in play at all. `/team-census` drafts it from the git history and
asks only for what the history cannot know.

This is not a competency profile. That one is `~/.claude/context/user_profile.md`, lives on each
developer's machine and is never committed; this one belongs to the project and is.

Record what is true today rather than the org chart, and keep the evidence row — a census nobody can
check against the log is a claim.

Count people, not identities: a bot, an agent or a shared account is somebody's work, and that
somebody is the contributor. An identity nobody could resolve gets a row of its own rather than
being left out of the count — precondition 5 keeps the subcriteria it would have excused in play.

The **Knowledge concentration** row is about the repository, not about the people in it: it names the areas where a change
has no available reviewer, which is what decides whether 10.12 is satisfiable where it applies.
Never record anything about a contributor's ability — the history measures territory, not skill.

Example — one developer, deployed continuously:

| Field | Value |
|---|---|
| Contributors | 1 — the maintainer: writes, deploys, operates |
| Evidence | `git shortlog -sne --since='12 months ago' --no-merges HEAD` — 1 author, 312 commits |
| Review | none — no second writer. The reviewable-change rules apply to the commit (10.11) |
| May merge to `main` | the maintainer |
| Releases | no release step — `main` deploys on green |
| Consumes a version | nobody; rollback names a commit |
| Knowledge concentration | every area has one author — the concentration is the team |
| Census date | 2026-10-11 |
| next_review_date | 2027-04-11 |

Example — nine developers, published package:

| Field | Value |
|---|---|
| Contributors | 9 — 5 backend, 2 frontend, 1 SRE, 1 tech lead |
| Evidence | `git shortlog -sne --since='12 months ago' --no-merges HEAD` — 11 authors; 2 left in March |
| Review | pull request, 1 approval, `CODEOWNERS` routes by directory |
| May merge to `main` | anyone with an approval — branch protection enforces it |
| Releases | `release-please` on merge; the tech lead cuts anything out of band |
| Consumes a version | 4 internal services pin the published package; the changelog has readers |
| Knowledge concentration | 14 directories, 3 with a single author ever — `src/Billing/Dunning`, `src/Legacy/Import`, `ops/terraform`; all three still active |
| Census date | 2026-10-11 |
| next_review_date | 2027-04-11 |

If there is none: "Not declared — the team shape is read from the git history, and a subcriteria
whose condition the history cannot settle is scored rather than marked N/A."]

## Delivery convention

[Declares what a finished change carries in this project, and what a session may do unattended.
Scored by 10.15, and read by every session before its first commit.

The shape is the team's: a solo repository and a twelve-person one have different right answers and
neither is a higher score. What is scored is that it is written, that the mechanical half is checked
by a machine, and that the session's authority is enumerated rather than inferred.

Example — solo project, trunk-based:

| Field | Value |
|---|---|
| Branch policy | straight to `main`, no pull request |
| Done means | committed, pushed, CI green |
| Rides with a user-visible change | an entry under `## [Unreleased]` in `CHANGELOG.md` |
| Release | `make release` — bumps `VERSION`, moves the Unreleased block, tags `vX.Y.Z` |
| Checked by | CI job `version-changelog`: fails when `VERSION` and the newest changelog entry disagree, or when the README pins a version other than the current one |
| Session may | commit, push `main` |
| Session may not | tag, publish, force-push, rewrite history |

Example — team of nine:

| Field | Value |
|---|---|
| Branch policy | `feat/*` cut from `main`, pull request required, squash merge |
| Done means | pull request open, green, one approval, squashed |
| Rides with a user-visible change | the Conventional Commit footer `release-please` reads, and the spec's status marker moved (0.5) |
| Release | automated — `release-please` opens the release pull request and tags on merge |
| Checked by | `commitlint`, the `changelog` job, branch protection on `main` |
| Session may | commit, push `feat/*`, open and update its own pull request |
| Session may not | merge a pull request, push `main`, tag, release |

If there is none: "Not declared — a session commits and pushes the checked-out branch without force,
and asks before anything else (principle 25); 10.15 is scored on what the history shows."]

## Fast-lane gate

[Declares what qualifies as small enough to skip the design pass in this project, and what never
does. Read by the `hotfix` agent, which refuses to start without it, and by 10.15, which reads the
history against the convention *including this exception* — a departure inside a declared gate is
conformance, one with no gate declared is a breach. Declaring none is a complete answer and costs
nothing: it means every change goes the ordinary route, and 10.15 then expects the history to show
exactly that.

A fast lane with no gate is not a fast lane, it is the lane everybody takes. The point of writing it
down is that *small* gets defined once, by the team, in the calm — rather than by whoever is under
pressure at 6pm, about the change they are under pressure to ship.

Three things to get right, and the second is the one that matters:

- **Qualifies** — in terms somebody can check against a diff, not a feeling
- **Never qualifies** — the paths where there is no such thing as a small change in this system.
  This list is absolute: a one-line change to an authorization check is not a small change, it is a
  one-line change
- **Carries anyway** — the floor that does not drop because the lane is fast. Skipping the design
  pass is not skipping the test

Example — a web application with a billing module:

| Field | Value |
|---|---|
| Qualifies | a fix whose cause is already understood, under ~30 changed lines across at most 3 files; a copy or label change; a config value; a dependency patch bump |
| Never qualifies | anything under `src/Billing/` or `src/Auth/`; a schema change or migration; a change to a public API response shape; concurrency, locking or transaction boundaries; a new external call |
| Carries anyway | the regression test that fails before and passes after (principle 26); validation and a log line on any boundary it touches (15, 16); the document the change invalidated, in the same commit (22); the project's Delivery convention in full |
| Falls out of the lane when | the cause turns out not to be understood, the fix needs a second file nobody expected, the test is hard to write, or the right fix is structural — at which point it stops and hands back to `architect` rather than growing |
| Checked by | CI job `fast-lane`: fails a commit labelled `hotfix:` whose diff touches a never-qualifies path or exceeds the line budget |

Example — a solo library:

| Field | Value |
|---|---|
| Qualifies | a fix with a failing test already written; a documentation or comment correction; a patch bump of a dev dependency |
| Never qualifies | anything that changes the public API surface, including a type signature; anything in the serialisation format |
| Carries anyway | the failing test comes first and stays; the changelog entry in the same commit |
| Falls out of the lane when | the fix would change a signature, or the test cannot be written without a new fixture |
| Checked by | nothing mechanical — one maintainer, and the `Never qualifies` list is short enough to hold in the head. Declared as unchecked rather than left blank |

If there is none: "Not declared — `hotfix` does not start, and every change goes the ordinary route."
That is a legitimate answer and costs nothing except the fast lane itself. An absent block is never
read as an open gate.]

## Disaster recovery drill

[What `/dr-drill` is allowed to do, and the committed script it runs. Without this section the
command refuses to start — a restore improvised against an undeclared target is the accident it was
meant to rehearse for.

Example:

| Field | Value |
|---|---|
| Drill script | `ops/dr-drill.sh` — committed; the command runs it, never its own steps |
| Source | the most recent artefact in `s3://acme-backups/prod/` — **read only**, never rotated or deleted by a drill |
| Target | a `docker compose` stack created by the script and destroyed at the end. Disposable; named `dr-drill-*`; shares nothing with production |
| Assertions | row counts within 2% of the recorded source counts, canary row `settings.dr_canary` present, uploads manifest checksum, app boots and `/healthz` returns 200, `make smoke` passes |
| Personal data | the script anonymises on restore — production personal data never lands in an environment protected less than production |
| Receipts | `docs/ops/dr-drills/YYYY-MM-DD.md`, committed |
| RPO / RTO | 1 hour / 4 hours — what the drill's backup age and duration are compared against |
| Scheduled by | nightly CI job `dr-drill`, failure alerts `#oncall`; the command is for re-running it by hand |

If there is none: "Not declared — no drill target exists, and 9.10 is scored from configuration and
the runbook alone."]

## Product tour

[Where `/product-tour` writes the manual of 0.9, for whom, and whether it may run the application to
record it. The recording fields are a grant: without them the command writes documents only.

Example:

| Field | Value |
|---|---|
| Manual home | `docs/manual/` — `inventory.md`, `user-guide.md`, `developer-tour.md`, `slides.md`, `divergences.md` |
| Audiences | clinic reception staff and practice managers; developers joining the team |
| Vocabulary | the glossary in `docs/product/context.md` — tasks are named the way it names them |
| Recording | `npm run tour` — the project's Playwright harness, scripts in `e2e/tour/`, one per task |
| Target | `docker compose -f compose.tour.yml up`, created and destroyed by the run; shares nothing with production |
| Data | seeded from `fixtures/demo.sql` — synthetic only; no production copy, anonymised or not |
| Credentials | `TOUR_USER`, `TOUR_PASSWORD` — demo accounts, in the operator's environment |
| Media | videos and screenshots to `docs/manual/media/`, tracked with Git LFS |
| Narration | WebVTT captions only — no synthesised voice |

If there is none: "Not declared — `/product-tour` writes the manual and slides under the
documentation home and records nothing; 0.9 is scored on the documents alone." That costs no score:
a manual illustrated by hand reaches the same band.]

## Backlog drain

[Where specs written elsewhere arrive, where the backlog is read from, and whether `/drain-backlog`
may build a planned spec without a person approving the plan. The approval field is a grant —
principle 24 states what a standing agreement may and may not cover — and everything the drain
commits stays inside the Delivery convention above.

The inbox is a point of arrival, not a status: a document in it is not yet in the backlog, and
ingesting it moves it to the spec home with its status in its own frontmatter, as 0.4 requires.

Example:

| Field | Value |
|---|---|
| Inbox | `docs/inbox/` — PRDs and ARDs written outside the repository are dropped here, Markdown only |
| Spec home | `docs/specs/` — the backlog is every spec here whose status is `todo` or `in-progress` |
| Naming | `NNN-slug.md`, the next free number |
| Plan approval | `unattended` — a plan from `architect` that drafts no ADR is built without asking |
| Always asks | a plan touching `src/Billing/` or `src/Auth/`; a migration; a new external dependency |
| Per run | at most 5 specs |

If there is none: "Not declared — `/drain-backlog` reads the spec area named by the documentation
home's index, ingests nothing, and asks for approval of every plan before building it." An absent
block is never read as standing approval.]
