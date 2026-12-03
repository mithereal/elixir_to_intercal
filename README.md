# Esoteric Elixir Toolchain (`ElixirToBF` & `ElixirToIntercal`)

A dual-backend Elixir compiler suite, virtual machine runtime, and Mix CLI toolchain that compiles imperative subsets of Elixir into **Brainfuck (`.bf`)** and **C-INTERCAL (`.i`)**.

---

## Project Layout

```text
├── lib/
│   ├── elixir_to_bf.ex          # Elixir -> Brainfuck compiler & peephole optimizer
│   ├── bf_interpreter.ex        # O(1) jump-table Brainfuck VM with --trace debugger
│   ├── elixir_to_intercal.ex    # Full-parity Elixir -> INTERCAL compiler
│   ├── intercal_vm.ex           # Native 16/32-bit INTERCAL VM
│   └── mix/tasks/
│       ├── bf.ex                # `mix bf` compiler, .sym exporter & runner
│       ├── bf.run.ex            # `mix bf.run` direct .bf executor
│       ├── intercal.ex          # `mix intercal` compiler & runner
│       └── intercal.run.ex      # `mix intercal.run` direct .i executor
├── examples/
│   ├── fizzbuzz.exs             # Brainfuck FizzBuzz (1..20)
│   ├── bubble_sort.exs          # Brainfuck tape-array Bubble Sort
│   ├── prime_sieve.exs          # Brainfuck Sieve of Eratosthenes
│   ├── caesar_cipher.exs        # Brainfuck stdin ROT3 Caesar Cipher
│   └── intercal_showcase.exs    # INTERCAL recursion, u32, 2D arrays & abstain/reinstate
└── test/
    ├── elixir_to_bf_test.exs
    ├── examples_integration_test.exs
    ├── trace_symbols_test.exs
    └── intercal_test.exs
```

---

## Feature Comparison

| Feature | Brainfuck Backend (`ElixirToBF`) | INTERCAL Backend (`ElixirToIntercal`) |
| :--- | :--- | :--- |
| **Integer Width** | 8-bit unsigned (`0..255`) | 16-bit (`.1`) & 32-bit (`:1` via `u32/1`) |
| **Arrays** | 1D fixed-size (`array(N)`) | 1D & Multi-dimensional (`array([r, c])`, `array32(N)`) |
| **Functions** | Inlined control flow (`if/else`, `while`) | User `def` functions + full recursion (`STASH`/`RETRIEVE`) |
| **Bitwise Ops** | Arithmetic & boolean logic | Native `mingle/2` (`$`), `select/2` (`~`), `band`, `bor`, `bxor` |
| **Metaprogramming** | Peephole optimization & `.sym` maps | Runtime `label/2`, `abstain/1`, and `reinstate/1` |
| **I/O Formats** | ASCII bytes & base-10 `IO.inspect` | Turing text `IO.puts`, Roman numerals, & `WRITE IN` words |
---

## Usage

### 1. Brainfuck CLI (`mix bf` & `mix bf.run`)

```bash
# Compile and execute immediately
mix bf examples/fizzbuzz.exs --run

# Compile to .bf + .bf.sym symbol sidecar
mix bf examples/bubble_sort.exs --out bubble_sort.bf

# Compile standalone .bf without sidecar
mix bf examples/bubble_sort.exs --out bubble_sort.bf --no-sym

# Run with simulated stdin
mix bf examples/caesar_cipher.exs --run --input "Hello, Brainfuck!"

# Step-by-step memory tape trace with variable symbol map
mix bf.run bubble_sort.bf --trace --trace-limit 25
```

### 2. INTERCAL CLI (`mix intercal` & `mix intercal.run`)

```bash
# Compile and execute on the built-in IntercalVM
mix intercal examples/intercal_showcase.exs --run

# Emit C-INTERCAL (.i) file and compile/run using external `ick`
mix intercal examples/intercal_showcase.exs --out showcase.i --ick

# Execute an existing .i file directly
mix intercal.run showcase.i

# Run an .exs script with WRITE IN numeric input:bash
mix intercal adder.exs --run --input $'ONE TWO THREE\nFOUR FIVE SIX\n'

# Execute a compiled .i file with input:bash
mix intercal.run adder.i --input "SEVEN EIGHT NINE\n"
```

### 3. Programmatic API

```elixir
# Brainfuck
{bf_code, symbols} = ElixirToBF.compile_with_symbols(source, format: true)
BFInterpreter.run(bf_code, "input", trace: true, symbols: symbols)

# INTERCAL
intercal_code = ElixirToIntercal.compile(source)
IntercalVM.run(intercal_code, "ONE TWO THREE\n")
```
---

## INTERCAL Language Extensions

* **32-Bit Values & Tail-Arrays:** Wrap literals or expressions in `u32(100_000)` to allocate `:1` two-spot registers, or use `array32(N)` for `;1` 32-bit arrays. `IO.inspect/1` prints overlined Roman numerals (`V̄`, `X̄`, `C̄`, `D̄`, `M̄`).
* **Multi-Dimensional Arrays:** Allocate matrices with `grid = array([3, 3])` and access via 0-indexed `grid[r][c]`.
* **Bitwise Mingle & Select:** Interleave bits with `mingle(a, b)` (`$`) or extract masked bits with `select(a, b)` (`~`).
* **Statement Toggling:** Tag any statement with `label(:tag, stmt)` and dynamically skip or re-enable it at runtime via `abstain(:tag)` and `reinstate(:tag)`.
* **Spelled-Out Numeric Input:** `IO.gets()` compiles to `WRITE IN :var`, parsing English digit words (e.g., `"ONE TWO THREE"` $\rightarrow$ `123`).
* **Automatic Politeness:** Emits `PLEASE` on every 4th statement (`25%` ratio) to satisfy C-INTERCAL compiler politeness checks.

---

## Running the Test Suite

```bash
mix test
```
