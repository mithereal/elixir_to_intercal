# Run: mix intercal examples/intercal_u32_sieve.exs --run
IO.puts("=== 32-Bit Fibonacci Sequence (> 65,535) ===")
fibs = array32(28)
fibs[0] = u32(0)
fibs[1] = u32(1)

for i <- 2..27 do
  a = fibs[i - 1]
  b = fibs[i - 2]
  fibs[i] = a + b
end

# fib(25) = 75,025 (LXXV̄XXV), fib(27) = 196,418 (C̄X̄C̄V̄MCXVIII)
IO.inspect(fibs[25])
IO.inspect(fibs[27])

IO.puts("=== Prime Sieve (up to 25) ===")
limit = 25
sieve = array(26)

for i <- 2..25 do
  sieve[i] = 1
end

p = 2
while p * p <= limit do
  if sieve[p] == 1 do
    m = p * p
    while m <= limit do
      sieve[m] = 0
      m = m + p
    end
  end
  p = p + 1
end

for n <- 2..25 do
  if sieve[n] == 1 do
    IO.inspect(n)
  end
end
