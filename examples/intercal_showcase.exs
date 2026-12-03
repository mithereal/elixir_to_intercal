# Run: mix intercal examples/intercal_showcase.exs --run
def fib(n) do
  if n <= 1 do
    n
  else
    a = fib(n - 1)
    b = fib(n - 2)
    a + b
  end
end

IO.puts("=== 1. Recursive Fibonacci (10) ===")
IO.inspect(fib(10))

IO.puts("=== 2. 32-Bit Two-Spot & Tail-Array ===")
base = u32(100_000)
big_arr = array32(2)
big_arr[0] = base * 5
big_arr[1] = big_arr[0] + 42
IO.inspect(big_arr[1])

IO.puts("=== 3. 2D Matrix + Mingle/Select ===")
grid = array([2, 2])
grid[0][0] = mingle(3, 2)
grid[1][1] = select(255, 15)
IO.inspect(grid[0][0])
IO.inspect(grid[1][1])

IO.puts("=== 4. Runtime ABSTAIN / REINSTATE ===")
for i <- 1..4 do
  label(:step_log, IO.inspect(i))

  if i == 2 do
    abstain(:step_log)
  end

  if i == 3 do
    reinstate(:step_log)
  end
end
