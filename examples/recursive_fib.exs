defmodule RecursiveFib do
  def fib(n) do
    if n <= 1 do
      n
    else
      a = fib(n - 1)
      b = fib(n - 2)
      a + b
    end
  end

  def main do
    IO.puts("Fibonacci(12):")
    IO.inspect(fib(12))
  end
end

RecursiveFib.main()
