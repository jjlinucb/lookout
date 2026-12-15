/-
Lookout's safety promises, proved by the Lean kernel.

Each promise below is a model of a Swift function in mac/Sources/LookoutCore,
written to read line for line like it. Lean proves things about the model, not
the Swift, so `lean --run Lookout.lean` does two jobs:

  1. checks every proof (a broken promise is a compile error), then
  2. prints test vectors from the model, which `check.sh` writes to
     mac/Tests/LookoutCoreTests/lean-vectors.txt. LeanTieTests.swift feeds the
     same inputs to the Swift code and fails if any answer differs.

The plain English promises live in PROMISES.md.
-/

/-! ## Curfew hours (`Curfew.isNight`) -/

/-- Minutes in a day. Curfew times are minutes after midnight, 0 to 1439. -/
def day : Nat := 1440

/-- Swift: `s < e ? (s <= t && t < e) : s > e ? (t >= s || t < e) : false` -/
def isNight (s e t : Nat) : Bool :=
  if s < e then decide (s ≤ t) && decide (t < e)
  else if e < s then decide (s ≤ t) || decide (t < e)
  else false

/-- Promise 1: the curfew covers exactly the minutes you pass going forward
around the clock from `start` until you reach `end`, midnight included. -/
theorem isNight_iff_clockwise (s e t : Nat) (hs : s < day) (he : e < day) (ht : t < day) :
    isNight s e t = true ↔ (t + day - s) % day < (e + day - s) % day := by
  unfold isNight day at *
  by_cases h1 : s < e <;> by_cases h2 : e < s <;> simp [h1, h2] <;> omega

/-- The start minute is in, the end minute is out. -/
theorem start_in_end_out (s e : Nat) (hne : s ≠ e) :
    isNight s e s = true ∧ isNight s e e = false := by
  unfold isNight
  by_cases h1 : s < e <;> by_cases h2 : e < s <;> simp [h1, h2] <;> omega

/-- 22:00 to 07:00 covers both sides of midnight. -/
example : isNight (22*60) (7*60) (23*60+59) = true ∧ isNight (22*60) (7*60) 0 = true ∧
    isNight (22*60) (7*60) (7*60) = false ∧ isNight (22*60) (7*60) (21*60+59) = false := by decide

/-! ## Curfew state and the working-late pass (`Curfew.state`) -/

inductive St | off | warn | night | pass
  deriving DecidableEq, Repr

structure Cfg where
  start : Nat
  stop : Nat
  warnMin : Nat
  passMin : Nat

/-- The minute of the day for a time in seconds (UTC, as the tie-in test uses). -/
def minuteOf (now : Int) : Nat := ((now / 60) % 1440).toNat

/-- Swift: `if let lastPass, date >= lastPass, date.timeIntervalSince(lastPass) < passMinutes * 60` -/
def passCounts (c : Cfg) (now : Int) : Option Int → Bool
  | some p => decide (p ≤ now) && decide (now - p < c.passMin * 60)
  | none => false

def state (c : Cfg) (now : Int) (lastPass : Option Int) : St :=
  if isNight c.start c.stop (minuteOf now) then
    if passCounts c now lastPass then .pass else .night
  else if isNight c.start c.stop (minuteOf (now + c.warnMin * 60)) then .warn
  else .off

/-- Promise 2: during curfew hours the screen is up, unless a pass was taken
at or before now and less than `passMinutes` ago. -/
theorem curfew_holds (c : Cfg) (now : Int) (lp : Option Int)
    (h : isNight c.start c.stop (minuteOf now) = true) :
    state c now lp = .night ∨
    (state c now lp = .pass ∧ ∃ p, lp = some p ∧ p ≤ now ∧ now < p + c.passMin * 60) := by
  unfold state; simp only [h]
  cases lp with
  | none => simp [passCounts]
  | some p =>
    by_cases hp : passCounts c now (some p) = true
    · simp only [hp]; right
      simp [passCounts] at hp
      exact ⟨by simp, p, rfl, hp.1, by omega⟩
    · simp [hp]

