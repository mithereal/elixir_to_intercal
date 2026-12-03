defmodule IntercalShowcase do
  import Bitwise

  # Native Elixir fallbacks so `elixir examples/intercal_showcase.exs` runs standalone
  def u32(n), do: band(n, 0xFFFF_FFFF)
  def array([r, c]), do: Tuple.duplicate(Tuple.duplicate(0, c), r)
  def array32(size), do: Tuple.duplicate(0, size)
  def label(_tag, val), do: val
  def abstain(_tag), do: :ok
  def reinstate(_tag), do: :ok

  def mingle(a, b) do
    Enum.reduce(0..15, 0, fn i, acc ->
      bor(acc, bor(bsl(band(bsr(a, i), 1), i * 2 + 1), bsl(band(bsr(b, i), 1), i * 2)))
    end)
  end

  def select(val, mask) do
    {res, _} =
      Enum.reduce(0..31, {0, 0}, fn i, {acc, pos} ->
        if band(bsr(mask, i), 1) == 1,
           do: {bor(acc, bsl(band(bsr(val, i), 1), pos)), pos + 1},
           else: {acc, pos}
      end)

    res
  end

  def fib(n) do
    if n <= 1, do: n, else: fib(n - 1) + fib(n - 2)
  end

  def run do
    IO.puts("=== 1. Recursive Fibonacci (10) ===")
    IO.inspect(fib(10))

    IO.puts("=== 2. 32-Bit Two-Spot & Tail-Array ===")
    base = u32(100_000)
    big_arr = array32(2)
    big_arr = put_elem(big_arr, 0, base * 5)
    big_arr = put_elem(big_arr, 1, elem(big_arr, 0) + 42)
    IO.inspect(elem(big_arr, 1))

    IO.puts("=== 3. 2D Matrix + Mingle/Select ===")
    grid = array([2, 2])
    grid = put_elem(grid, 0, put_elem(elem(grid, 0), 0, mingle(3, 2)))
    grid = put_elem(grid, 1, put_elem(elem(grid, 1), 1, select(255, 15)))
    IO.inspect(elem(elem(grid, 0), 0))
    IO.inspect(elem(elem(grid, 1), 1))

    IO.puts("=== 4. Runtime ABSTAIN / REINSTATE ===")
    for i <- 1..4 do
      label(:step_log, IO.inspect(i))
      if i == 2, do: abstain(:step_log)
      if i == 3, do: reinstate(:step_log)
    end
  end
end

IntercalShowcase.run()
