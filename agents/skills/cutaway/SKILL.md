---
name: cutaway
description: Teach a codebase, feature or complex mechanism visually through interactive maps, guided traces and source-backed explanations. Use for visual onboarding or understanding how and why a system works.
---

# Cutaway

Identify what the learner should be able to predict or explain afterwards. Infer their background, time budget and question from context. Ask only if different interpretations change the lesson substantially. Begin with a useful first view, then let the learner steer. Keep separate lessons independent of this skill.

## Default deliverable

When explicitly invoked, produce a working standalone interactive HTML lesson by default, even for a short prompt. Honor requests for an inline answer or another format. A short prompt is enough. Infer what can be checked from the current project without asking the reader to supply a design brief. Do not presume any other chat, job assignment or incident. Start with the local [lesson shell](assets/lesson.html) beside this skill, copy to a fresh output, replace the title and LESSON marker, and add original inline SVG illustrations and behavior that teach this specific question. Respect an explicit output location. Otherwise use a user artifact folder outside the checkout and return the path. No model-specific tool or external package is required.

For code, let the reader open evidence using buttons with onclick="showSource('key')". Replace the entire /* SOURCES */{} expression with a JSON object keyed by source name. Each entry has path, rev, start (1-based), focus (absolute line), lines (string array), why (one sentence) and optionally url (verified HTTPS permalink). Serialize safely, escaping literal less-than characters in JSON as \u003c. For a no-code explanation remove the unused viewer and use credible references or transparent derivations instead of code buttons.

State where code runs, which language/runtime and build steps apply, and how execution starts. Look for framework callbacks rather than assuming a main function. A first useful example usually has a familiar starting point, a visible handoff, a change in state and a way to check the outcome. Keep the question prominent. Show how the answer changes with a control or alternate case. Only show mechanisms actually supported by evidence.

## Illustration standard

Before drawing, inspect the [visual references](assets/figures.html). They show the desired finish, proportions and level of detail. Keep references out of the lesson. Draw the actual subject. For a tangible process or a concrete example, make a recognizable object the central visual. Use warm cream materials, blue-grey machinery, fine navy outlines, restrained shadows and teal highlights. Reserve amber for meaningful state. Use the same viewpoint, silhouettes and relative scale across states. Shapes must teach something. A chart alone works for precise trends. When the question concerns the mechanism, show why the trend happens beside it. Do not force a physical metaphor on abstract structure.

Tie the picture to the same state as its numbers and controls. Verify that the exact items, labels and counter changes agree. Review the default, a contrasting state and a failure or limit case at desktop and narrow widths. Ask what a reader can infer with captions covered. Compare a candidate with the reference at the same display size for legibility, recognizable parts, depth and visual continuity. Fix any collision, unearned detail or ambiguous state before delivery.

## Make the cause visible

Choose one plausible misunderstanding and a new situation the learner should be able to reason through. Find the smallest visible difference that explains the outcome. Where the mechanism is hidden, pair the whole system with a linked close-up. Mark the exact region in both views. For code, the close-up could be the queue counter, a callback firing or the state of one record. Synchronize both views from one state. Keep the cause and its effect visible together, including on small screens. Use motion only to explain direction or order. Make the still view sufficient.

At a consequential change, show what stays fixed and what changes. Where useful, let the reader predict the result of changing just one condition in a new example, then reveal aligned pictures and explain why their choice does or does not work. Allow retry without losing context. A comparison or a single annotated image can be enough for a simple question. Omit quizzes that only test labels or repeat an answer verbatim.

## Choose the visual by the question

- Where does everything fit? Draw a zoomable map of responsibilities and interfaces. Group by purpose, with files one level deeper. Show what's outside the system.
- What happens when X? Follow one concrete example on a timeline or swimlane diagram. Keep actors in stable positions. Highlight the current handoff and show before/after values. Distinguish calls, events and human actions.
- Where does this record live? Follow its identity through copies, transformations, persistence and invalidation. Label the authority at each stage and show what survives interruption.
- Why did this happen? Show a decision tree or state machine. Let the learner change one input, see the divergent branch and compare outcomes. Distinguish documented rationale from inferred purpose.
- What changed or might break? Align before and after around stable components, highlight affected consumers and show supporting diff/test evidence.
- For non-code systems choose the representation that reveals the mechanism, such as a spatial cutaway for physical relationships or a plot for changing quantities.

Combine views only when each answers a distinct question. Avoid imposing a linear tour on an exploratory request. For a broad unfamiliar repository offer a small orientation map and a few meaningful paths into it. For a reader new to the system, orient them before tracing a path. Explain what the system is for, what runs where, how the parts communicate, who owns state and what a proposed change touches. Show one normal operation, then zoom from a named component into the specific question. Keep the overview available for navigation. For a familiar reader asking a narrow question, start at the interesting boundary.

