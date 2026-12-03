# ElixirToIntercal

A standalone Elixir-to-INTERCAL compiler, built-in 16/32-bit INTERCAL virtual machine (`IntercalVM`), and Mix CLI toolchain. It translates a wide imperative/recursive subset of Elixir—including standalone `.exs` modules—into valid C-INTERCAL (`.i`) source code.

---

## Features

* **Dual-Runnable `.exs` Modules:** Unwraps `defmodule` blocks and ignores native Elixir fallback stubs (`u32`, `array`, `array32`, `mingle`, `select`, `label`, `abstain`, `reinstate`) so scripts execute both directly via `elixir` and via `mix intercal`.
* **16-Bit & 32-Bit Registers:** Allocates 16-bit spots (`.1..`) by default and 32-bit two-spots (`:1..`) via `u32/1` or literals `> 65,535`.
* **1D & Multi-Dimensional Arrays:** Supports 16-bit arrays (`,1` via `array([r, c])`) and 32-bit tail-arrays (`;1` via `array32(N)`), using both `elem/2` / `put_elem/3` and `arr[i]` syntax.
* **Functions & Full Recursion:** Compiles `def` functions into INTERCAL `NEXT`/`RESUME` call frames with automatic `STASH`/`RETRIEVE` preservation of all parameters and local variables.
* **Loops, Bitwise Ops & Metaprogramming:** Supports `Enum.reduce/3` over ranges, `for`, `while`, `if/else`, native `mingle` (`$`) and `select` (`~`), and runtime `label`/`abstain`/`reinstate` statement toggling.
* **INTERCAL I/O & Politeness:** Supports spelled-out numeric `WRITE IN` (`IO.gets()`), Turing text output (`IO.puts/1`), overlined 32-bit Roman numeral output (`IO.inspect/1`), and automatic `PLEASE` politeness balancing (`25%`).

---


## Supported Elixir Syntax

| Feature | Syntax | INTERCAL Target |
| :--- | :--- | :--- |
| **16-Bit Variables** | `x = 42` | `.10 <- #42` |
| **32-Bit Variables** | `big = u32(100_000)` | `:10 <- #100000` |
| **2D & 32-Bit Arrays** | `array([2, 2])`, `array32(4)`, `elem/2`, `put_elem/3` | `,1 <- #2 BY #2`, `;1 <- #4` |
| **Functions** | `def fib(n) do ... end` | `STASH` + `NEXT FROM (lbl)` + `RESUME #1` |
| **Loops & Branches** | `Enum.reduce(0..2, ...)`, `for`, `while`, `if/else` | Labelled `NEXT` / `BRANCH_ZERO` |
| **Bitwise Ops** | `mingle(a, b)`, `select(a, b)`, `band`, `bor`, `bxor` | `:a $ :b`, `:a ~ :b` |
| **Metaprogramming** | `label(:id, stmt)`, `abstain(:id)`, `reinstate(:id)` | `(lbl) DO ...`, `DO ABSTAIN FROM (lbl)` |
| **Input & Output** | `IO.gets()`, `IO.puts("Hi")`, `IO.inspect(x)` | `WRITE IN :x`, `READ OUT ,arr`, `READ OUT :x` |

---

## Running Examples & CLI

```bash
# Run any example directly on the native Elixir VM
elixir examples/intercal_showcase.exs
elixir examples/mingle_cipher.exs
elixir examples/recursive_fib.exs
elixir examples/matrix_math.exs
elixir examples/u32_factorial.exs

# Compile to C-INTERCAL (.i) and run on the built-in IntercalVM
mix intercal examples/intercal_showcase.exs --run

# Pass spelled-out numeric input to WRITE IN (IO.gets())
mix intercal adder.exs --run --input \$'ONE TWO THREE\nFOUR FIVE SIX\n'

# Emit a .i file and compile/run with external C-INTERCAL (`ick`)
mix intercal examples/intercal_showcase.exs --out showcase.i --ick

# Execute an existing .i file directly
mix intercal.run showcase.i --input "SEVEN\n"

# Print compilation metrics (statement count, PLEASE politeness %, registers, arrays)
mix intercal examples/intercal_showcase.exs --stats
mix intercal examples/intercal_showcase.exs --stats --run
```

---

## Running Tests

```bash
mix test
```