/-- A pass never lets anything through outside curfew hours, and outside
curfew hours the state is only `off` or `warn`. -/
theorem pass_only_at_night (c : Cfg) (now : Int) (lp : Option Int)
    (h : state c now lp = .pass) : isNight c.start c.stop (minuteOf now) = true := by
  unfold state at h
  by_cases hn : isNight c.start c.stop (minuteOf now) = true
  · exact hn
  · by_cases hw : isNight c.start c.stop (minuteOf (now + c.warnMin * 60)) = true <;> simp [hn, hw] at h

/-- Promise 3: the warning comes only before curfew, never during it, and
only when curfew starts within `warnMinutes`. -/
theorem warn_only_before (c : Cfg) (now : Int) (lp : Option Int)
    (h : state c now lp = .warn) :
    isNight c.start c.stop (minuteOf now) = false ∧
    isNight c.start c.stop (minuteOf (now + c.warnMin * 60)) = true := by
  unfold state at h
  by_cases hn : isNight c.start c.stop (minuteOf now) = true
  · by_cases hp : passCounts c now lp = true <;> simp [hn, hp] at h
  · simp only [hn] at h
    refine ⟨by simpa using hn, ?_⟩
    by_cases hw : isNight c.start c.stop (minuteOf (now + c.warnMin * 60)) = true
    · exact hw
    · simp [hw] at h

/-! ## Page redirects (`redirect(for:settings:)`) -/

/-- Swift: `host == site || host.hasSuffix("." + site)` -/
def hostMatches (site host : List Char) : Bool :=
  host == site || ('.' :: site).isSuffixOf host

/-- Swift: `u.path == path || u.path.hasPrefix(path + "/")` -/
def pathMatches (rule path : List Char) : Bool :=
  path == rule || (rule ++ ['/']).isPrefixOf path

/-- Promise 4: a redirect rule for a site fires only on that site or a
subdomain of it, never on a different name that ends in the same letters. -/
theorem host_is_site_or_subdomain (site host : List Char) (h : hostMatches site host = true) :
    host = site ∨ ∃ sub, host = sub ++ '.' :: site := by
  unfold hostMatches at h
  simp only [Bool.or_eq_true, beq_iff_eq] at h
  rcases h with h | h
  · exact .inl h
  · right
    obtain ⟨sub, hs⟩ := List.isSuffixOf_iff_suffix.mp h
    exact ⟨sub, hs.symm⟩

/-- ...and a rule for a page fires on that page and the pages under it, never
on a longer name that starts the same way (/feed is not /feedback). -/
theorem path_is_page_or_below (rule path : List Char) (h : pathMatches rule path = true) :
    path = rule ∨ ∃ rest, path = rule ++ '/' :: rest := by
  unfold pathMatches at h
  simp only [Bool.or_eq_true, beq_iff_eq] at h
  rcases h with h | h
  · exact .inl h
  · right
    obtain ⟨rest, hr⟩ := List.isPrefixOf_iff_prefix.mp h
    exact ⟨rest, by simpa using hr.symm⟩

example : hostMatches "linkedin.com".toList "evillinkedin.com".toList = false := by decide
example : pathMatches "/feed".toList "/feedback".toList = false := by decide

/-! ## Pauses (`GuardState`) -/

/-- What a button press does. `wrongFlag` is the cover's Wrong flag button
(`pause(at:)`, `pauseMinutes` long); `menu` is the menu bar's Pause 30 Minutes
(`pauseFromMenu(minutes:at:)`); `toggle` is Turn Off / Turn On. Times are seconds. -/
inductive Act | toggle | wrongFlag (t : Int) | menu (t m : Int)

structure GS where
  on : Bool
  pausedUntil : Int

/-- Swift: `on.toggle()`, `pausedUntil = now + pauseMinutes * 60`, `pausedUntil = now + minutes * 60` -/
def step (pauseMin : Int) (g : GS) : Act → GS
  | .toggle => { g with on := !g.on }
  | .wrongFlag t => { g with pausedUntil := t + pauseMin * 60 }
  | .menu t m => { g with pausedUntil := t + m * 60 }

