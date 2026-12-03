defmodule U32Factorial do
  def u32(n), do: n
  def array32(size), do: Tuple.duplicate(0, size)

  def main do
    facts = array32(13)
    facts = put_elem(facts, 0, u32(1))

    facts =
      Enum.reduce(1..12, facts, fn i, acc ->
        prev = elem(acc, i - 1)
        put_elem(acc, i, prev * i)
      end)

    IO.puts("10! (3,628,800):")
    IO.inspect(elem(facts, 10))
    IO.puts("12! (479,001,600):")
    IO.inspect(elem(facts, 12))
  end
end

U32Factorial.main()
