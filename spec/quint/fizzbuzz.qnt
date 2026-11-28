// FizzBuzz Formal Methods Edition: the generation process as a state machine.
//
// Requirement traceability: SPECIFICATION.md R1 (classification),
// R3 (sequence), R5 (termination). Mapping to the Rust implementation:
//   current  <-> Generator.current
//   limit    <-> Generator.limit (N)
//   classify (this action) <-> one call of Generator::step returning Some(c)
//   finish   (this action) <-> Generator::step returning None
//   output   <-> the lines written so far (observed by the test driver)
module fizzbuzz {
  // ---------------------------------------------------------------- types
  type Classification = Fizz | Buzz | FizzBuzz | Number(int)
  type Line = { n: int, c: Classification }
  type Pending = Empty | Ready(Line)
  type Phase = Classifying | Emitting | Done

  // Upper bound on N for model checking. Every N in 0..MAX_N is explored:
  // `limit` is chosen nondeterministically in `init`.
  const MAX_N: int

  // ------------------------------------------------------ specification
  // Written with % 3 and % 5, as in SPECIFICATION.md R1.
  pure def classifySpec(n: int): Classification =
    if (n % 3 == 0 and n % 5 == 0) FizzBuzz
    else if (n % 3 == 0) Fizz
    else if (n % 5 == 0) Buzz
    else Number(n)

  // ---------------------------------------------------------------- state
  var limit: int              // N, the last number to process
  var current: int            // last number classified (0 initially)
  var pending: Pending        // classified but not yet written
  var output: List[Line]      // lines written so far, in order
  var phase: Phase
  // Ghost variables: the previous state, for two-state safety properties.
  var prevOutput: List[Line]
  var prevPhase: Phase

  // ------------------------------------------------------------- actions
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

  // Classify the next number (processing).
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

  // Write the pending classification (output).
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

  // All numbers processed: terminate.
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

  // After termination the system only stutters.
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

  action step = any { classify, emit, finish, halted }

  // ------------------------------------------------- safety invariants
  // Nothing wrongly classified is ever written.
  val correctClassification = output.indices().forall(i => output[i].c == classifySpec(output[i].n))
  // No number is written twice.
  val noDuplicates = output.indices().forall(i => output.indices().forall(j =>
    i != j implies output[i].n != output[j].n))
  // Output order never goes backwards (strictly ascending).
  val ascendingOrder = output.indices().forall(i => i > 0 implies output[i - 1].n < output[i].n)
  // Only numbers in 1..N are written.
  val inRange = output.indices().forall(i => 1 <= output[i].n and output[i].n <= limit)
  // Written lines are never modified or removed (prevOutput is a prefix).
  val outputImmutable = and {
    prevOutput.length() <= output.length(),
    prevOutput.indices().forall(i => prevOutput[i] == output[i]),
  }
  // Completion: exactly N lines, and none missing (1..N each present at its position).
  val completeOnDone = phase == Done implies and {
    output.length() == limit,
    output.indices().forall(i => output[i].n == i + 1),
  }
  // Once done, nothing changes (no transition out of Done, output frozen).
  val noTransitionAfterDone = prevPhase == Done implies (phase == Done and prevOutput == output)
  // Progress bookkeeping that ties the phases together.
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
  // Assumption (explicit): weak fairness of `step`. Without it, a behavior
  // may stutter forever before finishing, and termination does not hold.
  temporal fairness = weakFair(step, (limit, current, pending, output, phase, prevOutput, prevPhase))
  temporal termination = fairness implies eventually(phase == Done)
  temporal everyNumberOutput = fairness implies
    1.to(MAX_N).forall(k => (k <= limit implies eventually(output.length() >= k and output[k - 1].n == k)))
  // Contrast (expected to FAIL): without fairness, termination is not guaranteed.
  temporal terminationWithoutFairness = eventually(phase == Done)
}

// Instances used for model checking; see VERIFICATION_MATRIX.md for the bounds.
module fizzbuzz_small { import fizzbuzz(MAX_N = 3).* }
module fizzbuzz_15 { import fizzbuzz(MAX_N = 15).* }
module fizzbuzz_30 { import fizzbuzz(MAX_N = 30).* }
// Instance replayed against the Rust implementation by tests/model_based.
module fizzbuzz_mbt { import fizzbuzz(MAX_N = 30).* }
