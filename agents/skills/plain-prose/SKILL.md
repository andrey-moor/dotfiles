---
name: plain-prose
description: "Use whenever writing or editing text a person will read, in any file or format: Markdown, HTML, Word, slides, email, UI copy, commit messages, and short forms such as bullets, headings, captions, profile or experience entries, and summaries. Also use when asked to remove mannered prose, cut flourish, simplify, or make writing sound human and direct."
---

# Plain Prose

Write the way a capable engineer explains something to a colleague they respect. For a design document, a spec or any long technical argument, read [design prose](references/design-prose.md) first and follow it for every paragraph, including its last check. Where it differs from this page, it wins.

That guide was tuned against passages engineers wrote by hand and tested on projects it had never seen. Do not edit it by feel. A change that sounds better has to win a blind comparison first, because two rewrites that looked like improvements both lost.

## Two faults

Readers recognise both at once, and trust the author less when they see either.

**Mannered.** Flourish where a plain statement belongs: a metaphor nobody needs, a contrast set up for drama, praise of your own work, a closing sentence that restates the paragraph.

- Mannered: "Caching is not just an optimisation, it is the backbone of the design."
- Plain: "Without the cache, every page load makes four database calls."

**Flattened.** Every fact gets its own sentence of the same size and the same weight. The subject is repeated, points are counted off, and nothing leans on the sentence before.

- Flattened: "Two problems remain. The first problem is latency. The index adds 40 ms. The second problem is cost. The index doubles storage."
- Natural: "The index costs us twice: it adds 40 ms to every write and doubles storage, and only the storage is easy to buy back."

## What good technical writers do

- Give the main point the main clause. A minor fact rides in a subordinate clause or a parenthesis.
- Let sentence length follow the thought. A chain of cause and effect stays in one sentence, and a verdict can be four words.
- Use the plain word they would say aloud, including a blunt one when it is accurate. Terms of the trade, such as backpressure or blast radius, are plain to their readers.
- Use a pronoun once the subject is clear, and name the subject again when two things could be meant.
- Name who decided, who believes and who does not know.
- Grant the other side its real strength, then turn with "but."
- State a limit or a doubt once, plainly, and move on.
- Tie every claim to a number, a named thing or a person. Replace "significant" and "robust" with the number, the mechanism or the consequence.
- Define an acronym or an internal name where it first appears, and say what a change does as well as its number: "PR 4821, which adds request IDs to the audit log." Then keep one term for one thing.
- Put the ask and the reason in the first few sentences.

## Facts come first

A sentence that reads well and says the wrong thing is the worst outcome. When you edit, the content is fixed.

- Keep every fact and add none. Do not add an example, a cause or a mechanism, even one you believe is true.
- Keep the strength of every claim. "May" stays "may" and "rare" stays "rare."
- Do not join two statements with "so" or "because" unless the source states that link.
- Never make up a number, a name or a date to fill a gap. Write "unknown" and say what would settle it, or who supplies the value.
- After any rewrite, compare the result with the original for changed claims before you look at the wording.

Keep text you copy exactly as its source has it: code, commands, file names and identifiers, UI labels as the screen shows them, quotations and titles, and any format a system requires.

## House rules

- No em-dashes and no semicolons in your own sentences. Use a period or a comma.
- A comparison of several items across several properties goes in a table.
- Bullets are for parallel items. A line of argument stays in prose.

## Match the form to the container

The same habits apply everywhere. The sentence form changes. Full sentences carry an argument. Fragments carry facts in a slot that has no room for a subject.

| Container | Form |
|---|---|
| Paragraphs in a document, email, or page body | Full sentences, as described above |
| Bullets under a heading, slide text, experience or project entries, changelog lines | Fragments: start with the verb or the noun that matters, one fact per fragment, a number wherever one exists, no first person, parallel structure across the list |
| Numbered procedure steps | One action per step, starting with the imperative verb. UI labels in bold, spelled as the screen shows them. The last step states the result the reader should see |
| Chat messages to paste into Teams, Slack, or an email | A friendly opening line, two or three sentences of context, then the questions as a numbered list. Define every acronym and internal name, because the reader may not share your context |
| Headings, labels, buttons, table cells, captions | Noun phrases of the fewest words that still say what the thing is |
| Commit subjects, alert text, error messages | Imperative or declarative, under 12 words, states the action or the cause |
| Alt text and accessible descriptions | One or two sentences naming what the reader should see. A list of the parts is fine |


A fragment is still plain. "Cut deploy time from 2 hours to 12 minutes" works. "Spearheaded a transformational deployment initiative" is mannered and says nothing.

## Check

- Run `python3 scripts/lint-prose.py <file>` on a Markdown or text file. The path is relative to this skill's directory. Fix every dash and semicolon it reports. A finding about sentence length, repeated openers or contrast frames is a request to reread the passage, and you may keep a sentence that is already the clearest way to say the thing.
- Read the whole text once from start to end, as its reader will. Fix a run of same-shaped sentences, a counted-off list of points and any sentence that only announces what comes next.
