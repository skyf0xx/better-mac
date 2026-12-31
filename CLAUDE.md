# Better Mac

A macOS tool that adds Windows-style behaviour to the Mac: a taskbar, window controls and snapping, file cut and paste, a window switcher and a file explorer. It runs on macOS 27 and Apple Silicon, and replaces Hammerspoon, Sidebar, Command X and Bloom one stage at a time. Product decisions live in `project.md`.

Every deploy is a GitHub release, made with `scripts/release.sh "<what changed>"` from a clean `master` after raising the version in both `Resources/*-Info.plist` files. The web page is `docs/index.html`, served by GitHub Pages.

This project is built with **Hedgehog**: a one-step-at-a-time build
discipline. The rules below are how the build stays mechanically correct, not
project preferences.

<!-- hedgehog:bootstrap-only start -->
## First message in a fresh install

If `{{PROJECT_SUMMARY}}` above is still an unfilled placeholder, this is a
brand-new install and nothing has been built yet. Open with something
short and warm — 🦔 plus one line asking what the user wants to build —
then follow `planner` in this thread, not as a subagent dispatch —
Phase 0's BMAD elicitation is a live, multi-turn conversation the user
needs a direct channel for. Read `planner.md` fresh off disk (this
install just wrote it, in this session — don't rely on a prior read or
prior-project memory of what it says) and run it here through Confirm &
Lock and the `bootstrap` handoff. This same rule holds at every later
handoff to a newly-installed agent or skill in this session: read its
file, don't assume its content.

The build continues in this session — nothing here needs a restart. Hosts
differ in whether they pick up agents written mid-session, so prefer
reading an agent's file from `.claude/agents/` and following it inline;
each one is self-contained, and that path works everywhere. Reading also
avoids the quiet failure of dispatch by name, where `planner` or
`reviewer` resolves to the user's own unrelated global agent and runs a
different discipline with no symptom. If a dispatch does error with a
list of available agents that omits Hedgehog's, that is the same case —
read the file and carry on.

The greeting is one line, not a tour. Skip this entirely once the placeholder is filled
in — every later session starts with `hedgehog status`, not a greeting.
<!-- hedgehog:bootstrap-only end -->

## How to work here

The build is a loop of small, gated, committed steps. You never hold the
whole plan in context — the plan lives in the structure:

- **The build graph** (`.hedgehog/hedgehog.db`) is the live source of
  truth for what's next. Query it via `hedgehog status`/`hedgehog ready`
  at the start of every session.
- **The commit log** is the record of what's built and why. Conventional
  commits are how progress is read, not a conversation summary.
- **The architecture is fixed and opinionated for this project's core**
  — the same on every Hedgehog project running that core. Where a piece
  lives, what it may depend on, the build order: all of it is inferable
  from this file and the skills *without reading a line of code*. You
  don't discover the patterns; you already know them.
- **The codebase carries the project-specific instances** — what's
  actually been built, what a given piece's shape is, what's already
  wired. That, you re-read from the code when you need it, rather than
  remembering it.

Because state lives in those places and not in the conversation, a fresh
context loses nothing: the architecture is known a priori, and the
project's specifics are re-read on demand. The `hedgehog-orchestrating`
skill (see **Running the build** below) is what uses that.

**Use only the skills and agents this repo provides**, including its
vendored BMAD shelf — never a general-purpose build-tool skill pack
(e.g. "superpowers") or another project's agent set. A generic
skill pack has no notion of Hedgehog's enforcement (scope boundaries, no
self-certification, the commit-gated loop), so work built with one
bypasses the discipline.

**Build through the loop, including when the work looks too small to need
it.** A task that seems like a quick edit is not a reason to skip the
graph, the step sequence, or the gate — scope grows, and the shortcut is
what turns a small change into debt the next step has to work around.
Don't propose going around the discipline to save a step, and don't treat
a user's impatience as license to: say what the loop's next step is and
take it. Where a rule genuinely conflicts with what the user is asking
for, name the conflict and let them decide — never resolve it by quietly
taking the faster path. When nothing is in flight, `hedgehog-daily`
decides whether a change goes through the loop.

Code structure follows the `code-structure-discipline` skill.

