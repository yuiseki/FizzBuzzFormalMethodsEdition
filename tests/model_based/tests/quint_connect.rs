//! Model-based testing: traces generated from `spec/quint/fizzbuzz.qnt` are
//! replayed against the Rust implementation, and after every step the
//! observable state of the implementation is compared with the model state.
//!
//! # Why this test exists when both sides are verified
//!
//! TLC and Apalache check the *model*; Verus, Kani and Aeneas check the
//! *code*. Nothing in either half says the two describe the same system. A
//! perfectly verified model of the wrong process, or verified code that
//! implements a different protocol than the model, would leave every check
//! green. This test is the bridge, and it is a test: it covers the traces it
//! replays (300 random traces, N ≤ 30, see `scripts/stage.sh`), not all of them.
//!
//! The bridge works in both directions, as the mutation experiment shows
//! (`tests/mutation/README.md`): it catches implementation bugs in
//! `Generator` (the model says the right thing, the code does not), and it
//! catches the model bug Q01 (Fizz and Buzz swapped in the model's own
//! `classifySpec`), which no model checker can see because the model's
//! invariants use that same function. It does not see bugs in parts of the
//! code it does not drive, such as `sequence()` (mutants M06–M08).
//!
//! Correspondence (model variable <- implementation observation):
//!   limit   <- Generator.limit
//!   current <- Generator.current
//!   pending <- the classification returned by the last `step()` not yet written
//!   output  <- the lines written so far, as (n, classification) pairs
//!   phase   <- Classifying / Emitting / Done, driven by what `step()` returned
//! The ghost variables `prevOutput` and `prevPhase` exist only to state
//! two-state properties in the model and are not compared.
//!
//! The model's `classify` action is matched to one `Generator::step()` call
//! returning `Some`; `finish` to a call returning `None`. The number carried
//! by a written line is taken from the generator's `current`, i.e. from the
//! implementation, not from the model.
use fizzbuzz::{Classification, Generator};
use quint_connect::*;
use serde::Deserialize;

#[derive(Eq, PartialEq, Deserialize, Debug, Clone)]
#[serde(tag = "tag", content = "value")]
enum QClassification {
    Fizz,
    Buzz,
    FizzBuzz,
    Number(u64),
}

impl From<Classification> for QClassification {
    fn from(c: Classification) -> Self {
        match c {
            Classification::Fizz => QClassification::Fizz,
            Classification::Buzz => QClassification::Buzz,
            Classification::FizzBuzz => QClassification::FizzBuzz,
            Classification::Number(n) => QClassification::Number(n),
        }
    }
}

#[derive(Eq, PartialEq, Deserialize, Debug, Clone)]
struct Line {
    n: u64,
    c: QClassification,
}

#[derive(Eq, PartialEq, Deserialize, Debug, Clone)]
#[serde(tag = "tag", content = "value")]
enum Pending {
    Empty,
    Ready(Line),
}

#[derive(Eq, PartialEq, Deserialize, Debug, Clone, Copy)]
#[serde(tag = "tag")]
enum Phase {
    Classifying,
    Emitting,
    Done,
}

// Variables of the flattened instance `fizzbuzz_mbt` carry its module path.
#[derive(Eq, PartialEq, Deserialize, Debug)]
struct ObservableState {
    #[serde(rename = "fizzbuzz_mbt::fizzbuzz::limit")]
    limit: u64,
    #[serde(rename = "fizzbuzz_mbt::fizzbuzz::current")]
    current: u64,
    #[serde(rename = "fizzbuzz_mbt::fizzbuzz::pending")]
    pending: Pending,
    #[serde(rename = "fizzbuzz_mbt::fizzbuzz::output")]
    output: Vec<Line>,
    #[serde(rename = "fizzbuzz_mbt::fizzbuzz::phase")]
    phase: Phase,
}

struct FizzBuzzDriver {
    gen: Generator,
    pending: Pending,
    output: Vec<Line>,
    phase: Phase,
}

impl Default for FizzBuzzDriver {
    fn default() -> Self {
        FizzBuzzDriver {
            gen: Generator::new(0),
            pending: Pending::Empty,
            output: Vec::new(),
            phase: Phase::Classifying,
        }
    }
}

impl State<FizzBuzzDriver> for ObservableState {
    fn from_driver(d: &FizzBuzzDriver) -> Result<Self> {
        Ok(ObservableState {
            limit: d.gen.limit,
            current: d.gen.current,
            pending: d.pending.clone(),
            output: d.output.clone(),
            phase: d.phase,
        })
    }
}

impl Driver for FizzBuzzDriver {
    type State = ObservableState;

    fn step(&mut self, step: &Step) -> Result {
        switch!(step {
            init(n: u64) => {
                *self = FizzBuzzDriver { gen: Generator::new(n), ..FizzBuzzDriver::default() };
            },
            classify => {
                let c = self.gen.step().expect("model says a number remains, implementation stopped");
                self.pending = Pending::Ready(Line { n: self.gen.current, c: c.into() });
                self.phase = Phase::Emitting;
            },
            emit => {
                if let Pending::Ready(line) = std::mem::replace(&mut self.pending, Pending::Empty) {
                    self.output.push(line);
                }
                self.phase = Phase::Classifying;
            },
            finish => {
                assert_eq!(self.gen.step(), None, "model says done, implementation produced more");
                self.phase = Phase::Done;
            },
            halted => {
                assert_eq!(self.gen.step(), None, "implementation resumed after completion");
            }
        })
    }
}

/// Random simulation traces of instance `fizzbuzz_mbt`: every N in 0..=30
/// is a possible initial choice; each trace runs to completion and stutters.
/// quint-connect runs the Quint simulator (`quint run`) to generate the
/// traces, then calls `FizzBuzzDriver::step` once per trace step, passing the
/// action name and its nondeterministic choices (here, `n` of `init`).
#[quint_run(
    spec = "../../spec/quint/fizzbuzz.qnt",
    main = "fizzbuzz_mbt",
    max_samples = 300,
    max_steps = 70
)]
fn replay_simulation_traces() -> impl Driver {
    FizzBuzzDriver::default()
}
