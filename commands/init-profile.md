---
description: First-time developer profile setup for claude-audit-framework
allowed-tools: [Read, Write, Bash]
---

> **Execution constraints:** Run entirely in this conversation. Do NOT spawn subagents.

## Purpose

Create a developer profile at `~/.claude/context/user_profile.md`. This profile calibrates all recommendations from `claude-audit-framework` to your skill level — across every project that uses this framework.

**The profile lives on your machine, not in the project repo.** It is personal and never committed.

---

## Step 1 — Check for existing profile

```bash
cat ~/.claude/context/user_profile.md 2>/dev/null && echo "---PROFILE_EXISTS---" || echo "---PROFILE_MISSING---"
```

**If `PROFILE_EXISTS`:** Tell the developer:
> A profile already exists on this machine, and it applies to every project using this framework —
> a newly installed project does not need one of its own. To update it after skill changes, run
> `/competency-review` instead.
> Do you want to overwrite the existing profile from scratch? (yes / no)

If they say no, stop here. If yes, continue.

**If `PROFILE_MISSING`:** Continue immediately.

---

## Step 2 — Language, then introduction

Ask the language question first, in English, before anything else:

> "Before we start, and this one isn't a level: what natural language do you work in day to day? I
> will talk to you in it — in this questionnaire and in every session after it — and when a project
> declares which languages its users are served in, I can tell you if yours is missing. It never
> changes the language I write code, comments, commit messages or documents in — that stays English."

Accept a second answer if they name other natural languages they read fluently. From the answer on,
conduct the rest of the questionnaire in that language — the questions below are written in English
and are rendered, not read out. The level names **Fluente**, **Operativo** and **Base** stay as they
are: they are the profile's vocabulary.

Then tell the developer:

> "I'm going to ask you a few questions about your technical background. Answer honestly — this isn't a test, there are no wrong answers. The goal is to ensure that when I recommend solutions, I pitch them at the right level for you.
>
> For each area, I'll use three levels. They measure whether you can tell good code from bad in
> the area, not whether you can write it from memory:
>
> - **Fluente** — you write it and judge it, edge cases included
> - **Operativo** — you can review code in the area and spot what's wrong without help, even if
>   writing it means looking things up
> - **Base** — you can't yet tell reliably whether code in the area is right
>
> Your level never lowers the quality bar of the code I write, and never decides which technology I
> use — it decides how much I explain and whether we build something together. Answering "Base" gets
> you more explanation, not weaker code.
>
> Entries you mark as priority learning targets get a `*` — when a task requires one of those, I'll flag it and we'll address it together rather than work around it."

---

## Step 3 — Assessment (one section at a time, wait for answers)

### Section A — Role

Ask:

1. "What is your primary role? (e.g., backend developer, fullstack, frontend, DevOps, architect, tech lead)"
2. "What language or stack do you spend most of your time in?"

### Section B — Languages

Ask: "For each of the following languages, what level are you at? Skip any you haven't used."

Languages to cover: PHP, JavaScript, TypeScript, Python, HTML/CSS, Bash/Shell, Java, Go, Kotlin, Swift, other languages they mention.

For any language rated Base, ask: "Is this a gap you're actively trying to fill? If so, I'll mark it as `*`."

### Section C — Paradigms & principles

Ask: "How would you rate yourself in these areas?"

- OOP (Object-Oriented Programming)
- Clean Code / SOLID principles
- Design Patterns (GoF and beyond)
- Domain-Driven Design (DDD)
- Functional programming

### Section D — Frameworks & libraries

Ask: "Which frameworks or libraries do you use regularly, and at what level?"

Suggest: Symfony, Laravel, React, Vue, Angular, Node.js/Express, Django, FastAPI, Spring/Spring Boot, other.

### Section E — Architecture & system design

Ask: "In architecture and system design:"

- REST / API design
- Event-driven systems / Message queues (RabbitMQ, Kafka, etc.)
- Microservices
- Modular Monolith
- CQRS / Event Sourcing
- Saga / Outbox / Circuit Breaker patterns
- Architecture Decision Records (ADRs)
- OpenAPI / Swagger

### Section F — Data

Ask: "On the data side:"

- SQL (basic queries, CRUD)
- SQL advanced (window functions, CTEs, lateral joins, query optimization)
- ORM usage (Doctrine, Eloquent, Hibernate, etc.)
- Performance & profiling (N+1, query analysis, memory)
- NoSQL (MongoDB, DynamoDB, etc.)
- Redis / caching

### Section G — Testing

Ask: "On testing:"

- Unit testing (PHPUnit, Jest, pytest, JUnit, etc.)
- BDD / acceptance testing (Behat, Cucumber, etc.)
- Integration testing
- Test-Driven Development (TDD) as a practice

### Section H — Infrastructure & DevOps

Ask: "On infrastructure:"

- Git (branching strategies, advanced workflows)
- CI/CD (GitHub Actions, GitLab CI, etc.)
- Docker / containerization
- Cloud platforms (AWS, GCP, Azure)
- Linux / CLI
- Observability tooling (Prometheus, Grafana, Datadog, etc.)

### Section I — Priority learning targets

Ask: "Looking at everything we've covered — are there specific areas not already marked as `*` where you're actively trying to level up?"

Add `*` to those entries.

---

## Step 4 — Propose the profile

Present the complete profile in this format and ask for confirmation:

```markdown
# User profile — [Name / Role]

> Read this before proposing technical solutions, architectural choices, or implementation strategies.
> It records where the developer is. What each level changes in a session is defined in
> claude-audit-framework's `INSTRUCTIONS.md` § *Developer profile* — not here, so it cannot drift.

## Languages

| Language | Level | Notes |
|---|---|---|
[table rows from assessment]

## Paradigms

| Paradigm | Level | Notes |
|---|---|---|
[table rows]

## Techniques & principles

| Technique | Level | Notes |
|---|---|---|
[table rows]

## Frameworks & libraries

| Framework | Level | Notes |
|---|---|---|
[table rows]

## Data

| Area | Level | Notes |
|---|---|---|
[table rows]

## Architecture & design

| Area | Level | Notes |
|---|---|---|
[table rows]

## Testing

| Tool / approach | Level | Notes |
|---|---|---|
[table rows]

## Infrastructure & DevOps

| Area | Level | Notes |
|---|---|---|
[table rows]

---

## User-facing language

| Field | Value |
|---|---|
| Primary natural language | [Italiano (it)] |
| Also reads | [English, Español] |

> This is not a competency level. It is the language every session talks to the developer in, and it
> seeds the required locale set of subcriteria 2.10: when a project declares which languages its
> users are served in, a primary language missing from that set is a gap worth raising. It does
> **not** change the language of code, identifiers, comments, commit messages or documents — those
> stay English under principle 20.

---

## Review schedule

| Field | Value |
|---|---|
| Cadence | Quarterly |
| next_review_date | [today + 3 months] |
| Command | `/competency-review` |
```

**Notes** is empty unless an answer qualifies the level — what has moved in the area since the
developer last caught up, or a dependency they chose not to study (`Not a target — YYYY-MM-DD`).

Ask: "Does this look right? Any corrections before I save it?"

---

## Step 5 — Save the profile

After confirmation:

```bash
mkdir -p ~/.claude/context
```

Write the confirmed profile content to `~/.claude/context/user_profile.md`.

Confirm:
> "Profile saved to `~/.claude/context/user_profile.md`. From now on, all recommendations in any project using `claude-audit-framework` will be calibrated to your skill level. Run `/competency-review` in 3 months to update it."