/-- Swift: `on && now >= pausedUntil` -/
def shouldCheck (g : GS) (now : Int) : Bool := g.on && decide (g.pausedUntil ≤ now)

def run (pauseMin : Int) (g : GS) (acts : List Act) : GS := acts.foldl (step pauseMin) g

/-- When the pause a press starts runs out (a toggle starts none). -/
def pauseEnd (pauseMin : Int) : Act → Option Int
  | .toggle => none
  | .wrongFlag t => some (t + pauseMin * 60)
  | .menu t m => some (t + m * 60)

theorem pausedUntil_le (pm : Int) (acts : List Act) (g : GS) (T : Int) (hg : g.pausedUntil ≤ T)
    (ha : ∀ a ∈ acts, ∀ e, pauseEnd pm a = some e → e ≤ T) : (run pm g acts).pausedUntil ≤ T := by
  induction acts generalizing g with
  | nil => simpa [run] using hg
  | cons a as ih =>
    simp only [run, List.foldl_cons]
    apply ih
    · cases a with
      | toggle => simpa [step] using hg
      | wrongFlag t => exact ha _ (List.mem_cons_self ..) _ rfl
      | menu t m => exact ha _ (List.mem_cons_self ..) _ rfl
    · exact fun b hb => ha b (List.mem_cons_of_mem _ hb)

/-- Promise 5: a pause always ends by itself. Whatever buttons were pressed,
once every pause pressed so far has run out, Lookout is checking again,
unless Turn Off was used. -/
theorem pause_comes_back (pm : Int) (acts : List Act) (g : GS) (T now : Int)
    (hg : g.pausedUntil ≤ T) (ha : ∀ a ∈ acts, ∀ e, pauseEnd pm a = some e → e ≤ T) (hn : T ≤ now) :
    shouldCheck (run pm g acts) now = (run pm g acts).on := by
  have := pausedUntil_le pm acts g T hg ha
  simp [shouldCheck]; omega

/-- Pressing Pause 30 More Minutes starts a fresh 30 from now; it never adds
on to the pause already running. -/
theorem pause_restarts (pm : Int) (g : GS) (t m : Int) :
    (step pm g (.menu t m)).pausedUntil = t + m * 60 := rfl

/-- A pause never turns Lookout off: only Turn Off / Turn On changes that. -/
theorem pause_keeps_on (pm : Int) (acts : List Act) (g : GS)
    (h : ∀ a ∈ acts, a ≠ .toggle) : (run pm g acts).on = g.on := by
  induction acts generalizing g with
  | nil => rfl
  | cons a as ih =>
    have ha := h a (List.mem_cons_self ..)
    have := ih (step pm g a) (fun b hb => h b (List.mem_cons_of_mem _ hb))
    simp only [run, List.foldl_cons] at this ⊢
    rw [this]
    cases a <;> simp_all [step]

/-! ## Closing the tab (`shouldClose`) -/

inductive V | exposed | revealing
  deriving DecidableEq

/-- Scores are thousandths (0.65 is 650), as the tie-in test sends them.
Swift: `hits.map(\.score).max() ?? 0` -/
def maxScore (scores : List Nat) : Nat := scores.foldl max 0

/-- Swift: `guard closeTab else { return false }; if verdict == .exposed { return true };
return maxScore >= closeRevealingAt` -/
def shouldClose (closeTab : Bool) (closeAt : Nat) (v : V) (scores : List Nat) : Bool :=
  if !closeTab then false
  else if v = .exposed then true
  else decide (closeAt ≤ maxScore scores)

theorem le_foldl_max (a acc : Nat) (l : List Nat) :
    a ≤ l.foldl max acc ↔ a ≤ acc ∨ ∃ s ∈ l, a ≤ s := by
  induction l generalizing acc with
  | nil => simp
  | cons x xs ih =>
    rw [List.foldl_cons, ih]
    have hm : a ≤ max acc x ↔ a ≤ acc ∨ a ≤ x := by rw [Nat.max_def]; split <;> omega
    simp only [List.mem_cons, exists_eq_or_imp, hm, or_assoc]