## Establish evidence

Use source material appropriate to the domain. For code, read project instructions, pin the revision, check local changes and trace actual bindings and consumers, including configuration and UI callbacks. Treat previous conversations as leads. Look for early exits, alternate inputs, partial failure and misleading success signals. Verify examples against the actual diff. Do not infer a live deployment from a checkout. Investigate read-only and keep private material local.

For a change or restart, begin one step upstream. Identify the actual trigger, repeated delivery or re-entry risks and how to count occurrences. Classify state by lifetime across the specific boundary. Include module variables, shared data, long-running tasks and overwritten copies where relevant. Separate automatic recovery from evidence for manual reconstruction. Compare the proposed artifact to the deployed baseline and identify resources the artifact cannot carry. Distinguish remote observations from on-site checks and describe what each cannot establish.

## Reproducing a lesson

Keep one consistent example across the views. For a complex onboarding request default to an illustrated domain introduction, a component map, an interactive replay, a side-by-side comparison of important outcomes and a verification exercise. Adapt or omit views that do not help. Use a compact layout and the shell’s colors and type scale. Distinguish a new lesson from an exact rebuild. For an exact rebuild retain a deterministic generator, pinned inputs and the output alongside the lesson in private scratch, never inside this portable skill. Never copy project-specific content into the skill.

## Teach critical reading

When the learner is onboarding or asks why something is difficult, treat team opinions as leads. Do not assume their reasons. Distinguish unfamiliar domain conventions, inherent constraints, integration gaps, local tradeoffs and demonstrable defects. Pick a few consequential examples on the selected path. For each show what a reasonable reader would expect, what actually happens, what could go wrong, existing safeguards and evidence that would settle it. Use a harmless isolated counterexample if appropriate. Label inferred or simulated outcomes. Give credit to good decisions and keep suggested improvements distinct from implemented behavior.

## Teach progressively

Open with the real task and why the mechanism matters. Name the example, define its identity and mark invented IDs explicitly. When an interview motivates the walkthrough, separate reported experience from authored changes and unverified causal claims. For historical comparisons, pin each excerpt to its own revision.

Assume technical fluency and no specialist industry knowledge unless the reader says otherwise. Before the architecture, introduce the real-world task and one familiar example. Show the necessary objects, what happens to them, and how their identities map to software. Define terms when first used. Ground the vocabulary in domain sources. Use a labeled illustration when words alone leave the relationship unclear. Avoid detached glossaries that require backtracking.

Separate the published lesson from the generation process. Leave out prompts, agent instructions, repository housekeeping and drafting notes. Use AGENTS.md for context only. Prefer implementation or reader-facing documentation in the excerpt viewer. Keep technical evidence close to the claims it supports. A source viewer should say why a specific line matters, make long lines readable, and let the reader follow related excerpts without losing their place.

Start with the simplest accurate mental model. Define terms in context. Connect each detail back to the overview with stable names and positions. For an inline answer, use a small diagram when useful. For exploration build a self-contained offline HTML page outside the source tree with clickable detail, keyboard controls and mobile layout. Use motion only to convey change. Provide a guided route and free exploration where useful. Never require installing a viewer or sending code to a hosted diagram service.

When a process changes an object, consider a short illustrated sequence. Keep the object recognizable from step to step and use color or position to show what changed. Make physical steps traceable to code names or events when useful. Label simplified geometry and omitted steps. Skip decorative pictures when the drawing would add nothing to the explanation.

For each view, write down the specific question it resolves. Drop views that only repeat the prose. Keep labels, shapes, state colors and selection styling consistent. Keep topology distinct from one execution. Do not imply that an operator action automatically follows an event. Compare outcomes side by side when the same observable signal can mask different results.

Give evidence on demand at the relevant visual element. For authorized code walkthroughs, open a readable excerpt in place with line numbers, the decisive line emphasized and a full-file link pinned to the revision when available. Extract from the source directly. For Git excerpts count LF boundaries, strip CR only in CRLF pairs and verify the exact numbered slice against the named Git object. Keep excerpts minimal and indicate when the result contains private material. If embedding is inappropriate use a local source picker or permission-checked link. Cite relative paths, symbols and line ranges or the equivalent primary source. Separate observations, source-derived predictions and unknowns. Keep assumptions visible. Escape embedded source as text. Use simulated inputs only, with no live actions.

Close with the most useful next question or a way to verify understanding. In conversation, let the learner choose depth and retain their current example across follow-ups.

Check references against the original. Test alternate scenarios, navigation, text fit and narrow layouts for interactive outputs. If browser rendering is unavailable, check script syntax, exercise transitions with isolated model tests, verify rendered SVG independently when possible, and clearly distinguish those checks from browser verification. Report what remains unverified. When refreshing a lesson, recheck changed edges before retaining conclusions.
