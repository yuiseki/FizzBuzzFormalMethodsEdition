// FizzBuzz Formal Methods Edition: printing 1..N as a state machine.
//
// WHY MODEL A TRIVIAL LOOP AS A STATE MACHINE?
// The Lean specification (spec/lean) says what the finished output must be.
// It says nothing about the *process* of producing it: that a line, once
// written, is never changed; that the program never stops halfway and
// reports success; that it does not keep running after it is done. These are
// properties of behaviors over time, the kind that break in real systems
// (retries that duplicate output, workers that stop early, consumers that
// see a partial result). This model states them and checks them, on a system
// small enough to understand completely.
//
// VOCABULARY
// - State variables (`var`): everything that can change. A *state* is one
//   value for each of them.
// - Initial states (`init`) and transitions (`step`): an *action* is a
//   condition on a pair (state, next state); primed names (`current'`) are
//   the next state. A *behavior* is an infinite sequence of states that
//   starts in an initial state and moves by `step`.
// - Nondeterminism (`nondet`, `any`): where the model leaves a choice open,
//   every choice is a possible behavior, and checkers explore all of them.
// - Invariant: a state predicate that must hold in every reachable state
//   (a *safety* property: "nothing bad ever happens"; violated by a finite
//   prefix of a behavior, so a counterexample is a finite trace).
// - Temporal property: a statement about whole behaviors, here *liveness*
//   ("something good eventually happens"; a counterexample is an infinite
//   behavior, shown as a loop).
//
// HOW IT IS CHECKED (scripts/stage.sh, VERIFICATION_MATRIX.md)
// - `quint run`: random simulation. Testing, not proof.
// - Apalache: translates "is there a behavior of at most k steps that
//   violates an invariant?" into an SMT formula and asks Z3. Symbolic and
//   bounded (k = 33 steps on fizzbuzz_15, which reaches every state of that
//   instance). Safety only: Quint warns that Apalache's temporal support is
//   experimental (docs/adr/0003).
// - TLC: enumerates every reachable state explicitly (all N <= 30 in
//   fizzbuzz_30) and checks invariants, deadlock freedom and the temporal
//   properties. Exhaustive for that instance, nothing beyond it.
//
// THE MODEL IS NOT THE CODE
// A correct model says nothing about the Rust implementation; a bug in the
// code would leave every check below green. The link is a test:
// tests/model_based replays traces of this model on the Rust `Generator`
// and compares states (correspondence: limit/current = Generator fields,
// `classify` = a call of `step()` returning Some, `finish` = one returning
// None, `output` = lines written). Conversely, the mutation experiment shows
// a model bug that no model checker here can see but the model-based test
// catches (Q01, tests/mutation/README.md).
module fizzbuzz {
  // ---------------------------------------------------------------- types
  type Classification = Fizz | Buzz | FizzBuzz | Number(int)
  // A written line: the number and its classification. Recording `n` (not
  // only the text) is what makes "no duplicates" and "in order" expressible.
  type Line = { n: int, c: Classification }
  // A classification computed but not yet written. Separating "classify" from
  // "emit" lets the model express a crash or stop *between* the two.
  type Pending = Empty | Ready(Line)
  type Phase = Classifying | Emitting | Done

  // Upper bound on N for model checking. Every N in 0..MAX_N is explored:
  // `limit` is chosen nondeterministically in `init` (docs/adr/0004). With a
  // fixed N the model would have a single behavior and "exhaustive" checking
  // would explore one path.
  const MAX_N: int

  // ------------------------------------------------------ specification
  // The third transcription of R1 (after Lean and Verus), written with % 3 and
  // % 5 as in SPECIFICATION.md. Quint integers are mathematical (unbounded),
  // like Lean's ℕ: the model has no overflow, by design. Overflow belongs to
  // the code and is checked there (Verus, Kani, Aeneas).
  pure def classifySpec(n: int): Classification =
    if (n % 3 == 0 and n % 5 == 0) FizzBuzz
    else if (n % 3 == 0) Fizz
    else if (n % 5 == 0) Buzz
    else Number(n)

  // ---------------------------------------------------------------- state
  var limit: int              // N, the last number to process; never changes after init
  var current: int            // last number classified (0 initially)
  var pending: Pending        // classified but not yet written
  var output: List[Line]      // lines written so far, in order
  var phase: Phase            // what the process is doing now
  // Ghost variables: copies of the previous state's output and phase. They
  // influence no action; they exist so that properties about *two*
  // consecutive states ("written lines never change", "nothing happens after
  // Done") can be stated as ordinary invariants of one state.
  var prevOutput: List[Line]
  var prevPhase: Phase

  // ------------------------------------------------------------- actions
  // Initial states: one per N in 0..MAX_N, nothing processed or written.
  action init = all {
    nondet n = 0.to(MAX_N).oneOf()
    limit' = n,
    current' = 0,
    pending' = Empty,
    output' = [],
    phase' = Classifying,
    prevOutput' = [],
    prevPhase' = Classifying,
  }

  // Classify the next number (processing). Enabled only while numbers remain;
  // this guard is the model's counterpart of the code's `current < limit`.
  action classify = all {
    phase == Classifying,
    current < limit,
    limit' = limit,
    val k = current + 1
    all {
      current' = k,
      pending' = Ready({ n: k, c: classifySpec(k) }),
      output' = output,
      phase' = Emitting,
    },
    prevOutput' = output,
    prevPhase' = phase,
  }

