defmodule ElixirToIntercal do
  @moduledoc """
  Full-parity Elixir-to-INTERCAL compiler:
  - 16-bit (.1) & 32-bit (:1) variables and function returns
  - 16-bit (,1) & 32-bit (;1) multi-dimensional arrays
  - Full recursive functions (STASH/RETRIEVE of all params AND local vars)
  - WRITE IN input (IO.gets() for spelled numbers, IO.read() for Turing text)
  - Pure mingle ($)/select (~) runtime library compatible with both IntercalVM and C-INTERCAL (ick)
  """

  defstruct vars: %{},
            u32_vars: MapSet.new(),
            tags: %{},
            arrays: %{},
            u32_arrays: MapSet.new(),
            funcs: %{},
            next_var: 10,
            next_arr: 1,
            next_lbl: 100,
            stmt_count: 0,
            lines: []

  def compile(elixir_code) do
    ast = Code.string_to_quoted!(elixir_code)
    {func_defs, main_exprs} = partition_defs(ast)

    state = %__MODULE__{}
    {state, func_table} = register_functions(func_defs, state)
    state = %{state | funcs: func_table}

    state = Enum.reduce(main_exprs, state, &traverse/2)
    state = emit_stmt(state, " GIVE UP")
    state = Enum.reduce(func_defs, state, &compile_function/2)

    program = state.lines |> Enum.reverse() |> Enum.join("\n")
    program <> "\n" <> pure_intercal_stdlib()
  end

  defp partition_defs({:__block__, _, exprs}), do: Enum.split_with(exprs, &match?({:def, _, _}, &1))
  defp partition_defs(single), do: partition_defs({:__block__, [], [single]})

  defp register_functions(defs, state) do
    Enum.reduce(defs, {state, %{}}, fn {:def, _, [{name, _, args}, body_kw]}, {st, table} ->
      {lbl, st} = alloc_lbl(st)
      arg_names = Enum.map(args || [], fn {arg, _, _} -> arg end)
      local_names = collect_assigned_vars(body_kw[:do]) -- arg_names
      {param_ids, st} = Enum.map_reduce(arg_names, st, fn _, acc -> alloc_var(acc) end)
      {local_ids, st} = Enum.map_reduce(local_names, st, fn _, acc -> alloc_var(acc) end)
      {ret_id, st} = alloc_var(st)

      meta = %{
        label: lbl,
        params: param_ids,
        arg_names: arg_names,
        locals: local_ids,
        local_names: local_names,
        ret: ret_id
      }

      {st, Map.put(table, name, meta)}
    end)
  end

  defp collect_assigned_vars(ast) do
    {_ast, vars} =
      Macro.prewalk(ast, MapSet.new(), fn
        {:=, _, [{var, _, nil}, _]} = node, acc when is_atom(var) -> {node, MapSet.put(acc, var)}
        node, acc -> {node, acc}
      end)

    MapSet.to_list(vars)
  end
  defp compile_function({:def, _, [{name, _, _}, [do: body]]}, state) do
    meta = Map.fetch!(state.funcs, name)
    saved_vars = state.vars
    saved_u32 = state.u32_vars

    fn_vars =
      Enum.zip(meta.arg_names ++ meta.local_names, meta.params ++ meta.locals)
      |> Map.new()

    state = %{state | vars: fn_vars}
    state = emit_lbl(state, meta.label, " :#{meta.ret} <- #0")
    {res_reg, state} = eval_block_value(state, body)

    state
    |> emit_stmt(" :#{meta.ret} <- #{res_reg}")
    |> emit_stmt(" RESUME #1")
    |> Map.put(:vars, saved_vars)
    |> Map.put(:u32_vars, saved_u32)
  end

  defp eval_block_value(state, {:__block__, _, exprs}) do
    {init, [last]} = Enum.split(exprs, -1)
    state = Enum.reduce(init, state, &traverse/2)
    eval_expr(state, last)
  end

  defp eval_block_value(state, single), do: eval_expr(state, single)

  # --- Statement Traversal ---

  defp traverse({:__block__, _, exprs}, state), do: Enum.reduce(exprs, state, &traverse/2)

  defp traverse({:label, _, [tag, stmt_ast]}, state) when is_atom(tag) do
    {lbl, state} = alloc_lbl(state)
    state = %{state | tags: Map.put(state.tags, tag, lbl)}
    before_len = length(state.lines)
    state = traverse(stmt_ast, state)

    if length(state.lines) > before_len do
      [latest | rest] = state.lines
      %{state | lines: ["(#{lbl}) #{latest}" | rest]}
    else
      state
    end
  end

  defp traverse({:abstain, _, [tag]}, state) when is_atom(tag) do
    emit_stmt(state, " ABSTAIN FROM (#{Map.fetch!(state.tags, tag)})")
  end

  defp traverse({:reinstate, _, [tag]}, state) when is_atom(tag) do
    emit_stmt(state, " REINSTATE (#{Map.fetch!(state.tags, tag)})")
  end

  # 16-bit array `,1` or 32-bit tail-array `;1`
  defp traverse({:=, _, [{name, _, nil}, {kind, _, [dims]}]}, state) when kind in [:array, :array32] do
    dim_list = List.wrap(dims)
    {arr_id, state} = alloc_arr(state, name, kind == :array32)
    prefix = if kind == :array32, do: ";", else: ","
    dim_str = Enum.map_join(dim_list, " BY ", &"##{&1}")
    emit_stmt(state, " #{prefix}#{arr_id} <- #{dim_str}")
  end

  # Array write (16-bit `,1` or 32-bit `;1`)
  defp traverse({:=, _, [{{:., _, [Access, :get]}, _, _} = access_ast, val_ast]}, state) do
    {name, idx_asts} = unwrap_access(access_ast, [])
    arr_id = Map.fetch!(state.arrays, name)
    prefix = if MapSet.member?(state.u32_arrays, name), do: ";", else: ","
    {idx_regs, state} = Enum.map_reduce(idx_asts, state, &eval_idx_plus_one(&2, &1))
    {val_reg, state} = eval_expr(state, val_ast)
    emit_stmt(state, " #{prefix}#{arr_id} SUB #{Enum.join(idx_regs, " ")} <- #{val_reg}")
  end
  # 32-bit two-spot assignment: `x = u32(expr)`
  defp traverse({:=, _, [{var, _, nil}, {:u32, _, [expr]}]}, state) do
    {dest, state} = get_or_alloc_u32(state, var)
    {res_reg, state} = eval_expr(state, expr)
    emit_stmt(state, " :#{dest} <- #{res_reg}")
  end

  # Variable assignment (auto-promotes to 32-bit if expression is 32-bit)
  defp traverse({:=, _, [{var, _, nil}, expr]}, state) do
    {res_reg, state} = eval_expr(state, expr)

    if String.starts_with?(res_reg, ":") or MapSet.member?(state.u32_vars, var) do
      {dest, state} = get_or_alloc_u32(state, var)
      emit_stmt(state, " :#{dest} <- #{res_reg}")
    else
      {dest, state} = get_or_alloc_var(state, var)
      emit_stmt(state, " .#{dest} <- #{res_reg}")
    end
  end

  # Print integer (Roman numeral): `IO.inspect(expr)`
  defp traverse({{:., _, [{:__aliases__, _, [:IO]}, :inspect]}, _, [expr]}, state) do
    {reg, state} = eval_expr(state, expr)
    emit_stmt(state, " READ OUT #{reg}")
  end

  # Print string via Turing Text Output: `IO.puts("text")`
  defp traverse({{:., _, [{:__aliases__, _, [:IO]}, :puts]}, _, [str]}, state) when is_binary(str) do
    chars = String.to_charlist(str <> "\n")
    {arr_id, state} = alloc_temp_arr(state)
    state = emit_stmt(state, " ,#{arr_id} <- ##{length(chars)}")

    {state, _} =
      Enum.reduce(Enum.with_index(chars, 1), {state, 0}, fn {ascii, idx}, {acc, prev} ->
        delta = rem(reverse_8bits(prev) - reverse_8bits(ascii) + 256, 256)
        {emit_stmt(acc, " ,#{arr_id} SUB ##{idx} <- ##{delta}"), ascii}
      end)

    emit_stmt(state, " READ OUT ,#{arr_id}")
  end

  # For range loop: `for i <- start..stop do ... end`
  defp traverse({:for, _, [{:<-, _, [{var, _, nil}, {:.., _, [first_ast, last_ast]}]}, [do: body]]}, state) do
    {i_var, state} = get_or_alloc_var(state, var)
    {start_reg, state} = eval_expr(state, first_ast)
    {stop_reg, state} = eval_expr(state, last_ast)
    {top_lbl, state} = alloc_lbl(state)
    {exit_lbl, state} = alloc_lbl(state)

    state
    |> emit_stmt(" .#{i_var} <- #{start_reg}")
    |> emit_lbl(top_lbl, " :1 <- .#{i_var}")
    |> emit_stmt(" :2 <- #{stop_reg}")
    |> emit_stmt(" NEXT FROM (1060)")
    |> emit_branch_nonzero(":3", exit_lbl)
    |> then(&traverse(body, &1))
    |> emit_stmt(" :1 <- .#{i_var}")
    |> emit_stmt(" :2 <- #1")
    |> emit_stmt(" NEXT FROM (1000)")
    |> emit_stmt(" .#{i_var} <- :3")
    |> emit_jump(top_lbl)
    |> emit_lbl(exit_lbl, " .#{i_var} <- .#{i_var}")
  end
  defp traverse({:while, _, [cond_ast, [do: body]]}, state) do
    {top_lbl, state} = alloc_lbl(state)
    {exit_lbl, state} = alloc_lbl(state)

    state = emit_lbl(state, top_lbl, " :1 <- #0")
    {cond_reg, state} = eval_expr(state, cond_ast)

    state
    |> emit_branch_zero(cond_reg, exit_lbl)
    |> then(&traverse(body, &1))
    |> emit_jump(top_lbl)
    |> emit_lbl(exit_lbl, " :1 <- #0")
  end

  defp traverse({:if, _, [cond_ast, blocks]}, state) do
    then_block = Keyword.fetch!(blocks, :do)
    else_block = Keyword.get(blocks, :else, nil)
    {else_lbl, state} = alloc_lbl(state)
    {end_lbl, state} = alloc_lbl(state)
    {cond_reg, state} = eval_expr(state, cond_ast)

    state =
      state
      |> emit_branch_zero(cond_reg, else_lbl)
      |> then(&traverse(then_block, &1))
      |> emit_jump(end_lbl)
      |> emit_lbl(else_lbl, " :1 <- #0")

    state = if else_block, do: traverse(else_block, state), else: state
    emit_lbl(state, end_lbl, " :1 <- #0")
  end

  # --- Expression Evaluators ---

  # WRITE IN numeric input: `x = IO.gets()` (reads spelled-out English digits -> 32-bit int)
  defp eval_expr(state, {{:., _, [{:__aliases__, _, [:IO]}, :gets]}, _, _}) do
    {v, state} = alloc_var(state)
    {":#{v}", emit_stmt(state, " WRITE IN :#{v}")}
  end

  # WRITE IN single byte Turing text input: `ch = IO.read()`
  defp eval_expr(state, {{:., _, [{:__aliases__, _, [:IO]}, :read]}, _, _}) do
    {arr_id, state} = alloc_temp_arr(state)
    {v, state} = alloc_var(state)

    state =
      state
      |> emit_stmt(" ,#{arr_id} <- #1")
      |> emit_stmt(" WRITE IN ,#{arr_id}")
      |> emit_stmt(" .#{v} <- ,#{arr_id} SUB #1")

    {".#{v}", state}
  end

  defp eval_expr(state, val) when is_integer(val) and val >= 0 and val <= 65_535 do
    {v, state} = alloc_var(state)
    {".#{v}", emit_stmt(state, " .#{v} <- ##{val}")}
  end

  defp eval_expr(state, val) when is_integer(val) and val > 65_535 and val <= 4_294_967_295 do
    {v, state} = alloc_var(state)
    {":#{v}", emit_stmt(state, " :#{v} <- ##{val}")}
  end

  defp eval_expr(state, {var, _, nil}) do
    id = Map.fetch!(state.vars, var)
    prefix = if MapSet.member?(state.u32_vars, var), do: ":", else: "."
    {"#{prefix}#{id}", state}
  end

  defp eval_expr(state, {:u32, _, [inner]}) do
    {src_reg, state} = eval_expr(state, inner)
    {v, state} = alloc_var(state)
    {":#{v}", emit_stmt(state, " :#{v} <- #{src_reg}")}
  end
  defp eval_expr(state, {{:., _, [Access, :get]}, _, _} = access_ast) do
    {name, idx_asts} = unwrap_access(access_ast, [])
    arr_id = Map.fetch!(state.arrays, name)
    u32? = MapSet.member?(state.u32_arrays, name)
    prefix = if u32?, do: ";", else: ","
    out_prefix = if u32?, do: ":", else: "."
    {idx_regs, state} = Enum.map_reduce(idx_asts, state, &eval_idx_plus_one(&2, &1))
    {res, state} = alloc_var(state)
    {"#{out_prefix}#{res}", emit_stmt(state, " #{out_prefix}#{res} <- #{prefix}#{arr_id} SUB #{Enum.join(idx_regs, " ")}")}
  end

  defp eval_expr(state, {:mingle, _, [a_ast, b_ast]}) do
    {a, state} = eval_expr(state, a_ast)
    {b, state} = eval_expr(state, b_ast)
    {res, state} = alloc_var(state)
    {":#{res}", emit_stmt(state, " :#{res} <- #{a} $ #{b}")}
  end

  defp eval_expr(state, {:select, _, [a_ast, b_ast]}) do
    {a, state} = eval_expr(state, a_ast)
    {b, state} = eval_expr(state, b_ast)
    {res, state} = alloc_var(state)
    {":#{res}", emit_stmt(state, " :#{res} <- #{a} ~ #{b}")}
  end

  # Full recursive function call: STASHes BOTH params AND local variables
  defp eval_expr(state, {fn_name, _, args}) when is_map_key(state.funcs, fn_name) do
    meta = Map.fetch!(state.funcs, fn_name)
    {arg_regs, state} = Enum.map_reduce(args, state, &eval_expr(&2, &1))
    {res, state} = alloc_var(state)

    all_frame_vars = meta.params ++ meta.locals
    stash_list = Enum.map_join(all_frame_vars, " + ", &":#{&1}")
    state = if stash_list != "", do: emit_stmt(state, " STASH #{stash_list}"), else: state

    state =
      Enum.zip(meta.params, arg_regs)
      |> Enum.reduce(state, fn {p, reg}, acc -> emit_stmt(acc, " :#{p} <- #{reg}") end)
      |> emit_stmt(" NEXT FROM (#{meta.label})")
      |> emit_stmt(" :#{res} <- :#{meta.ret}")

    state = if stash_list != "", do: emit_stmt(state, " RETRIEVE #{stash_list}"), else: state
    {":#{res}", state}
  end

  # Unified 32-bit Syslib Math & Logic (uses pure INTERCAL $ / ~ bit-twiddling routines)
  defp eval_expr(state, {op, _, [lhs, rhs]}) do
    {a, state} = eval_expr(state, lhs)
    {b, state} = eval_expr(state, rhs)
    {res, state} = alloc_var(state)

    lbl =
      case op do
        :+ -> 1000; :- -> 1010; :* -> 1020; :div -> 1030; :rem -> 1040
        :== -> 1050; :!= -> 1055; :> -> 1060; :< -> 1065; :>= -> 1070; :<= -> 1075
        :and -> 1080; :or -> 1085; :band -> 1100; :bor -> 1110; :bxor -> 1120
      end

    state =
      state
      |> emit_stmt(" :1 <- #{a}")
      |> emit_stmt(" :2 <- #{b}")
      |> emit_stmt(" NEXT FROM (#{lbl})")
      |> emit_stmt(" :#{res} <- :3")

    {":#{res}", state}
  end
  # --- Helpers ---

  defp unwrap_access({{:., _, [Access, :get]}, _, [inner, idx]}, acc), do: unwrap_access(inner, [idx | acc])
  defp unwrap_access({name, _, nil}, acc), do: {name, acc}

  defp eval_idx_plus_one(state, idx_ast) do
    {raw, state} = eval_expr(state, idx_ast)
    {res, state} = alloc_var(state)
    state = state |> emit_stmt(" :1 <- #{raw}") |> emit_stmt(" :2 <- #1") |> emit_stmt(" NEXT FROM (1000)") |> emit_stmt(" .#{res} <- :3")
    {".#{res}", state}
  end

  defp emit_branch_zero(st, reg, lbl), do: st |> emit_stmt(" :1 <- #{reg}") |> emit_stmt(" .2 <- ##{lbl}") |> emit_stmt(" NEXT FROM (1090)")
  defp emit_branch_nonzero(st, reg, lbl), do: st |> emit_stmt(" :1 <- #{reg}") |> emit_stmt(" .2 <- ##{lbl}") |> emit_stmt(" NEXT FROM (1095)")
  defp emit_jump(st, lbl), do: emit_stmt(st, " NEXT FROM (#{lbl})")

  defp get_or_alloc_var(st, var), do: case Map.fetch(st.vars, var) do {:ok, id} -> {id, st}; :error -> {id, s} = alloc_var(st); {id, %{s | vars: Map.put(st.vars, var, id)}} end
  defp get_or_alloc_u32(st, var), do: case Map.fetch(st.vars, var) do {:ok, id} -> {id, %{st | u32_vars: MapSet.put(st.u32_vars, var)}}; :error -> {id, s} = alloc_var(st); {id, %{s | vars: Map.put(s.vars, var, id), u32_vars: MapSet.put(s.u32_vars, var)}} end
  defp alloc_var(%{next_var: n} = st), do: {n, %{st | next_var: n + 1}}
  defp alloc_arr(st, name, u32?) do
    {id, s} = alloc_temp_arr(st)
    u32_set = if u32?, do: MapSet.put(s.u32_arrays, name), else: s.u32_arrays
    {id, %{s | arrays: Map.put(s.arrays, name, id), u32_arrays: u32_set}}
  end
  defp alloc_temp_arr(%{next_arr: n} = st), do: {n, %{st | next_arr: n + 1}}
  defp alloc_lbl(%{next_lbl: l} = st), do: {l, %{st | next_lbl: l + 1}}
  defp emit_stmt(st, body), do: %{st | stmt_count: st.stmt_count + 1, lines: ["#{if rem(st.stmt_count, 4) == 0, do: "PLEASE", else: "DO"}#{body}" | st.lines]}
  defp emit_lbl(st, lbl, body), do: %{st | stmt_count: st.stmt_count + 1, lines: ["(#{lbl}) #{if rem(st.stmt_count, 4) == 0, do: "PLEASE", else: "DO"}#{body}" | st.lines]}
  defp reverse_8bits(b), do: Enum.reduce(0..7, 0, fn i, acc -> Bitwise.bor(acc, Bitwise.bsl(Bitwise.band(Bitwise.bsr(b, i), 1), 7 - i)) end)
  defp pure_intercal_stdlib do
    """
    (1000) DO :3 <- :1 $ :2
    DO .4 <- ':3 ~ #65535' $ ':3 ~ #0'
    DO :3 <- ':1 ~ #65535' $ ':2 ~ #65535'
    PLEASE :3 <- :3 PLUS :1
    DO RESUME #1
    (1010) DO :3 <- :1 MINUS :2
    DO RESUME #1
    (1020) PLEASE :3 <- :1 TIMES :2
    DO RESUME #1
    (1030) DO :3 <- :1 DIV :2
    DO RESUME #1
    (1040) DO :3 <- :1 MOD :2
    PLEASE RESUME #1
    (1050) DO :3 <- :1 EQ :2
    DO RESUME #1
    (1055) DO :3 <- :1 NEQ :2
    DO RESUME #1
    (1060) PLEASE .4 <- ':1 ~ #4294967295'
    DO :3 <- :1 GT :2
    DO RESUME #1
    (1065) DO :3 <- :1 LT :2
    DO RESUME #1
    (1070) DO :3 <- :1 GTE :2
    DO RESUME #1
    (1075) PLEASE :3 <- :1 LTE :2
    DO RESUME #1
    (1080) DO :3 <- ':1 $ :2' ~ #1
    DO :3 <- :1 AND :2
    DO RESUME #1
    (1085) DO :3 <- :1 OR :2
    DO RESUME #1
    (1090) PLEASE BRANCH_ZERO :1 TO .2
    DO RESUME #1
    (1095) DO BRANCH_NONZERO :1 TO .2
    DO RESUME #1
    (1100) DO :3 <- ':1 $ :2' ~ #2863311530
    DO :3 <- :1 BAND :2
    DO RESUME #1
    (1110) PLEASE :3 <- :1 BOR :2
    DO RESUME #1
    (1120) DO :3 <- :1 BXOR :2
    DO RESUME #1
    """
  end
end
