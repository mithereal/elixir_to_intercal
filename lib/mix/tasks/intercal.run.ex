defmodule Mix.Tasks.Intercal.Run do
  @shortdoc "Executes an INTERCAL (.i) file directly on IntercalVM or C-INTERCAL"
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, positional, _invalid} =
      OptionParser.parse(args,
        strict: [ick: :boolean, input: :string],
        aliases: [i: :input]
      )

    case positional do
      [i_path] ->
        unless File.exists?(i_path), do: Mix.raise("INTERCAL file not found: #{i_path}")

        input = Keyword.get(opts, :input, "")

        if opts[:ick] do
          {compile_out, status} = System.cmd("ick", ["-b", i_path], stderr_to_stdout: true)
          if status != 0, do: Mix.raise("ick failed:\n#{compile_out}")

          bin_path = Path.rootname(i_path)
          {run_out, _} = System.cmd(bin_path, [], input: input, stderr_to_stdout: true)
          Mix.shell().info(run_out)
          File.rm(bin_path)
        else
          output = i_path |> File.read!() |> IntercalVM.run(input)
          Mix.shell().info(output)
        end

      _ ->
        Mix.raise("Usage: mix intercal.run <program.i> [--ick] [--input str]")
    end
  end
end
