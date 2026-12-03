defmodule Mix.Tasks.Intercal do
  @shortdoc "Compiles an Elixir subset file to INTERCAL (.i) and optionally runs it"
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, positional, _invalid} =
      OptionParser.parse(args,
        strict: [out: :string, run: :boolean, ick: :boolean, input: :string],
        aliases: [o: :out, r: :run, i: :input]
      )

    case positional do
      [file_path] ->
        unless File.exists?(file_path), do: Mix.raise("File not found: #{file_path}")

        intercal_code = file_path |> File.read!() |> ElixirToIntercal.compile()
        input = Keyword.get(opts, :input, "")

        if out_path = opts[:out] do
          File.write!(out_path, intercal_code <> "\n")
          Mix.shell().info("Wrote INTERCAL source to #{out_path}")
        else
          unless opts[:run] || opts[:ick], do: Mix.shell().info(intercal_code)
        end

        cond do
          opts[:ick] ->
            run_with_ick!(intercal_code, opts[:out], input)

          opts[:run] ->
            output = IntercalVM.run(intercal_code, input)
            Mix.shell().info("\n--- Output ---")
            Mix.shell().info(output)

          true ->
            :ok
        end

      _ ->
        Mix.raise("Usage: mix intercal <file.exs> [--out file.i] [--run] [--ick] [--input str]")
    end
  end

  defp run_with_ick!(intercal_code, existing_out, input) do
    {i_path, cleanup?} =
      if existing_out do
        {existing_out, false}
      else
        tmp = Path.join(System.tmp_dir!(), "intercal_#{System.unique_integer([:positive])}.i")
        File.write!(tmp, intercal_code <> "\n")
        {tmp, true}
      end

    {compile_out, status} = System.cmd("ick", ["-b", i_path], stderr_to_stdout: true)
    if status != 0, do: Mix.raise("ick compilation failed:\n#{compile_out}")

    bin_path = Path.rootname(i_path)
    {run_out, _} = System.cmd(bin_path, [], input: input, stderr_to_stdout: true)
    Mix.shell().info("\n--- C-INTERCAL (ick) Output ---")
    Mix.shell().info(run_out)

    if cleanup?, do: File.rm(i_path)
    File.rm(bin_path)
  end
end
