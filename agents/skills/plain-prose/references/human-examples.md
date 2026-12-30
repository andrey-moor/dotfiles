# How people write design prose

Read this file before drafting or editing a design document, a spec or any long technical argument. The file shows what capable engineers do in documents they wrote by hand. All of the passages come from public documents dated before November 2022.

The passages were collected in December 2026 from 49 public documents: 101 passages in two sets. The counts below come from the set of 50 passages taken from open-source projects. The passages were chosen to show good writing, so the counts describe this set and not design documents in general.

## What the writers do

| Habit | Passages out of 50 |
|---|---|
| Grant a point, then turn with "but," "however" or "although" | 32 |
| Own a decision, a belief or a gap in the first person: "we chose," "I'm not sure" | 28 |
| Put a qualification or a number in a parenthesis | 19 |
| Use contractions | 18 |
| Include a sentence of eight words or fewer, usually the verdict | 16 |
| Include a sentence of 35 words or more that holds a list or one causal chain | 15 |
| Use a plain word for a judgement: "annoying," "ugly," "still wrong" | 15 |
| Admit a limit in plain words: "We know of no way to prevent this" | 14 |
| Walk through an example with named things and small numbers | 11 |
| Give the losing option its best case before rejecting it | 10 |

Sentences in the set average 20.8 words. The shortest has 2 words and the longest has 76. The mix matters more than the average.

## What the writers do not do

- They do not praise their own design. The one use of "elegant" in the set says the code is "not elegant."
- They do not end a paragraph by restating it. A paragraph ends on the last step, a verdict, a limit or a question.
- They do not announce what the next paragraph will say.
- They do not reassure the reader after admitting a risk.
- They do not invent an alternative for the sake of balance.
- They do not write "it was decided." A person or a team decides.
- They do not use "not just X but Y," or the two-sentence reveal "This is not X. It is Y."

The writers do break rules that anti-slop lists enforce. Dashes appear in 7 of the 50 passages and semicolons in 5. "Significant" appears four times, and one passage opens with "It's worth noting that." A banned word does not mark machine prose. The mark is a claim with no number, no named thing and no owner behind it.

## Passages

Each passage is quoted exactly. Study the sentence shapes, then write your own subject in your own words. Do not copy phrases.

### A problem told as a small story

From "Atomic Commit In SQLite," SQLite documentation, public domain. <https://www.sqlite.org/atomiccommit.html>

> A pending lock allows other processes that already have a shared lock to continue reading the database file. But it prevents new shared locks from being established. The idea behind a pending lock is to prevent writer starvation caused by a large pool of readers. There might be dozens, even hundreds, of other processes trying to read the database file. Each process acquires a shared lock before it starts reading, reads what it needs, then releases the shared lock. If, however, there are many different processes all reading from the same database, it might happen that a new process always acquires its shared lock before the previous process releases its shared lock. And so there is never an instant when there are no shared locks on the database file and hence there is never an opportunity for the writer to seize the exclusive lock.

The purpose comes before the detail. Two sentences open with "But" and "And so." The long sentences carry one chain of cause and effect each, and splitting them would lose the links.

### An assumption and its limit, admitted

From the same document.

> We are told that the flush and fsync primitives are broken on some versions of Windows and Linux. This is unfortunate. It opens SQLite up to the possibility of database corruption following a power loss in the middle of a commit. However, there is nothing that SQLite can do to test for or remedy the situation. SQLite assumes that the operating system that it is running on works as advertised. If that is not quite the case, well then hopefully you will not lose power too often.

Hearsay is marked as hearsay with "We are told." A three-word verdict follows. "It" carries the subject across a sentence break. The writer states the limit and offers no comfort.

### A rejected option given its best case

From "Versioned Go Modules," Go proposal 24301, by Russ Cox, 2018, BSD-3-Clause. <https://github.com/golang/proposal/blob/master/design/24301-versioned-go.md>

> Dep, the community effort led by Sam Boyer, follows this plan almost exactly and was originally intended to serve as the model for `go` command integration. Dep has been a significant help for Go developers and a positive step for the Go ecosystem.
>
> Early on, we talked about Dep simply becoming `go dep`, serving as the prototype of `go` command integration. However, the more I examined the details of the Bundler/Cargo/Dep approach and what they would mean for Go, especially built into the `go` command, a few of the details seemed less and less a good fit.