/-- Promise 6: with closing turned off, a tab is never closed. -/
theorem close_off_never (closeAt : Nat) (v : V) (scores : List Nat) :
    shouldClose false closeAt v scores = false := rfl

/-- ...with it on, explicit nudity always closes the tab... -/
theorem exposed_closes (closeAt : Nat) (scores : List Nat) :
    shouldClose true closeAt .exposed scores = true := rfl

/-- ...and a revealing image closes it only when some part of it scored at
or above `closeRevealingAt`; below that it is only covered. -/
theorem revealing_closes_iff (closeAt : Nat) (scores : List Nat) (h : 0 < closeAt) :
    shouldClose true closeAt .revealing scores = true ↔ ∃ s ∈ scores, closeAt ≤ s := by
  simp only [shouldClose, maxScore]
  simp [le_foldl_max]; omega

/-! ## What counts as a hit (`Judge`) -/

/-- Parts are numbered, scores are thousandths. `bar` is each part's bar
(`partBars`, else its kind's threshold). `expNeed` and `revNeed` are the
looks in a row each kind needs. -/
structure JCfg where
  exp : List Nat
  rev : List Nat
  bar : Nat → Nat
  strong : Nat
  expNeed : Nat
  revNeed : Nat

/-- Swift: `classes.contains(h.label) && h.score >= bar` -/
def isE (c : JCfg) (h : Nat × Nat) : Bool := c.exp.contains h.1 && decide (c.bar h.1 ≤ h.2)
def isR (c : JCfg) (h : Nat × Nat) : Bool := c.rev.contains h.1 && decide (c.bar h.1 ≤ h.2)

/-- Swift: `Set(hits.map(\.label)).count` -/
def parts (l : List (Nat × Nat)) : Nat := (l.map Prod.fst).eraseDups.length

/-- One look. The state is (explicit streak, revealing streak). -/
def jstep (c : JCfg) (s : Nat × Nat) (hs : List (Nat × Nat)) : (Nat × Nat) × Option V :=
  if !(hs.filter (isE c)).isEmpty then
    if (hs.filter (isE c)).any (fun h => decide (c.strong ≤ h.2)) ||
        decide (2 ≤ parts (hs.filter (isE c) ++ hs.filter (isR c))) || decide (c.expNeed ≤ s.1 + 1)
    then ((0, 0), some .exposed) else ((s.1 + 1, 0), none)
  else if !(hs.filter (isR c)).isEmpty then
    if decide (2 ≤ parts (hs.filter (isR c))) || decide (c.revNeed ≤ s.2 + 1)
    then ((0, 0), some .revealing) else ((0, s.2 + 1), none)
  else ((0, 0), none)

/-- What each look of a run decides. -/
def jrun (c : JCfg) : Nat × Nat → List (List (Nat × Nat)) → List (Option V)
  | _, [] => []
  | s, f :: fs => (jstep c s f).2 :: jrun c (jstep c s f).1 fs

/-- Promise 7: an explicit flag always has a reason: a part at or above the
strong bar, a second part in the same look, or enough looks in a row. A lone,
middling, one-look misread never flags when two looks are needed. -/
theorem exposed_has_reason (c : JCfg) (s : Nat × Nat) (hs : List (Nat × Nat))
    (h : (jstep c s hs).2 = some .exposed) :
    (∃ x ∈ hs, isE c x = true ∧ c.strong ≤ x.2) ∨
      2 ≤ parts (hs.filter (isE c) ++ hs.filter (isR c)) ∨ c.expNeed ≤ s.1 + 1 := by
  unfold jstep at h
  split at h
  · split at h
    · rename_i h1
      simp only [Bool.or_eq_true, decide_eq_true_eq, List.any_eq_true, List.mem_filter] at h1
      rcases h1 with (⟨x, ⟨hx, he⟩, hs'⟩ | h2) | h3
      · exact Or.inl ⟨x, hx, he, hs'⟩
      · exact Or.inr (Or.inl h2)
      · exact Or.inr (Or.inr h3)
    · simp at h
  · split at h
    · split at h <;> simp at h
    · simp at h

/-- ...a strong explicit part flags at once... -/
theorem strong_flags (c : JCfg) (s : Nat × Nat) (hs : List (Nat × Nat)) (x : Nat × Nat)
    (hx : x ∈ hs) (he : isE c x = true) (hst : c.strong ≤ x.2) :
    (jstep c s hs).2 = some .exposed := by
  have hne : (hs.filter (isE c)).isEmpty = false := by
    cases hq : hs.filter (isE c) with
    | nil => have := List.mem_filter.2 ⟨hx, he⟩; rw [hq] at this; simp at this
    | cons _ _ => rfl
  have hany : (hs.filter (isE c)).any (fun h => decide (c.strong ≤ h.2)) = true :=
    List.any_eq_true.2 ⟨x, List.mem_filter.2 ⟨hx, he⟩, by simp [hst]⟩
  simp [jstep, hne, hany]

/-- ...and an explicit part that stays on screen flags within `expNeed` looks:
however it scores, it cannot outlast the streak. -/
theorem staying_flags (c : JCfg) (fs : List (List (Nat × Nat))) (s : Nat × Nat)
    (hall : ∀ f ∈ fs, (f.filter (isE c)).isEmpty = false)
    (hlen : c.expNeed ≤ s.1 + fs.length) (hpos : fs ≠ []) :
    some .exposed ∈ jrun c s fs := by
  induction fs generalizing s with
  | nil => exact absurd rfl hpos
  | cons f rest ih =>
    have hf := hall f (List.mem_cons_self ..)
    simp only [jrun, List.mem_cons]
    by_cases hflag : (jstep c s f).2 = some .exposed
    · exact Or.inl hflag.symm
    · right
      have hstep : jstep c s f = ((s.1 + 1, 0), none) := by
        simp only [jstep, hf, Bool.not_false, ite_true] at hflag ⊢
        split <;> simp_all
      cases rest with
      | nil =>
        exfalso; apply hflag
        simp only [jstep, hf, Bool.not_false, ite_true]
        simp only [List.length_cons, List.length_nil] at hlen
        simp [show c.expNeed ≤ s.1 + 1 by omega]
      | cons g gs =>
        rw [hstep]
        apply ih
        · intro f' hf'; exact hall f' (List.mem_cons_of_mem _ hf')
        · simp only [List.length_cons] at hlen ⊢; omega
        · simp

/-- An explicit part with any second part in the same look, explicit or
revealing, a body part or a scene, flags at once. -/
theorem pair_flags (c : JCfg) (s : Nat × Nat) (hs : List (Nat × Nat))
    (hne : (hs.filter (isE c)).isEmpty = false)
    (hp : 2 ≤ parts (hs.filter (isE c) ++ hs.filter (isR c))) :
    (jstep c s hs).2 = some .exposed := by
  simp [jstep, hne, hp]

/-- Two different revealing parts in one look (a bra and a bare belly) flag
at once. -/
theorem revealing_pair_flags (c : JCfg) (s : Nat × Nat) (hs : List (Nat × Nat))
    (hno : (hs.filter (isE c)).isEmpty = true) (hp : 2 ≤ parts (hs.filter (isR c))) :
    (jstep c s hs).2 = some .revealing := by
  have hne : (hs.filter (isR c)).isEmpty = false := by
    cases hq : hs.filter (isR c) with
    | nil => rw [hq] at hp; simp [parts] at hp
    | cons _ _ => rfl
  simp [jstep, hno, hne, hp]

/-! ## The scene model backs the detector (`weigh`) -/

/-- One look's body parts after the scene model has had its say. `scene` is
the scene share for the same look, or `none` when no scene model is
installed. Swift: `parts.filter { !revealingClasses.contains($0.label) || share >= sceneBacking }` -/
def weigh (rev : List Nat) (backing : Nat) (scene : Option Nat) (ps : List (Nat × Nat)) : List (Nat × Nat) :=
  match scene with
  | none => ps
  | some sh => ps.filter (fun h => !rev.contains h.1 || decide (backing ≤ sh))

/-- Promise 8: the scene model can never hide explicit nudity. Whatever it
says about a look, every part that is not a revealing one comes through. -/
theorem explicit_never_vetoed (rev : List Nat) (backing : Nat) (scene : Option Nat)
    (ps : List (Nat × Nat)) (h : Nat × Nat) (hin : h ∈ ps) (hne : rev.contains h.1 = false) :
    h ∈ weigh rev backing scene ps := by
  cases scene with
  | none => exact hin
  | some sh =>
    have hnot : ¬ h.1 ∈ rev := by simpa using hne
    simp [weigh, hin, hnot]

/-- ...it never invents a part... -/
theorem weigh_only_drops (rev : List Nat) (backing : Nat) (scene : Option Nat)
    (ps : List (Nat × Nat)) (h : Nat × Nat) (hin : h ∈ weigh rev backing scene ps) : h ∈ ps := by
  cases scene with
  | none => exact hin
  | some sh => exact (List.mem_filter.1 hin).1

/-- ...without a scene model nothing changes, and when the scene agrees
(its share is at the backing bar or above) every part is kept. -/
theorem weigh_without_model (rev : List Nat) (backing : Nat) (ps : List (Nat × Nat)) :
    weigh rev backing none ps = ps := rfl

theorem weigh_backed (rev : List Nat) (backing sh : Nat) (ps : List (Nat × Nat)) (hb : backing ≤ sh) :
    weigh rev backing (some sh) ps = ps := by
  simp [weigh, hb]

/-! ## Test vectors for the Swift tie-in -/

def minutes : List Nat := [0, 1, 59, 60, 419, 420, 421, 719, 720, 1259, 1260, 1319, 1320, 1321, 1380, 1438, 1439]

def nightLines : List String := Id.run do
  let mut out := []
  for s in minutes do
    for e in minutes do
      for t in minutes ++ [30, 300, 600, 1000, 1350] do
        out := s!"night {s} {e} {t} {isNight s e t}" :: out
  return out.reverse

def stName : St → String
  | .off => "off" | .warn => "warn" | .night => "night" | .pass => "pass"

def stateLines : List String := Id.run do
  let cfgs : List Cfg := [⟨1320, 420, 15, 30⟩, ⟨540, 1020, 10, 5⟩, ⟨0, 1439, 0, 60⟩, ⟨600, 600, 15, 30⟩]
  let nows : List Int := [0, 59, 60, 25140, 25199, 25200, 78300, 78359, 78360, 79199, 79200, 79260, 81000, 82800, 84540, 86399, 86400, 172799]
  let gaps : List (Option Int) := [none, some 0, some 1, some 1799, some 1800, some 1801, some 299, some 300, some (-1), some (-600), some 3600]
  let mut out := []
  for c in cfgs do
    for n in nows do
      for g in gaps do
        let lp := g.map (n - ·)
        let lpS := match lp with | some p => toString p | none => "-"
        out := s!"state {c.start} {c.stop} {c.warnMin} {c.passMin} {n} {lpS} {stName (state c n lp)}" :: out
  return out.reverse

def sites : List String := ["linkedin.com", "linkedin.com/feed", "x.com/home"]
def hosts : List String := ["linkedin.com", "www.linkedin.com", "evillinkedin.com", "linkedin.com.evil.net", "x.com", "box.com", "a.b.x.com"]
def paths : List String := ["", "/", "/feed", "/feed/", "/feed/today", "/feedback", "/home", "/homes", "/home/x", "/messaging/"]

def redirectLines : List String := Id.run do
  let mut out := []
  for r in sites do
    let parts := r.splitOn "/"
    let site := parts.headD ""
    let rest := "/".intercalate parts.tail
    for h in hosts do
      for p in paths do
        let hit := hostMatches site.toList h.toList &&
          (parts.length == 1 || pathMatches ("/" ++ rest).toList p.toList)
        out := s!"redirect {r} {h} {if p.isEmpty then "-" else p} {hit}" :: out
  return out.reverse

def actName : Act → String
  | .toggle => "T" | .wrongFlag t => s!"W{t}" | .menu t m => s!"M{t}x{m}"

def guardLines : List String := Id.run do
  let acts : List Act := [.toggle, .wrongFlag 0, .wrongFlag 600, .menu 300 30, .menu 1500 30, .menu 100 10]
  let seqs := [[]] ++ acts.map ([·]) ++ (acts.flatMap fun a => acts.map ([a, ·])) ++
    (acts.flatMap fun a => acts.flatMap fun b => acts.map ([a, b, ·]))
  let nows : List Int := [0, 299, 300, 1799, 1800, 2099, 2100, 3299, 3300, 3301, 3600]
  let mut out := []
  for pm in [5, 30] do
    for sq in seqs do
      let g := run pm ⟨true, 0⟩ sq
      let sqS := if sq.isEmpty then "-" else ",".intercalate (sq.map actName)
      for n in nows do
        out := s!"guard {pm} {sqS} {n} {shouldCheck g n}" :: out
  return out.reverse

def closeLines : List String := Id.run do
  let ats : List Nat := [0, 1, 500, 649, 650, 651, 1000]
  let lists : List (List Nat) := [[], [0], [649], [650], [651], [1000], [100, 649], [649, 650], [700, 10], [300, 400, 500]]
  let mut out := []
  for ct in [true, false] do
    for a in ats do
      for v in [V.exposed, V.revealing] do
        for l in lists do
          let lS := if l.isEmpty then "-" else ",".intercalate (l.map toString)
          let vS := if v = .exposed then "exposed" else "revealing"
          out := s!"close {ct} {a} {vS} {lS} {shouldClose ct a v l}" :: out
  return out.reverse

/-- Parts 0-2 explicit, 3-4 revealing; part 1 has its own bar of 500. -/
def jcfg (en rn : Nat) : JCfg :=
  ⟨[0, 1, 2], [3, 4], fun p => if p = 1 then 500 else if p ≤ 2 then 450 else 550, 650, en, rn⟩

def judgeLines : List String := Id.run do
  let frames : List (List (Nat × Nat)) := [[], [(0, 449)], [(0, 450)], [(0, 700)], [(1, 480)], [(1, 520)],
    [(0, 460), (1, 520)], [(0, 460), (0, 470)], [(3, 560)], [(3, 560), (4, 600)], [(0, 460), (3, 560)], [(3, 540)]]
  let fS (f : List (Nat × Nat)) : String :=
    if f.isEmpty then "-" else "+".intercalate (f.map fun (p, sc) => s!"{p}:{sc}")
  let oS : Option V → String | some .exposed => "E" | some .revealing => "R" | none => "."
  let seqs := frames.flatMap fun a => frames.flatMap fun b => frames.map ([a, b, ·])
  let mut out := []
  for (en, rn) in [(2, 2), (1, 2), (3, 1)] do
    for sq in seqs do
      let os := jrun (jcfg en rn) (0, 0) sq
      out := s!"judge {en} {rn} {",".intercalate (sq.map fS)} {String.join (os.map oS)}" :: out
  return out.reverse

def weighLines : List String := Id.run do
  let lists : List (List (Nat × Nat)) := [[], [(0, 500)], [(3, 600)], [(0, 500), (3, 600)], [(3, 600), (4, 700), (1, 460)], [(4, 300), (2, 900)]]
  let fS (f : List (Nat × Nat)) : String :=
    if f.isEmpty then "-" else "+".intercalate (f.map fun (p, sc) => s!"{p}:{sc}")
  let mut out := []
  for b in [0, 300, 301, 1000] do
    for sc in [none, some 0, some 299, some 300, some 301, some 1000] do
      for l in lists do
        let scS := match sc with | some v => toString v | none => "-"
        out := s!"weigh {b} {scS} {fS l} {fS (weigh [3, 4] b sc l)}" :: out
  return out.reverse

def main : IO Unit := do
  for l in nightLines ++ stateLines ++ redirectLines ++ guardLines ++ closeLines ++ judgeLines ++ weighLines do IO.println l
