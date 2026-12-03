defmodule MatrixMath do
  def array([rows, cols]) do
    Tuple.duplicate(Tuple.duplicate(0, cols), rows)
  end

  def main do
    grid = array([3, 3])

    grid =
      Enum.reduce(0..2, grid, fn r, g ->
        Enum.reduce(0..2, g, fn c, acc ->
          val = (r + 1) * 10 + (c + 1)
          put_elem(acc, r, put_elem(elem(acc, r), c, val))
        end)
      end)

    IO.puts("Center cell [1][1]:")
    IO.inspect(elem(elem(grid, 1), 1))
    IO.puts("Corner cell [2][2]:")
    IO.inspect(elem(elem(grid, 2), 2))
  end
end

MatrixMath.main()
