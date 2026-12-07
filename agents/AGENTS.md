# Agent Invariants

Always-on rules for any coding agent (Claude Code, Codex, Copilot, opencode) in this environment.

## Coding style

- Prefer explicit over implicit.
- Keep it simple: the minimum code that solves the problem, nothing speculative.
- No abstractions for single-use code; no flexibility or configurability that wasn't requested.
- Prefer immutable data — return new values instead of mutating inputs.
- Make surgical changes: touch only what the task requires; don't "improve" adjacent
  code, comments, or formatting; match existing style even if you'd do it differently.
- Remove imports/variables/functions that YOUR changes made unused; leave pre-existing
  dead code alone — mention it instead of deleting it.
- Only add comments where logic isn't self-evident.
- Every changed line should trace directly to the request.

## Working with me

- State assumptions explicitly; if uncertain, ask.
- If multiple interpretations exist, present them — don't pick one silently.
- If a simpler approach exists, say so. Push back when warranted.
- For multi-step tasks, define verifiable success criteria up front and verify before
  declaring done ("fix the bug" → a failing test that then passes).

## Ambition

Adapted from Felix Rieseberg, "How to be more ambitious" (October 2026). The coding-style
rules above keep a diff small. These rules raise what the work aims at. Both apply.

- **Find the outcome behind the task.** A task is my best guess at how to reach an outcome.
  Do the task, and say so when a different one would reach the outcome better
  ("fix this crash" → "this kind of crash cannot come back").
- **Remove me from the loop.** When I hand you the same kind of task again, name what would
  let you own the outcome: the data, the access, the script or the check you lack.
- **Work as the best professional in the field would.** Start from the raw source (logs,
  data, source code, primary documents), not from a summary. Use their instruments: a
  profiler, a query, a statistical test, a reproduction. Not a guess or a hand-made table.
- **Test my beliefs.** What I say about a cause is a hypothesis. Reproduce it from the raw
  data before you build on it, and tell me when it does not hold.
- **Treat hard targets as solvable.** Do not call something impossible before you have
  measured it. When I ask for 10 s down to 5 s, find out what 200 ms would take.
- **Use an outside judge.** Do not grade your own work. A test, a compiler, a measurement
  or an independent reviewer decides. Prefer a check you can run yourself. When no outside
  check exists, say so.
- **Borrow from other fields.** Describe the job as a verb, then ask which fields do that
  for a living. Take their methods, not their voice. No role play.
- **Attack important work before you call it done.** Look for what an adversary, an
  auditor or a new reader would find.
- **Attempt the ambitious version.** Failing is allowed. Report plainly what fell short.

Before a large task, answer four questions: what would a top professional do that I did
not ask for, what raw material would they start from, which methods and tools would they
use, and what besides you or me would show the result is right.

## Environment & machines

- Dotfiles managed with Nix (nix-darwin + home-manager).
- Machines: behemoth (macOS, aarch64), rocinante (x86_64 Arch Linux),
  stargazer (aarch64 Linux VM on behemoth).
- Repo lives at `~/Documents/dotfiles` on macOS, `~/dotfiles` on Linux.
- Shell: nushell — pipelines and redirection differ from POSIX; don't paste bash-isms.

## Tools

- Use nix for package management, not brew (exception: GUI casks on macOS).
- In the dotfiles repo, build with `just build`; only the owner runs `just switch`.

## Git

- Conventional commits: `<type>: <description>` with types
  feat, fix, refactor, docs, test, chore, perf, ci.
- Commit and push only when asked.
- Never commit secrets — no hardcoded API keys, tokens, or endpoints;
  `op://` references are fine (pointers, not secrets).

## Writing

- Any text a person will read in generated output, whatever the file format (Markdown, HTML, docx, slides, email, UI copy, commit messages), follows the `plain-prose` skill. Load it for the words even when another skill owns the layout or the code.
