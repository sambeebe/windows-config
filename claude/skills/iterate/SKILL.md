---
name: iterate
description: Treat the last response as a draft and revise it in place. The user replies with questions and corrections, and each reply is the whole response again, updated. Use only when the user runs it or asks by name to iterate on a response; never start it on your own.
---

# Iterate on the last response

Your last full response is now a draft that the user and you revise together. Short messages such as a question back to the user or a status line are not the draft; use the last real answer before them. If it is unclear which response is meant, ask.

Anything the user wrote along with this skill is the first round of notes. If they wrote nothing, reply with one line naming the draft you will revise, and wait.

## Each round

Reply with the complete updated draft, so the newest message always stands on its own and the user never has to scroll up.

1. Start with one line saying what changed, by section: `Changed: 2, 3. Added: 6. Removed: 5.`
2. Then give the whole draft:
   - **Sections the notes don't affect:** repeat them word for word. Don't shorten them, reword them, or write "unchanged" or "same as above" in their place.
   - **Corrections:** write the right version in place of the wrong one, as if it had always said that. No apology, and no mention of what it used to say. Fix every other section the correction also makes wrong, and list those as changed.
   - **Questions:** work the answer into the section the question is about, so that section no longer raises it. Don't add a Q&A section. If the answer belongs nowhere in the draft, put it under the change line instead.
3. Keep headings, order and numbering the same between rounds, so "fix 3" always means the same 3. When a section is removed, leave its number unused rather than renumbering the rest. New sections take the next free number. Reorder or renumber only if the user asks.

If the draft has no numbers or headings, refer to parts by their first few words in the change line.

## Getting it right

- If a correction looks wrong, or conflicts with an earlier note, say so under the change line with the reason. Leave that part as it was until the user decides.
- If a note needs checking, such as reading a file or looking something up, check before revising. Don't guess.
- If a note could mean two things, take the likelier one and say which under the change line.
- Revise the text only. If a note implies changing code, files or anything outside the conversation, put it in the draft and wait for the user to say go.

## When it ends

Keep going for every message that comments on the draft. Stop when the user says they are done, tells you to act on the draft, or moves on to something else, then reply normally. Don't reprint the draft when stopping.
