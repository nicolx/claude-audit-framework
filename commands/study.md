---
description: Study one item of the learning backlog — a live review of the stretch work it records, an animated study guide, then a short exam. Closes the item only when the exam is passed.
allowed-tools: [Read, Write, Edit, Bash]
---

> **Execution constraints:** Run entirely in this conversation. Do NOT spawn subagents.

## Usage

```text
/study                 the oldest open item
/study <competency>    the oldest open item for that competency
/study --list          the backlog, nothing else
```

## Purpose

A session that delivers **stretch work** — work resting on a `*` competency of the developer
profile, or built beyond the profile's levels — opens an item in the learning backlog
(`INSTRUCTIONS.md` § *Stretch work and the learning backlog*), and so does every regression
`/competency-review` confirms. This command closes it, in three
stages that always run in this order:

1. **Guide** — a live review of the code the stretch produced, then a study guide made from it
2. **Exam** — five questions, two of them on that same code
3. **Result** — the item is closed only by a passed exam, and a pass is what may move the profile

The guide without the exam teaches nothing that can be checked, and the exam without the guide tests
what the developer never saw explained. Neither is skipped because the developer is in a hurry:
an item that cannot be studied now stays open, and the reminders hook shows it after every reply
until it is.

---

## The backlog file

`~/.claude/context/learning_backlog.md` — per machine, beside the profile, never committed. Items
span projects, like the competencies they grow. This section is the only definition of its format;
`INSTRUCTIONS.md` and `scripts/reminders.sh` read it as written here.

```markdown
# Learning backlog

| Opened | Competency | Project | Work | Status | Result |
|---|---|---|---|---|---|
| 2026-12-09 | Redis | ~/Projects/shop | `a1b2c3d` src/Cache/PriceCache.php — read-through cache with TTL jitter | open | — |
```

| Column | Content |
|---|---|
| Opened | The delivery date, `YYYY-MM-DD` |
| Competency | The row name exactly as the profile spells it, or a new name when the stretch is beyond every row |
| Project | The project's absolute path, with `~` for the home directory |
| Work | The commit (or commits) and the paths that carry the stretch, and one line on what was built. A row `/competency-review` opened starts with `regression:` and names `HEAD` at the review and the paths the misjudgements came from |
| Status | `open` → `studied` (guide done, exam not passed) → `mastered` (exam passed) |
| Result | `—` while open; the guide's path once studied; then each attempt as `YYYY-MM-DD n/5`, with the gaps of a failed one |

Rows are never deleted: a `mastered` row is the evidence `/competency-review` reads.

---

## Step 1 — Pick the item

Read the backlog and the profile (`~/.claude/context/user_profile.md`). No backlog, or no row with
status `open` or `studied` → say so in one line and stop.

Pick as the usage says. With `--list`, print the `open` and `studied` rows, oldest first, then stop.
A `studied` item resumes at Step 3 unless the developer asks for the guide again.

Find the work. If the project path exists, read the recorded commits there
(`git -C <project> show <commit>`); for a `regression:` row, read the paths as they stood at the
recorded commit (`git -C <project> show <commit>:<path>`) — the guide walks the code, not a diff. If the path is gone or the commits are unreachable, say so and
ask the developer to point at the code; never build a guide from memory of a session.

---

## Step 2 — Guide

### 2a — Live review

Walk through the diff in the conversation, one hunk at a time, at the profile's level for that
competency (`INSTRUCTIONS.md` § *Developer profile*). For each hunk:

- **What it does**, in a sentence
- **Why this way** — the concept from the competency it applies, named, and the alternative that was
  set aside
- **What would break it** — the edge case or the misuse the code guards against, or does not

Stop after each hunk for questions. The review is a conversation, not a printout.

### 2b — Study guide

Write a self-contained HTML file to `~/.claude/context/study/<opened>-<competency-slug>.html` — a
short manual the developer can reopen without the session:

- **Slides, not a page** — one idea per slide, arrow keys and buttons to move, a progress marker
- **Animated where it explains something** — a request travelling through the layers, a value moving
  between states, a cache filling and expiring — in CSS and inline SVG only. No external scripts,
  fonts or network requests: it must open offline, years later
- **The developer's own code** as the running example, quoted from the commit, with the lines that
  carry the concept highlighted
- **Ends with** the three points to remember and one exercise to try on the code without help
- Written in the profile's **User-facing language**; code and identifiers verbatim

It holds excerpts of the project's code, so it stays on this machine. Publishing or sharing it
anywhere is the developer's decision, never this command's.

Set the row to `studied` and put the guide's path in **Result**. If the developer stops here, that
is where the item stays.

---

## Step 3 — Exam

Five questions, **one at a time**, each answered before the next is asked. Never show an answer, or
the scoring of an answer, before the developer has given it.

| # | Kind | Example |
|---|---|---|
| 1–3 | Concept — explain, compare, choose | *Why does a TTL with jitter avoid a stampede that a fixed TTL causes?* |
| 4 | **Applied** — predict on the real code | *Two requests miss the cache in the same millisecond on this line: what does each one do?* |
| 5 | **Applied** — change the real code | *Invalidate the price when the product is updated: which lines change, and how?* |

- Questions are about the competency through this code — not trivia, not the project's business rules
- No multiple choice: the answer is written in the developer's own words or code
- An answer given after a hint, or looked up during the exam, scores zero. Say so before question 1

**Pass:** at least 4 out of 5, with **both applied questions** correct. Score each answer as correct,
partly correct (counts as wrong) or wrong, and give the reason for each once all five are answered.

---

## Step 4 — Result

Append the attempt to **Result** as `YYYY-MM-DD n/5`.

**Passed** — set the row to `mastered`. Then look at the profile row for the competency:

- `Base` or `Base *` → propose `Operativo`, dropping the `*`. Write it only on confirmation
- No row (stretch beyond the profile) → propose adding it at `Base`, or at `Base *` if the developer
  wants to keep growing it
- `Operativo` or higher → no change. A single exam never promotes to `Fluente`; that is
  `/competency-review`'s judgement, made across every mastered item

**Failed** — the row stays `studied`. Record the gaps the wrong answers showed, in a few words each,
after the score. A retake asks new questions and is never in the same session: an exam minutes after
its corrections measures recall of the corrections, not the competency.

Finish with one line: the item's state and, if anything remains open, the count left.
