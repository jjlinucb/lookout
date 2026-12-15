# Lookout's proved promises

Each promise is proved by the Lean kernel in [Lookout.lean](Lookout.lean).
Lean proves a model of the Swift code, so `./check.sh` also feeds the
model's answers to the real code (`LeanTieTests.swift`, 13,300+ cases) and
turns red if they ever differ.

1. **Curfew hours.** The curfew covers exactly the minutes you pass going
   forward around the clock from its start until you reach its end, across
   midnight included. The start minute is in and the end minute is out. A
   start equal to the end means no curfew.
2. **The curfew holds.** During curfew hours the screen is up, unless a
   working-late pass was taken at or before now and less than its length
   (30 minutes by default) ago. A pass never counts outside curfew hours, and
   a pass dated in the future never counts.
3. **The warning.** The "curfew soon" notice shows only before the curfew,
   never during it, and only when the curfew starts within the warning time.
4. **Page redirects.** A redirect for a site fires only on that site or a
   subdomain of it (www.linkedin.com), never on another name ending in the
   same letters (evillinkedin.com). A redirect for a page fires on that page
   and the pages under it (/feed, /feed/today), never on a longer name that
   starts the same way (/feedback).

5. **A pause always ends by itself.** Whatever buttons were pressed (the
   cover's Wrong flag, the menu's Pause 30 Minutes, in any order), once every
   pause pressed so far has run out, Lookout is checking again unless Turn
   Off was used. Pressing Pause 30 More Minutes starts a fresh 30 from then;
   it never adds on. A pause never turns Lookout off; only Turn Off does.

6. **Closing a tab follows your rule.** With tab closing turned off, Lookout
   never closes a tab. With it on, explicit nudity always closes the tab, and
   a revealing image closes it only when some part scored at or above your
   setting (0.65); below that it is only covered.

7. **A flag has a reason, and nothing explicit outlasts the streak.** An
   explicit flag always has one of three reasons: a part at or above the
   strong bar (0.65), a second part in the same look, or the part still there
   after enough looks in a row (2). So a lone, middling, one-look misread (a
   jersey in a game) never flags. A strong part always flags at once, and an
   explicit part that stays on screen flags within that many looks, however
   it scores. Two different revealing parts in one look (a bra and a bare
   belly) flag at once, and so does an explicit part with any second part,
   whether that is a body part or the scene model's "revealing scene".

8. **The scene model can never hide explicit nudity.** With the optional
   scene model installed, a revealing body part (a covered chest, a bare
   belly) counts only when the scene model backs it for the same look.
   Explicit parts always come through, whatever the scene model says. It
   never invents a part, it changes nothing when it isn't installed, and
   when it agrees every part is kept.

## Checking the checks

`python3 -I tools/replant.py` plants one real past bug (the start-equals-end
curfew, fixed in fc26ea1) and eight would-be bugs, in a
throwaway worktree, and expects `./check.sh` to go red on each. All five then were
caught on 2026-11-15 (about 1.5 minutes); the two for promise 7 and two for promise 8 were added 2026-12-15. Run it after changing a proof or a
tie-in test. When a bug's code has moved on it reports STALE: delete that
entry rather than repairing it.

## Not proved

- The detector, the scene model and their scores. Lean proves what the rule
  does with a score, not that a model reads a picture right. That is measured
  instead, on a held-out test set: see "How well it sees" in the README.
- The cover, how a tab actually gets closed, and website blocking.
- Reading "HH:mm" (a bad time reads as midnight) and time zones: the model
  counts minutes, and the tie-in test runs in UTC.
- Whether the redirect target opens; only which pages are matched.