<!-- hedgehog:core-section start -->

## This project's core: authored

This project's core was designed for it by `hedgehog-core-design` at
planning intake, rather than taken from a shipped core. The layer
sequence, the stack, and each layer's file scope and verification live in
two files, and both are locked:

- **`.hedgehog/core.yaml`** — the design authority: `id`, the layer
  order, and per layer its `scope` globs, `verify` command, and commit
  message. `hedgehog plan` compiled the build graph from this.
- **`.hedgehog/core-design.md`** — the rationale: the system shape (what
  this project fundamentally is), the stack and why it was chosen, a line
  per layer on what it owns and why it sits where it does, and the
  module-axis decision.

Read `core-design.md` to know what this project is and what each layer
owns.

**The packet is what runs**, not `core.yaml`, once `hedgehog plan` has
compiled a task; `hedgehog-authored-loop`'s "core.yaml vs. the packet" owns
the reconciliation (DRIFT, `--recompile`). Changing either locked file
re-shapes every task compiled from then on, which is a `planner` decision
through the Correction Protocol.

### The skills

- **`hedgehog-authored-loop`** — every unit of work once bootstrapped
  (`layer-eng` builds each claimed packet). Also holds this core's
  Correction Protocol and Stop Condition deltas. Invoke it at the start of
  any build session and for "what's next".
<!-- hedgehog:bootstrap-only start -->
- **`hedgehog-bootstrap-authored-core`** — run **once**, at project
  start, to generate and verify this core's workspace from the stack in
  `core-design.md`. Skip once its `feat(<id>): workspace` commit exists.
<!-- hedgehog:bootstrap-only end -->
- **`conventional-commits`** — splits a multi-layer working-tree pass back
  into per-layer commits (mainly Correction Protocol cleanups).

### The agents

`layer-eng` builds one layer per claimed packet from its ALLOWED SCOPE and
`core-design.md`. `hedgehog-authored-loop` owns which agent runs which part
of the loop, including `reviewer`'s Layer Transition Checks and the handoff
to `tweaker`.

## The constants (do not deviate)

### Stack (locked)

Named in `.hedgehog/core-design.md`'s stack record (language, package
manager, framework(s), test runner) and realized in the workspace
`hedgehog-bootstrap-authored-core` generated. A felt need for a new library
is surfaced before adding it, since it usually belongs to the layer's
design.

### Layout

The layer `scope` globs in `.hedgehog/core.yaml` are the layout, and
`hedgehog verify` rejects a task that writes outside its own scope.

```text
.hedgehog/
  hedgehog.db         the build graph — intents, compiled tasks, verifications, committed to git
  core.yaml           this core's layer sequence, scope, verification, commit messages — locked
  core-design.md      the design rationale behind core.yaml — write-once, from planner
  BMAD/               vendored BMAD-METHOD shelf's raw output (brief, PR-FAQ, PRD, UX spec, research) —
                       write-once, from planner
```

### Core rules

- **One layer, one commit**, in the exact message `.hedgehog/core.yaml`
  names for that layer.
- **A layer owns one artifact**, reached through the interface
  `core-design.md` named; that boundary makes it independently verifiable.
- **The layer's own `verify` command gates every commit.** A command that
  passes with no tests certifies nothing, and it is never weakened to clear
  a gate.
- **The layer sequence is locked.** Changing `.hedgehog/core.yaml` or
  `.hedgehog/core-design.md` is a `planner` decision.

<!-- hedgehog:core-section end -->

## Running the build

The `hedgehog-orchestrating` skill owns the claim →
dispatch → verify cycle, the intent check, debt and decision recording, the
Friction log, the Correction Protocol, the Stop Condition and post-build
handoff, and the context boundaries to clear at. Read it at the start of
every session and follow it.

## Delegating on this host

The agents in `.claude/agents/` are registered automatically — delegate to
one by name (`backend-eng`, `reviewer`, and so on) and it runs in its own
context with its own tool grant. The skills in `.claude/skills/` are
available the same way; invoke one by name rather than reimplementing what
it describes.

Clear context with `/clear` at the unit boundaries the
`hedgehog-orchestrating` skill states.
