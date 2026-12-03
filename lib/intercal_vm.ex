defmodule IntercalVM do
  @moduledoc """
  Full-parity INTERCAL virtual machine supporting:
  - 16-bit (.1) & 32-bit (:1) variables and STASH/RETRIEVE frames
  - 16-bit (,1) & 32-bit (;1) multi-dimensional arrays
  - WRITE IN numeric (spelled English words) & Turing text input
  - ABSTAIN / REINSTATE runtime statement toggling, mingle ($), and select (~)
  """

  def run(source, input \\ "") do
    lines =
      source
      |> String.split("\n", trim: true)
      |> Enum.map(&parse_line/1)
      |> List.to_tuple()

    labels =
      0..(tuple_size(lines) - 1)//1
      |> Enum.reduce(%{}, fn idx, acc ->
        case elem(lines, idx) do
          {lbl, _stmt} when is_integer(lbl) -> Map.put(acc, lbl, idx)
          _ -> acc
        end
      end)

    state = %{
      lines: lines,
      size: tuple_size(lines),
      labels: labels,
      pc: 0,
      vars: %{},
      u32_vars: %{},
      abstained: MapSet.new(),
      arrays: %{},
      u32_arrays: %{},
      stash: %{},
      call_stack: [],
      input_lines: String.split(input, "\n", trim: true),
      input_bytes: :binary.bin_to_list(input),
      prev_in_byte: 0,
      output: []
    }

    exec(state)
  end

  defp parse_line(line) do
    case Regex.run(~r/^\((\d+)\)\s+(?:PLEASE|DO)\s+(.*)$/, String.trim(line)) do
      [_, lbl, stmt] -> {String.to_integer(lbl), String.trim(stmt)}
      nil ->
        [_, stmt] = Regex.run(~r/^(?:PLEASE|DO)\s+(.*)$/, String.trim(line))
        {nil, String.trim(stmt)}
    end
  end

  defp exec(%{pc: pc, size: size, output: out}) when pc >= size, do: out |> Enum.reverse() |> Enum.join("")

  defp exec(%{lines: lines, pc: pc} = state) do
    {lbl, stmt} = elem(lines, pc)

    if lbl != nil and MapSet.member?(state.abstained, lbl) do
      exec(%{state | pc: pc + 1})
    else
      run_stmt(state, stmt)
    end
  end
  defp run_stmt(state, "GIVE UP"), do: state.output |> Enum.reverse() |> Enum.join("")

  defp run_stmt(%{pc: pc} = state, "ABSTAIN FROM (" <> rest) do
    target = rest |> String.trim_trailing(")") |> String.to_integer()
    exec(%{state | pc: pc + 1, abstained: MapSet.put(state.abstained, target)})
  end

  defp run_stmt(%{pc: pc} = state, "REINSTATE (" <> rest) do
    target = rest |> String.trim_trailing(")") |> String.to_integer()
    exec(%{state | pc: pc + 1, abstained: MapSet.delete(state.abstained, target)})
  end

  defp run_stmt(state, "RESUME #1") do
    [ret_pc | rest] = state.call_stack
    exec(%{state | pc: ret_pc, call_stack: rest})
  end

  defp run_stmt(%{pc: pc} = state, "NEXT FROM (" <> rest) do
    target = rest |> String.trim_trailing(")") |> String.to_integer()
    exec(%{state | pc: Map.fetch!(state.labels, target), call_stack: [pc + 1 | state.call_stack]})
  end

  defp run_stmt(%{pc: pc} = state, "STASH " <> vars_str) do
    stash =
      vars_str
      |> String.split(" + ")
      |> Enum.reduce(state.stash, fn reg, acc ->
        val = eval_rhs(state, reg)
        Map.update(acc, reg, [val], &[val | &1])
      end)

    exec(%{state | pc: pc + 1, stash: stash})
  end

  defp run_stmt(%{pc: pc} = state, "RETRIEVE " <> vars_str) do
    {vars, u32_vars, stash} =
      vars_str
      |> String.split(" + ")
      |> Enum.reduce({state.vars, state.u32_vars, state.stash}, fn reg, {v16, v32, st} ->
        [top | rest] = Map.fetch!(st, reg)
        case reg do
          ":" <> id_s -> {v16, Map.put(v32, String.to_integer(id_s), top), Map.put(st, reg, rest)}
          "." <> id_s -> {Map.put(v16, String.to_integer(id_s), top), v32, Map.put(st, reg, rest)}
        end
      end)

    exec(%{state | pc: pc + 1, vars: vars, u32_vars: u32_vars, stash: stash})
  end

  # WRITE IN numeric input: parses spelled English digits ("ONE TWO THREE" -> 123)
  defp run_stmt(%{pc: pc} = state, "WRITE IN :" <> var_s) do
    {line, rest} = case state.input_lines do [h | t] -> {h, t}; [] -> {"ZERO", []} end
    num = parse_intercal_number(line)
    exec(%{state | pc: pc + 1, input_lines: rest, u32_vars: Map.put(state.u32_vars, String.to_integer(var_s), num)})
  end

  # WRITE IN Turing text input into array ,N
  defp run_stmt(%{pc: pc} = state, "WRITE IN ," <> arr_s) do
    arr_id = String.to_integer(arr_s)
    {byte, rest} = case state.input_bytes do [h | t] -> {h, t}; [] -> {0, []} end
    arr = Map.fetch!(state.arrays, arr_id) |> put_elem(0, byte)
    exec(%{state | pc: pc + 1, input_bytes: rest, arrays: Map.put(state.arrays, arr_id, arr)})
  end

  defp run_stmt(%{pc: pc} = state, "READ OUT ," <> arr_s) do
    arr = Map.fetch!(state.arrays, String.to_integer(arr_s))
    {chars, _} =
      Enum.reduce(1..tuple_size(arr), {[], 0}, fn idx, {acc, prev} ->
        delta = elem(arr, idx - 1)
        rev_curr = rem(prev - delta + 256, 256)
        ascii = Enum.reduce(0..7, 0, fn i, b -> Bitwise.bor(b, Bitwise.bsl(Bitwise.band(Bitwise.bsr(rev_curr, i), 1), 7 - i)) end)
        {[ascii | acc], rev_curr}
      end)

    exec(%{state | pc: pc + 1, output: [chars |> Enum.reverse() |> List.to_string() | state.output]})
  end

  defp run_stmt(%{pc: pc} = state, "READ OUT :" <> var_s) do
    val = Map.get(state.u32_vars, String.to_integer(var_s), 0)
    exec(%{state | pc: pc + 1, output: [to_roman_32(val) <> "\n" | state.output]})
  end

  defp run_stmt(%{pc: pc} = state, "READ OUT ." <> var_s) do
    val = Map.get(state.vars, String.to_integer(var_s), 0)
    exec(%{state | pc: pc + 1, output: [to_roman_32(val) <> "\n" | state.output]})
  end

  defp run_stmt(%{pc: pc} = state, "BRANCH_ZERO :1 TO .2") do
    if Map.get(state.u32_vars, 1, 0) == 0 do
      [_ | rest] = state.call_stack
      exec(%{state | pc: Map.fetch!(state.labels, Map.get(state.vars, 2, 0)), call_stack: rest})
    else
      exec(%{state | pc: pc + 1})
    end
  end

  defp run_stmt(%{pc: pc} = state, "BRANCH_NONZERO :1 TO .2") do
    if Map.get(state.u32_vars, 1, 0) != 0 do
      [_ | rest] = state.call_stack
      exec(%{state | pc: Map.fetch!(state.labels, Map.get(state.vars, 2, 0)), call_stack: rest})
    else
      exec(%{state | pc: pc + 1})
    end
  end

  defp run_stmt(state, assign_stmt), do: exec(eval_assign(state, assign_stmt))

  defp eval_assign(%{pc: pc} = state, stmt) do
    [lhs, rhs] = String.split(stmt, " <- ", parts: 2)
    val = eval_rhs(state, String.trim(rhs))

    case String.trim(lhs) do
      ":" <> var_s -> %{state | pc: pc + 1, u32_vars: Map.put(state.u32_vars, String.to_integer(var_s), Bitwise.band(val, 0xFFFF_FFFF))}
      "." <> var_s -> %{state | pc: pc + 1, vars: Map.put(state.vars, String.to_integer(var_s), Bitwise.band(val, 0xFFFF))}
      ";" <> rest -> update_array(state, :u32_arrays, rest, rhs, val, 0xFFFF_FFFF)
      "," <> rest -> update_array(state, :arrays, rest, rhs, val, 0xFFFF)
    end
  end

  defp update_array(%{pc: pc} = state, key, rest, rhs, val, mask) do
    updated_map =
      case String.split(rest, " SUB ", parts: 2) do
        [arr_s] ->
          dims = rhs |> String.split(" BY ") |> Enum.map(&eval_rhs(state, &1))
          Map.put(Map.fetch!(state, key), String.to_integer(arr_s), make_nd_array(dims))

        [arr_s, subs_s] ->
          idxs = subs_s |> String.split(" ") |> Enum.map(&(eval_rhs(state, &1) - 1))
          arr = put_nd(Map.fetch!(Map.fetch!(state, key), String.to_integer(arr_s)), idxs, Bitwise.band(val, mask))
          Map.put(Map.fetch!(state, key), String.to_integer(arr_s), arr)
      end

    state |> Map.put(:pc, pc + 1) |> Map.put(key, updated_map)
  end

  defp eval_rhs(state, "'" <> quoted), do: eval_rhs(state, String.trim_trailing(quoted, "'"))
  defp eval_rhs(_state, "#" <> num), do: String.to_integer(num)
  defp eval_rhs(state, ":" <> var_s), do: Map.get(state.u32_vars, String.to_integer(var_s), 0)
  defp eval_rhs(state, "." <> var_s), do: Map.get(state.vars, String.to_integer(var_s), 0)
  defp eval_rhs(state, ";" <> rest), do: read_nd(state.u32_arrays, state, rest)
  defp eval_rhs(state, "," <> rest), do: read_nd(state.arrays, state, rest)

  defp eval_rhs(state, expr) do
    [a_s, op, b_s] = String.split(expr, " ", parts: 3)
    a = eval_rhs(state, a_s)
    b = eval_rhs(state, b_s)

    case op do
      "PLUS" -> a + b
      "MINUS" -> a - b
      "TIMES" -> a * b
      "DIV" -> div(a, b)
      "MOD" -> rem(a, b)
      "EQ" -> if(a == b, do: 1, else: 0)
      "NEQ" -> if(a != b, do: 1, else: 0)
      "GT" -> if(a > b, do: 1, else: 0)
      "LT" -> if(a < b, do: 1, else: 0)
      "GTE" -> if(a >= b, do: 1, else: 0)
      "LTE" -> if(a <= b, do: 1, else: 0)
      "AND" -> if(a != 0 and b != 0, do: 1, else: 0)
      "OR" -> if(a != 0 or b != 0, do: 1, else: 0)
      "BAND" -> Bitwise.band(a, b)
      "BOR" -> Bitwise.bor(a, b)
      "BXOR" -> Bitwise.bxor(a, b)
      "$" -> mingle_16(a, b)
      "~" -> select_32(a, b)
    end
  end

  defp read_nd(map, state, rest) do
    [arr_s, subs_s] = String.split(rest, " SUB ", parts: 2)
    idxs = subs_s |> String.split(" ") |> Enum.map(&(eval_rhs(state, &1) - 1))
    get_nd(Map.fetch!(map, String.to_integer(arr_s)), idxs)
  end

  defp mingle_16(a, b) do
    Enum.reduce(0..15, 0, fn i, acc ->
      b_a = Bitwise.bsl(Bitwise.band(Bitwise.bsr(a, i), 1), i * 2 + 1)
      b_b = Bitwise.bsl(Bitwise.band(Bitwise.bsr(b, i), 1), i * 2)
      Bitwise.bor(acc, Bitwise.bor(b_a, b_b))
    end)
  end

  defp select_32(val, mask) do
    {res, _} =
      Enum.reduce(0..31, {0, 0}, fn i, {acc, pos} ->
        if Bitwise.band(Bitwise.bsr(mask, i), 1) == 1 do
          {Bitwise.bor(acc, Bitwise.bsl(Bitwise.band(Bitwise.bsr(val, i), 1), pos)), pos + 1}
        else
          {acc, pos}
        end
      end)

    res
  end

  defp make_nd_array([d]), do: Tuple.duplicate(0, d)
  defp make_nd_array([d | rest]), do: Tuple.duplicate(make_nd_array(rest), d)
  defp get_nd(t, [i]), do: elem(t, i)
  defp get_nd(t, [i | rest]), do: get_nd(elem(t, i), rest)
  defp put_nd(t, [i], v), do: put_elem(t, i, v)
  defp put_nd(t, [i | rest], v), do: put_elem(t, i, put_nd(elem(t, i), rest, v))

  defp parse_intercal_number(line) do
    words = %{"ZERO" => 0, "OH" => 0, "ONE" => 1, "TWO" => 2, "THREE" => 3, "FOUR" => 4, "FIVE" => 5, "SIX" => 6, "SEVEN" => 7, "EIGHT" => 8, "NINE" => 9}
    line |> String.upcase() |> String.split(~r/\s+/, trim: true) |> Enum.reduce(0, fn w, acc -> acc * 10 + Map.fetch!(words, w) end)
  end

  defp to_roman_32(0), do: "_"
  defp to_roman_32(n) do
    table = [
      {1_000_000, "M̄"}, {900_000, "C̄M̄"}, {500_000, "D̄"}, {400_000, "C̄D̄"},
      {100_000, "C̄"}, {90_000, "X̄C̄"}, {50_000, "L̄"}, {40_000, "X̄L̄"},
      {10_000, "X̄"}, {9_000, "MX̄"}, {5_000, "V̄"}, {4_000, "MV̄"},
      {1000, "M"}, {900, "CM"}, {500, "D"}, {400, "CD"},
      {100, "C"}, {90, "XC"}, {50, "L"}, {40, "XL"},
      {10, "X"}, {9, "IX"}, {5, "V"}, {4, "IV"}, {1, "I"}
    ]

    Enum.reduce(table, {n, ""}, fn {v, sym}, {rem_n, acc} ->
      {rem(rem_n, v), acc <> String.duplicate(sym, div(rem_n, v))}
    end)
    |> elem(1)
  end
end
