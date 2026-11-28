# FizzBuzz Specification

This document is the requirements specification. It is written independently
of any implementation. Each requirement has an identifier (R1.1, R2.1, ...)
that the formal artifacts, tests and reports refer to; see
[ASSURANCE_CASE.md](ASSURANCE_CASE.md) for the traceability matrix.

## R1. Classification of one number

**R1.1 Domain.** Classification is defined for every natural number `n`
(`n ∈ ℕ`). The requirement is only exercised for positive integers
`n ≥ 1` (R3); the value for `n = 0` follows from the same rule and is
`FizzBuzz`, because every integer divides `0`.

**R1.2 Result type.** The result is a value of the algebraic data type

```
Classification ::= Fizz | Buzz | FizzBuzz | Number(n)
```

and not a string. Conversion to text is R2.

**R1.3 Rule.** For every `n`:

| condition                         | result      |
|-----------------------------------|-------------|
| `3 ∣ n` and `5 ∣ n`               | `FizzBuzz`  |
| `3 ∣ n` and not `5 ∣ n`           | `Fizz`      |
| not `3 ∣ n` and `5 ∣ n`           | `Buzz`      |
| not `3 ∣ n` and not `5 ∣ n`       | `Number(n)` |

(`a ∣ b` means "`a` divides `b`".) The four conditions are exhaustive and
mutually exclusive, so the rule determines exactly one result.

**R1.4 Tag periodicity.** Forgetting the number carried by `Number`, the
*tag* (`Fizz`, `Buzz`, `FizzBuzz`, `Number`) of `n` and `n + 15` coincide,
and 15 is the least positive period. The full result is *not* periodic,
because `Number(n)` carries `n`.

## R2. Rendering

**R2.1** `Fizz`, `Buzz`, `FizzBuzz` render as the ASCII strings `Fizz`,
`Buzz`, `FizzBuzz`.

**R2.2** `Number(n)` renders as the shortest decimal representation of `n`:
ASCII digits `0`–`9`, no sign, no leading zeros, no separators.

## R3. The output sequence

**R3.1** For an input `N ≥ 0`, the output sequence has exactly `N` elements.

**R3.2** The element at position `i` (`1 ≤ i ≤ N`) is the classification of
`i`. In particular the elements are in ascending order of the number
processed, no number is processed twice, none is skipped, and no number
outside `1..N` is processed.

**R3.3 `N = 0`.** The sequence is empty.

**R3.4 Counts.** As a consequence of R1 and R3.2, among `1..N` there are
`⌊N/3⌋ − ⌊N/15⌋` Fizz, `⌊N/5⌋ − ⌊N/15⌋` Buzz, `⌊N/15⌋` FizzBuzz and
`N − ⌊N/3⌋ − ⌊N/5⌋ + ⌊N/15⌋` numbers; the four counts sum to `N`.

## R4. Command line interface

**R4.1 Invocation.** `fizzbuzz N` with exactly one argument.

**R4.2 Accepted input.** The argument must consist of one or more ASCII
digits (`[0-9]+`) and denote a value `0 ≤ N ≤ 2^64 − 1`
(`18446744073709551615`). Leading zeros are accepted (`007` means 7).

**R4.3 Output format.** On success the program writes, to standard output,
the rendering (R2) of each element of the sequence (R3), in order, each
followed by a single line feed (`\n`, U+000A). No other bytes are written:
no header, no trailing blank line, no carriage return. For `N = 0` nothing
is written. The output is ASCII.

**R4.4 Exit status.**

| situation                                | exit | stdout | stderr |
|------------------------------------------|------|--------|--------|
| success                                  | 0    | R4.3   | empty  |
| invalid input (R4.5)                     | 2    | empty  | message starting with `fizzbuzz: ` and a usage line |
| write error on standard output           | 1    | a prefix of R4.3 may have been written | message starting with `fizzbuzz: write error:` |

**R4.5 Invalid input.** All of the following are rejected with exit 2 and
nothing on standard output:

- no argument, or more than one argument;
- negative numbers (`-1`), explicit plus signs (`+3`);
- empty string, whitespace, decimal points, hexadecimal, any non-digit;
- values greater than `2^64 − 1` (the program does not wrap around).

**R4.6 Termination.** For every accepted `N` the program terminates after
writing exactly `N` lines (unless a write error occurs, R4.4). It does not
read standard input.

## R5. Machine integers

**R5.1 Correspondence.** The mathematical naturals `ℕ` of R1–R3 are
represented by unsigned 64-bit integers (`u64`). A `u64` value `x`
denotes the natural number `x` (its unsigned value). The CLI domain is
exactly the `u64` range (R4.2), so every accepted `N` and every number
`1..N` is representable.

**R5.2 Upper limit.** The largest supported `N` is `2^64 − 1`.

**R5.3 No overflow.** No arithmetic operation of the implementation may
overflow, wrap around, or panic for any input in the domain. In particular
the counter that walks through `1..N` never exceeds `N`.

**R5.4 Memory.** Producing the output must not require memory proportional
to `N` (output is streamed). The library function that returns the whole
sequence as a vector (R3) is bounded by the platform's maximum vector size
and by available memory; it is not used by the CLI.

## Non-requirements

- Performance targets, localisation, other divisors or words.
- Behaviour when standard output is closed early is only constrained by R4.4
  (exit 1); in particular it is not required to be silent.