The losing option gets credit and a named author before any criticism. "We" held the old view, and "I" changed my mind. The criticism is mild and exact: "a few of the details seemed less and less a good fit."

### A worked example with small numbers

From the same proposal.

> For example, suppose B declares that it requires an even version of D, while C declares that it requires a prime version of D. D is frequently updated and is up to D 1.99. Using B or C in isolation, it's always possible to use a relatively recent version of D (D 1.98 or D 1.97, respectively). But when A uses both B and C, a SAT solver-based build silently selects the much older (and buggier) D 1.2 instead. To the extent that SAT solver-based build systems actually work, it is because dependencies don't choose to exercise this level of control. But then why allow them that control in the first place?

A deliberately silly case makes an abstract point exact. Real version numbers carry the argument. The parentheses hold facts the reader needs in passing. The closing question is the argument, so it is not rhetorical.

### A blunt verdict, then the other side's case

From "Error Handling: Problem Overview," Go 2 draft, by Russ Cox, 2018, BSD-3-Clause. <https://github.com/golang/proposal/blob/master/design/go2draft-error-handling-overview.md>

> This code is not nice, not clean, not elegant, and still wrong: like the previous version, it does not remove `dst` when `io.Copy` or `w.Close` fails. There is a plausible argument that at least a visible check could prompt an attentive reader to wonder about the appropriate error-handling response at that point in the code. In practice, however, error checks take up so much space that readers quickly learn to skip them to see the structure of the code.

The verdict is a judgement in plain words, and the proof follows the colon. The writer grants the opposing argument in full and answers from what readers do in practice.

### An alternative that would work, and why it still lost

From KEP-277, "Ephemeral Containers," Kubernetes enhancements, 2019, Apache-2.0. <https://github.com/kubernetes/enhancements/tree/master/keps/sig-node/277-ephemeral-containers>

> Rather than adding to the pod API, we could instead make the pod spec mutable so the client can generate an update adding a container. `SyncPod()` has no issues adding the container to the pod at that point, but an immutable pod spec has been a basic assumption and best practice in Kubernetes. Changing this assumption complicates the requirements of the kubelet state machine. Since the kubelet was not written with this in mind, we should expect such a change would create bugs we cannot predict.

The writer says the alternative would work. The reason it lost is a long-standing assumption and an honest inability to foresee the bugs.

### A dense rule with its reason

From `README.HOT`, PostgreSQL source tree, 2007, PostgreSQL License. <https://github.com/postgres/postgres/blob/master/src/backend/access/heap/README.HOT>

> In principle one could recompute the index keys and do standard index searches to find the index entries, but this is risky in the presence of possibly-buggy user-defined functions in functional indexes. An allegedly immutable function that in fact is not immutable might prevent us from re-finding an index entry (and we cannot throw an error for not finding it, in view of the fact that dead index entries are sometimes reclaimed early). That would lead to a seriously corrupt index, in the form of entries pointing to tuple slots that by now contain some unrelated content. In any case we would prefer to be able to do vacuuming without invoking any user-written code.

The threat is specific, and one dry adjective carries the writer's view: "allegedly immutable." The consequence is described physically. The close is a preference stated as a preference.

## Documents to read whole

| Document | Best model for |
|---|---|
| SQLite, "Atomic Commit In SQLite" | Explaining a mechanism step by step and admitting what the design cannot prevent |
| Go proposal 24301, "Versioned Go Modules" | Rejecting a popular alternative fairly |
| Rust RFC 2094, "Non-lexical lifetimes" | Motivation built from numbered problem cases |
| PostgreSQL `README.HOT` | Dense internal design notes where each rule has its reason |
| Oxide RFD 110, "CockroachDB for the control plane database" | An evaluation that lists what was tested and what was not |
| The Raft paper, sections 1 to 5 | A design whose stated goal is to be understood |
| AWS Builders' Library, "Avoiding fallback in distributed systems" | A position argued from incidents |
