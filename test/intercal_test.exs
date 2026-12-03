defmodule IntercalTest do
  use ExUnit.Case
  import ExUnit.CaptureIO

  test "recursive function with local variables and 32-bit return" do
    source = """
    def fib(n) do
      if n <= 1 do
        n
      else
        a = fib(n - 1)
        b = fib(n - 2)
        a + b
      end
    end

    IO.inspect(fib(10))
    """

    i_code = ElixirToIntercal.compile(source)
    assert IntercalVM.run(i_code) == "LV\n"
  end

  test "32-bit u32 variables, array32 (;1), and overlined Roman numerals" do
    source = """
    big = u32(100_000)
    arr = array32(2)
    arr[0] = big * 5
    arr[1] = arr[0] + 42
    IO.inspect(arr[1])
    """

    i_code = ElixirToIntercal.compile(source)
    assert IntercalVM.run(i_code) == "D̄XLII\n"
  end

  test "abstain and reinstate toggle statements at runtime" do
    source = """
    for i <- 1..4 do
      label(:log, IO.inspect(i))
      if i == 2 do
        abstain(:log)
      end
      if i == 3 do
        reinstate(:log)
      end
    end
    """

    i_code = ElixirToIntercal.compile(source)
    assert IntercalVM.run(i_code) == "I\nII\nIV\n"
  end
  test "2D arrays, native mingle/select, and WRITE IN spelled-out input" do
    source = """
    n = IO.gets()
    grid = array([2, 2])
    grid[1][0] = mingle(3, 2)
    IO.inspect(n + grid[1][0])
    """

    i_code = ElixirToIntercal.compile(source)
    assert IntercalVM.run(i_code, "ONE TWO THREE\n") == "CXXXVII\n"
  end

  @tag :tmp_dir
  test "mix intercal and mix intercal.run tasks work with --input", %{tmp_dir: tmp_dir} do
    src_path = Path.join(tmp_dir, "adder.exs")
    i_path = Path.join(tmp_dir, "adder.i")

    File.write!(src_path, """
    a = IO.gets()
    b = IO.gets()
    IO.inspect(a + b)
    """)

    run_out =
      capture_io(fn ->
        Mix.Tasks.Intercal.run([src_path, "--out", i_path, "--run", "--input", "ONE TWO\nTHREE ZERO\n"])
      end)

    assert File.exists?(i_path)
    assert run_out =~ "XLII"

    direct_out =
      capture_io(fn ->
        Mix.Tasks.Intercal.Run.run([i_path, "--input", "FIVE\nFIVE\n"])
      end)

    assert String.trim(direct_out) == "X"
  end

  @tag :tmp_dir
  test "mix intercal --stats prints metrics and keeps politeness within 20%..33%", %{tmp_dir: tmp_dir} do
    src_path = Path.join(tmp_dir, "stats_demo.exs")

    File.write!(src_path, """
    def double(x), do: x * 2
    arr = array(3)
    arr[0] = double(21)
    IO.inspect(arr[0])
    """)

    {_code, stats} = src_path |> File.read!() |> ElixirToIntercal.compile_with_stats()
    assert stats.politeness_pct >= 20.0 and stats.politeness_pct <= 33.3
    assert stats.functions_compiled == 1
    assert stats.arrays_allocated == 1

    cli_out = capture_io(fn -> Mix.Tasks.Intercal.run([src_path, "--stats"]) end)
    assert cli_out =~ "=== INTERCAL Compilation Stats ==="
    assert cli_out =~ "#{stats.politeness_pct}% politeness"
    assert cli_out =~ "Arrays Used      : 1"
    assert cli_out =~ "Functions        : 1"
  end
end
