inductive Twig where
  | mk (kind name text : String) (inner : List Twig)

namespace Twig

def kind : Twig → String | mk k _ _ _ => k
def text : Twig → String | mk _ _ t _ => t

mutual
def names (name : String) : Twig → Bool
  | mk _ n _ inner => n == name || namesAny name inner
def namesAny (name : String) : List Twig → Bool
  | [] => false
  | n :: rest => names name n || namesAny name rest
end

end Twig

inductive Act where
  | run
  | left
  deriving DecidableEq, Repr

structure Form where
  kinds : List String
  act : Act

def forms : List Form :=
  [ { kinds := ["IfStmt"], act := .run },
    { kinds := ["CallExpr", "BinaryOperator", "CompoundAssignOperator", "NullStmt"], act := .left } ]

def Form.fits (f : Form) (n : Twig) : Bool := f.kinds.contains n.kind

def act (n : Twig) : Except String Act :=
  match forms.find? (·.fits n) with
  | some f => .ok f.act
  | none => .error s!"no rule for {n.kind} before the prelude: {n.text}"

def acts : List Twig → Except String (List (Act × Twig))
  | [] => .ok []
  | n :: rest => do
    let a ← act n
    let more ← acts rest
    .ok ((a, n) :: more)

def before (prelude : String) (ss : List Twig) : List Twig := ss.takeWhile (fun n => !n.names prelude)

def chosen (list : List (Act × Twig)) : List Twig := (list.filter (fun p => p.1 == .run)).map (·.2)

def rest (list : List (Act × Twig)) : List Twig := (list.filter (fun p => p.1 == .left)).map (·.2)

structure Made where
  run : List Twig
  left : List Twig

def start (prelude : String) (ss : List Twig) : Except String Made :=
  if ss.any (·.names prelude) then do
    let list ← acts (before prelude ss)
    .ok { run := chosen list, left := rest list }
  else .error s!"nothing calls {prelude}"

theorem act_told (n : Twig) : (∃ a, act n = .ok a) ∨ act n = .error s!"no rule for {n.kind} before the prelude: {n.text}" := by
  unfold act
  split
  · exact .inl ⟨_, rfl⟩
  · exact .inr rfl

theorem forms_apart : ∀ f ∈ forms, ∀ g ∈ forms, ∀ k ∈ f.kinds, k ∈ g.kinds → f.act = g.act := by decide

theorem before_prelude (prelude : String) (ss : List Twig) : ∀ n ∈ before prelude ss, n.names prelude = false := by
  intro n h
  have := List.all_takeWhile (p := fun n : Twig => !n.names prelude) (l := ss)
  simpa using List.all_eq_true.mp this n h

theorem before_whole (prelude : String) (ss : List Twig) : ∃ after, ss = before prelude ss ++ after ∧ ∀ n ∈ after.head?, n.names prelude = true := by
  refine ⟨ss.dropWhile (fun n => !n.names prelude), List.takeWhile_append_dropWhile.symm, ?_⟩
  intro n h
  have := List.head?_dropWhile_not (fun n : Twig => !n.names prelude) ss
  cases hd : (ss.dropWhile (fun n => !n.names prelude)).head? with
  | none => simp [hd] at h
  | some m => simp_all

theorem start_named {prelude : String} {ss : List Twig} {made} (h : start prelude ss = .ok made) : ss.any (·.names prelude) = true := by
  unfold start at h
  split at h
  · assumption
  · cases h

theorem acts_nodes {ss : List Twig} {list} (h : acts ss = .ok list) : list.map (·.2) = ss := by
  induction ss generalizing list with
  | nil => simp [acts] at h; subst h; rfl
  | cons n more ih =>
    unfold acts at h
    cases ha : act n with
    | error e => simp [ha, bind, Except.bind] at h
    | ok a =>
      cases hm : acts more with
      | error e => simp [ha, hm, bind, Except.bind] at h
      | ok l =>
        simp [ha, hm, bind, Except.bind] at h
        subst h
        simp [ih hm]

theorem chosen_order {ss : List Twig} {list} (h : acts ss = .ok list) : (chosen list).Sublist ss := by
  have := (List.filter_sublist (p := fun p : Act × Twig => p.1 == .run) (l := list)).map (·.2)
  rw [acts_nodes h] at this
  exact this

theorem nothing_lost (list : List (Act × Twig)) : (chosen list).length + (rest list).length = list.length := by
  induction list with
  | nil => rfl
  | cons p more ih =>
    obtain ⟨a, n⟩ := p
    cases a <;> simp_all [chosen, rest] <;> omega

theorem same_state {σ : Type} (step : σ → Twig → σ) (list : List (Act × Twig))
    (still : ∀ p ∈ list, p.1 = .left → ∀ s, step s p.2 = s) (s : σ) :
    (chosen list).foldl step s = (list.map (·.2)).foldl step s := by
  induction list generalizing s with
  | nil => rfl
  | cons p more ih =>
    obtain ⟨a, n⟩ := p
    have ih' := ih (fun q hq => still q (List.mem_cons_of_mem _ hq))
    cases a with
    | run => simpa [chosen] using ih' (step s n)
    | left =>
      have hs := still (.left, n) (List.mem_cons_self) rfl s
      simp only [List.map_cons, List.foldl_cons, hs]
      simpa [chosen] using ih' s

def lineOf (s : String) : Option (Nat × String × String × String) :=
  match s.splitOn "\t" with
  | [d, k, n, t] => d.toNat?.map (·, k, n, t)
  | _ => none

mutual
partial def nodesAt (depth : Nat) (lines : List (Nat × String × String × String)) : List Twig × List (Nat × String × String × String) :=
  match lines with
  | (d, k, n, t) :: more =>
    if d == depth then
      let (inner, after) := nodesAt (depth + 1) more
      let (others, last) := nodesAt depth after
      (.mk k n t inner :: others, last)
    else ([], lines)
  | [] => ([], [])
end

def readTree (text : String) : Except String (List Twig) := do
  let rows := (text.splitOn "\n").filter (· ≠ "")
  let lines ← rows.mapM fun row => match lineOf row with
    | some l => .ok l
    | none => .error s!"a line of the tree is not read: {row}"
  match nodesAt 0 lines with
  | (nodes, []) => .ok nodes
  | (_, l :: _) => .error s!"the tree is broken at {l.2.1}"

@[export rule_start]
def startText (prelude text : String) : String :=
  match readTree text >>= start prelude with
  | .error e => s!"error\t{e}"
  | .ok made => "\n".intercalate (made.run.map (s!"run\t{·.text}") ++ made.left.map (s!"left\t{·.text}"))

#print axioms act_told
#print axioms forms_apart
#print axioms before_prelude
#print axioms before_whole
#print axioms start_named
#print axioms acts_nodes
#print axioms chosen_order
#print axioms nothing_lost
#print axioms same_state
