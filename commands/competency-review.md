---
description: Quarterly competency review — assess skill progress, update user_profile.md, and set the next review date.
allowed-tools: [Read, Write, Edit, Bash]
---

> **Execution constraints:** Run entirely in this conversation. Do NOT spawn subagents.

## Purpose

Assess whether competencies in `~/.claude/context/user_profile.md` have changed since the last review — improvements, regressions, or new skills acquired. Update the profile and set the next review date.

## Step 1 — Read the current profile

Read `~/.claude/context/user_profile.md` in full. Note:

- All `Base *` competencies (priority targets)
- All `Operativo` competencies (candidates for promotion)
- The current `next_review_date`
- The **User-facing language** block — not a competency, so it is not promoted or demoted; it is
  confirmed or corrected

Then check for **restated level rules**: any section of the profile that defines the levels or says
how they apply — *Competency levels*, *The standard sets the target*, *On Base competencies marked
with \**, *On tasks that combine multiple levels*, or one of the developer's own wording. Those rules
live in `INSTRUCTIONS.md` § *Developer profile*, and a copy in the profile drifts from them. Note each
one for Step 3, and note any sentence in it that the framework does not say — that is a candidate
change to the framework, not something to lose quietly.

Then read `~/.claude/context/learning_backlog.md`, if it exists (format in `/study`). Group its rows
by competency: `mastered` rows are evidence already examined on the developer's own code, `open` and
`studied` rows are stretches not yet understood. Both feed Section A and Section B.

## Step 2 — Conduct the assessment

Ask the following questions **one section at a time**, waiting for the user's answer before moving to the next.

### How Sections A and B test

A level measures control — reading code in the area, judging it, rejecting what is wrong
(`INSTRUCTIONS.md` § *Developer profile*). So Sections A and B do not ask what the developer can
write from memory, and never ask them to rate themselves. They hand over **code** and ask for a
judgement:

- **Explain** — an excerpt: what does it do, and why this way rather than the obvious alternative?
- **Find the defect** — the same excerpt with one real defect introduced: a missing quote in a
  Bash expansion, an off-by-one frame in a window function, a cache key that ignores the locale.
  Where is it, and what does it break?
- **Predict** — given this input or this concurrent call, what happens?
- **Reject** — a plausible change to the code: would you merge it, and if not, what would you ask for?

Take the code from the developer's own projects: the current one first, then the projects named in
the backlog for the competency. Quote it with its path. Only when no project of theirs carries the
competency, write a short excerpt in the same style. Ask, wait, then score — never show the defect or
the answer before the developer has given theirs. An answer looked up or given after a hint scores
as wrong.

### Section A — Base * competencies (priority)

For each `Base *` entry, give **two** tasks of different kinds — one of them always *find the defect*.

A competency with a `mastered` backlog row since the last review has already passed an exam on real
code: give only the *find the defect* task, and treat the exam as the other. One with `open` or
`studied` rows is not promoted while they remain — say which items, and suggest `/study`.

For each: both judged correctly → propose promotion to `Operativo`.
One correct → keep `Base *` but note progress.
Neither → keep `Base *`, note no change.

Plain `Base` rows with `Not a target` in their **Notes** are asked about here too, in one question:
is the project still depending on it? If it is, propose `*` again — the dependency has outlasted the
decision.

### Section B — Operativo competencies (verify level + promotion candidates)

For each `Operativo` entry, give **two** tasks — *find the defect* and *reject*. The goal is twofold:
confirm the developer still judges the area without help (no regression to Base), and assess whether
the judgement has become automatic enough for Fluente. To judge that, add one *explain* task on the
area's hardest construct the projects use: a DDD aggregate boundary, a Behat scenario outline, a
Symfony compiler pass.

Mastered backlog rows count here as evidence, never as the verdict: promotion to `Fluente` needs the
tasks above as well, and a competency with several mastered items in the quarter is the strongest
candidate to ask about.

Both judged quickly and with the reasons → propose promotion to `Fluente`.
Both judged correctly with hesitation → keep `Operativo`.
A defect missed or a bad change accepted → propose demotion to `Base`.

### Section C — Currency check for Fluente and Operativo

