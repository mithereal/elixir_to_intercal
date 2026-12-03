defmodule IntercalExamplesTest do
  use ExUnit.Case
  import ExUnit.CaptureIO

  test "examples/mingle_cipher.exs runs identically in Elixir and INTERCAL" do
    elixir_out = capture_io(fn -> Code.eval_file("examples/mingle_cipher.exs") end)
    assert elixir_out =~ "Recovered:\n1337\n4242\n"

    intercal_out =
      "examples/mingle_cipher.exs"
      |> File.read!()
      |> ElixirToIntercal.compile()
      |> IntercalVM.run()

    assert intercal_out =~ "Recovered:\nMCCCXXXVII\nMV̄CCXLII\n"
  end

  test "examples/recursive_fib.exs runs identically in Elixir and INTERCAL" do
    elixir_out = capture_io(fn -> Code.eval_file("examples/recursive_fib.exs") end)
    assert elixir_out == "Fibonacci(12):\n144\n"

    intercal_out =
      "examples/recursive_fib.exs"
      |> File.read!()
      |> ElixirToIntercal.compile()
      |> IntercalVM.run()

    assert intercal_out == "Fibonacci(12):\nCXLIV\n"
  end

  test "examples/matrix_math.exs runs identically in Elixir and INTERCAL" do
    elixir_out = capture_io(fn -> Code.eval_file("examples/matrix_math.exs") end)
    assert elixir_out == "Center cell [1][1]:\n22\nCorner cell [2][2]:\n33\n"

    intercal_out =
      "examples/matrix_math.exs"
      |> File.read!()
      |> ElixirToIntercal.compile()
      |> IntercalVM.run()

    assert intercal_out == "Center cell [1][1]:\nXXII\nCorner cell [2][2]:\nXXXIII\n"
  end

  test "examples/u32_factorial.exs runs identically in Elixir and INTERCAL" do
    elixir_out = capture_io(fn -> Code.eval_file("examples/u32_factorial.exs") end)
    assert elixir_out == "10! (3,628,800):\n3628800\n12! (479,001,600):\n479001600\n"

    intercal_out =
      "examples/u32_factorial.exs"
      |> File.read!()
      |> ElixirToIntercal.compile()
      |> IntercalVM.run()

    assert intercal_out =~ "10! (3,628,800):\n"
    assert intercal_out =~ "12! (479,001,600):\n"
    assert intercal_out =~ "DCCC\n"
    assert intercal_out =~ "DC\n"
  end
end
