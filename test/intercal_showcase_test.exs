defmodule IntercalShowcaseTest do
  use ExUnit.Case
  import ExUnit.CaptureIO

  test "examples/intercal_showcase.exs runs identically in Elixir and INTERCAL" do
    elixir_out = capture_io(fn -> Code.eval_file("examples/intercal_showcase.exs") end)

    expected_elixir = """
    === 1. Recursive Fibonacci (10) ===
    55
    === 2. 32-Bit Two-Spot & Tail-Array ===
    500042
    === 3. 2D Matrix + Mingle/Select ===
    14
    15
    === 4. Runtime ABSTAIN / REINSTATE ===
    1
    2
    3
    4
    """

    assert elixir_out == expected_elixir

    intercal_out =
      "examples/intercal_showcase.exs"
      |> File.read!()
      |> ElixirToIntercal.compile()
      |> IntercalVM.run()

    expected_intercal = """
    === 1. Recursive Fibonacci (10) ===
    LV
    === 2. 32-Bit Two-Spot & Tail-Array ===
    D̄XLII
    === 3. 2D Matrix + Mingle/Select ===
    XIV
    XV
    === 4. Runtime ABSTAIN / REINSTATE ===
    I
    II
    IV
    """

    assert intercal_out == expected_intercal
  end
end