Skills can become outdated even when actively used. This is the one section that asks what the developer knows rather than what they can judge: a practice they have never heard of is one they cannot ask for. For each `Fluente` and `Operativo` entry, ask one question that probes current best practices — not just whether the skill exists, but whether the knowledge is up to date.

Examples:

- **PHP / Symfony**: Are you using PHP 8 features (enums, fibers, readonly properties, named arguments) naturally in new code?
- **Design Patterns**: Beyond GoF classics, are you familiar with patterns that have emerged in DDD and distributed systems contexts?
- **CI/CD**: Are your pipelines using current practices (matrix builds, reusable workflows, OIDC-based secrets, environment protection rules)?
- **REST/API design**: Do you apply current standards for versioning, error responses (RFC 9457 Problem Details), and hypermedia where appropriate?
- **SQL**: Are you comfortable with window functions, CTEs, and lateral joins in practice?

If the knowledge is current and confidently applied → level confirmed.
If the area has evolved and the user hasn't kept up → flag the specific gap; do not change the level automatically, but note it as a learning target.
If the skill is clearly rusty or the knowledge is outdated across the board → propose demotion one level.

### Section D — New competencies acquired

Ask: "Have you worked with any technology or technique not in the current profile? Anything new since the last review?"

Add any new entries at the appropriate level.

### Section E — Trend radar

This section is Claude's responsibility, not the user's. Based on the current state of the industry and the user's existing profile, identify:

1. **Technologies gaining significant adoption** that are adjacent to the user's existing strengths — not novelties, but tools or patterns that are becoming standard in contexts where the user already operates (microservices, backend, API design, PHP ecosystem, cloud-native).

2. **Patterns or practices** that have moved from "emerging" to "expected" in professional contexts since the last review.

3. **Trains worth considering** — where the user's current `*` gaps have changed in urgency or relevance given industry movement.

For each candidate, state explicitly:

- Why it's relevant to the user's specific profile (not generically)
- Whether it builds depth on existing strengths or opens a new direction
- A clear recommendation: worth adding as `Base *`, watch-and-wait, or not relevant given the focus preference

Then ask the user: "Do you want to add any of these to your profile?"

Do not add anything without explicit confirmation. This section is advisory, not automatic.

### Section F — User-facing language

Ask: "Still working primarily in [language from the profile]? And are there other natural languages
you read fluently now?"

One question, no levels. Skip the section if the profile has no such block yet — offer to add it
instead, explaining that it sets the language sessions talk to the developer in and seeds the locale
set a project is expected to serve. When writing the block, use the disclaimer exactly as
`/init-profile` gives it, replacing any other wording found under it.

## Step 3 — Propose updates

Present a summary of proposed changes:

- Promotions: Base * → Operativo, Operativo → Fluente
- Regressions: Fluente → Operativo, Operativo → Base — each with the study items it opens (below)
- Restated level rules found in Step 1, as a diff removing them, with any sentence the framework
  does not carry listed apart
- New entries
- User-facing language, if it changed — listed separately, because it has no level and is not a
  promotion

Ask the user to confirm before writing.

## Step 4 — Update the profile

Apply confirmed changes to `~/.claude/context/user_profile.md`.

**A regression opens study, never a smaller toolbox.** The level goes down so the explanation goes up;
the code stays what the task calls for (`INSTRUCTIONS.md` § *Developer profile*). For each confirmed
regression, append one `open` row to `~/.claude/context/learning_backlog.md` per project that carries
code in the competency — the current project, and those named in the backlog for it — in the format
`/study` defines. **Work** starts with `regression:` and names the project's `HEAD` commit and the
paths the defects or misjudgements above came from.

When the regression reaches `Base` and the current project carries code in the competency, say so in
one line in the summary: *control at risk — [competency] in [paths]*. The remedy offered is the
study item. Never propose removing that code or rewriting it in another technology.
Update `next_review_date` to today + 3 months.

If the row is still named `Next review` — a profile written before the field was renamed — rename it
to `next_review_date` in the same edit. `INSTRUCTIONS.md` looks the field up by that name and finds
nothing under the old one, so the review is never flagged again.