  // Write the pending classification (output). Appending is the only way
  // `output` grows; nothing ever rewrites it.
  action emit = all {
    phase == Emitting,
    limit' = limit,
    pending != Empty,
    output' = match pending {
      | Ready(l) => output.append(l)
      | Empty => output
    },
    current' = current,
    pending' = Empty,
    phase' = Classifying,
    prevOutput' = output,
    prevPhase' = phase,
  }

  // All numbers processed: terminate. Enabled exactly when nothing remains,
  // so the process can neither stop early nor run on.
  action finish = all {
    phase == Classifying,
    current == limit,
    limit' = limit,
    current' = current,
    pending' = pending,
    output' = output,
    phase' = Done,
    prevOutput' = output,
    prevPhase' = phase,
  }

  // After termination the system only stutters (repeats its state). Without
  // this action, Done would be a deadlock, and TLC reports deadlocks as errors.
  action halted = all {
    phase == Done,
    limit' = limit,
    current' = current,
    pending' = pending,
    output' = output,
    phase' = phase,
    prevOutput' = output,
    prevPhase' = phase,
  }

  // Every action is named: the model-based test replays traces by action name.
  action step = any { classify, emit, finish, halted }

  // ------------------------------------------------- safety invariants
  // Each invariant is one safety requirement of R3; `safety` is their
  // conjunction. Model mutants Q01-Q09 (tests/mutation) each inject a bug
  // aimed at one of these requirements.

  // Nothing wrongly classified is ever written. (It reuses classifySpec, so it
  // cannot catch a wrong classifySpec: mutant Q01.)
  val correctClassification = output.indices().forall(i => output[i].c == classifySpec(output[i].n))
  // No number is written twice.
  val noDuplicates = output.indices().forall(i => output.indices().forall(j =>
    i != j implies output[i].n != output[j].n))
  // Output order never goes backwards (strictly ascending).
  val ascendingOrder = output.indices().forall(i => i > 0 implies output[i - 1].n < output[i].n)
  // Only numbers in 1..N are written.
  val inRange = output.indices().forall(i => 1 <= output[i].n and output[i].n <= limit)
  // Written lines are never modified or removed (the previous output is a
  // prefix of the current one). Needs the ghost variable prevOutput.
  val outputImmutable = and {
    prevOutput.length() <= output.length(),
    prevOutput.indices().forall(i => prevOutput[i] == output[i]),
  }
  // Completion: exactly N lines, and none missing (k at position k).
  val completeOnDone = phase == Done implies and {
    output.length() == limit,
    output.indices().forall(i => output[i].n == i + 1),
  }
  // Once done, nothing changes (no transition out of Done, output frozen).
  val noTransitionAfterDone = prevPhase == Done implies (phase == Done and prevOutput == output)
  // Bookkeeping that ties counter, phase and output together. It is the
  // model's version of the code's invariant `current <= limit`, and it is
  // what makes the others hold inductively.
  val progressConsistent = and {
    0 <= current, current <= limit,
    phase == Emitting implies output.length() == current - 1,
    phase != Emitting implies output.length() == current,
  }

  val safety = and {
    correctClassification, noDuplicates, ascendingOrder, inRange,
    outputImmutable, completeOnDone, noTransitionAfterDone, progressConsistent,
  }

  // --------------------------------------------------------- liveness
  // Safety alone is satisfied by a process that does nothing at all: an empty
  // output violates none of the invariants above. Liveness rules that out.
  //
  // Fairness. A behavior may *stutter* (take steps that change nothing)
  // forever; that is how TLA+ and Quint model a process that is merely slow,
  // or that the scheduler never runs. Weak fairness of `step` is the
  // assumption "if `step` stays enabled, it is eventually taken". It is an
  // assumption about the environment (the program gets CPU time), stated in
  // the property rather than hidden in the checker's settings.
  temporal fairness = weakFair(step, (limit, current, pending, output, phase, prevOutput, prevPhase))
  // Under fairness, the process finishes.
  temporal termination = fairness implies eventually(phase == Done)
  // Under fairness, each k in 1..N is eventually written, at position k.
  temporal everyNumberOutput = fairness implies
    1.to(MAX_N).forall(k => (k <= limit implies eventually(output.length() >= k and output[k - 1].n == k)))
  // NEGATIVE CONTROL, expected to be VIOLATED. Termination without the
  // fairness assumption is false (the behavior that stutters in its initial
  // state forever is a counterexample; counterexamples/tlc_no_fairness.txt).
  // `make verify` fails if TLC ever reports it as holding: that would mean the
  // liveness checks are not really running, or the assumption is not needed
  // and the model is not what we think.
  temporal terminationWithoutFairness = eventually(phase == Done)
}

// Instances used for model checking; see VERIFICATION_MATRIX.md for the bounds.
module fizzbuzz_small { import fizzbuzz(MAX_N = 3).* }
module fizzbuzz_15 { import fizzbuzz(MAX_N = 15).* }
module fizzbuzz_30 { import fizzbuzz(MAX_N = 30).* }
// Instance replayed against the Rust implementation by tests/model_based.
module fizzbuzz_mbt { import fizzbuzz(MAX_N = 30).* }
