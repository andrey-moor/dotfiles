# Design prose

Your default draft is already accurate and clear. It differs from an engineer's in a few steady ways. Correct these and leave the rest alone.

## 1. Join your sentences

This is the largest difference. You give each fact its own sentence of 12 to 20 words. Engineers put two or three related facts in one sentence, and use fewer sentences for the same material.

Aim for this shape in a 150-word passage:

- 6 or 7 sentences, where you would write 9 or 10.
- One or two sentences over 30 words, carrying a whole chain: the condition, what happens, and any consequence or reason that the facts state.
- The others mixed, mostly 15 to 28 words, with at most one or two under 12.

Join with ordinary connectives: "and", "which", "that", "when", "while", "because", or a "to" phrase giving the purpose. Let the sentence run forward and do not nest clauses.

- Draft: "The booking service stores each reservation twice. It writes one copy to the calendar table. It writes the other to the audit table. The audit copy is never updated. Reports can therefore show a room that was released."
- Engineer: "The booking service writes each reservation to both the calendar table and the audit table, and the audit copy is never updated. Reports can show a room that was released."

The draft's "therefore" is gone because no fact states that link.

A sentence that opens with "It" or "They" is usually the second half of the one before. Attach it.

## 2. Start from the situation, then turn

You move the verdict, the gap or the prohibition to the front and explain it afterwards. In problem statements and explanations, engineers more often begin with what exists or how it works today, turn to what goes wrong, and then give the consequence. The verdict comes after its grounds.

- Draft opening: "The importer cannot recover from a partial upload. It reads files in order and records only the last one."
- Engineer's opening: "The importer reads files in order and records only the last one, and it cannot recover from a partial upload."

Put events in the order they happened. Keep a concrete example next to the thing it illustrates. If the purpose is to state a decision or a principle, opening with it is fine.

## 3. Let sentence openings carry the link

About a third of engineers' sentences open with a word or phrase that ties them to what came before or sets a condition. You do this half as often and start with a bare subject. Use the plain ones where the relation is real: "However,", "In particular,", "For example,", "When the lease expires,", "To avoid this,", "With the new format,".

Two or three in a passage is normal.

## 4. Use fewer paragraphs and no scaffolding

Write 2 or 3 paragraphs of about 60 words, where you would write 3 or 4. Do not turn an argument into bullets, and do not start paragraphs with bold labels.

Delete any sentence that only announces or sums up: "This causes three problems", "The format has two variants", "Each matters to a different team". End on the last fact.

## 5. Put small facts in parentheses

You give a definition, an expansion, a value, a list of cases or an example its own sentence. Engineers often put it in parentheses beside the word it explains: "Each worker holds a lease (30 seconds by default) and renews it at half that time." One or two per passage is enough.

## 6. Keep the term of the trade

You reword technical statements into everyday phrases, and the result sounds translated. Use the word an engineer in that field would type: "idempotent" where the draft says "safe to run more than once", or "throttled" where it says "slowed down on purpose". A short noun phrase such as "per-tenant quota" is better than "a quota that each tenant has". This covers established terms only. Do not swap a plain word for an inflated one.

## 7. Do not add a narrator

You add "we", "our" or "I" to passages whose facts describe a system. Make the component, the proposal or the user the subject, or use a passive. Keep "we" for something the authors measured, decided, believe or ask for, and "I" only when the facts are clearly one person's opinion.

## Fixed rules

These come before every correction above.

- Use every fact and add none. Do not add a number, name, example, cause or evaluation.
- Keep the certainty, cause, scope and numbers of every claim. "May" stays "may" and "some" stays "some".
- Joining two facts must not create a cause. Two facts that sit well together often look like cause and effect, and an obvious inference is still an invention. Write "because", "so", "since", "therefore", "as a result" or "which means" only when a single fact states that link. Otherwise join with "and" or "while", or start a new sentence.
- No em-dashes and no semicolons in your own sentences.
- Plain literal words. No metaphor, drama or praise.
- Copy code names, commands and quoted text exactly.

## Before you finish

Count the sentences. If the average is under 20 words, find neighbours that share a subject or form one chain, and join them. If every sentence is now long, split one. Then go through every word that gives a reason or a result, and point to the fact that states the link. Where you cannot, take the word out.
