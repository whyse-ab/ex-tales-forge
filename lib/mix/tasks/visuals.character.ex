defmodule Mix.Tasks.Visuals.Character do
  @shortdoc "Makes the turnaround sheet of an adventure character"

  @moduledoc """
  Makes a turnaround sheet (front, three-quarter and profile views on a plain
  background) of an adventure character from its data only (decision 0088).

      mix visuals.character "Elin Harrow" --dry-run
      mix visuals.character elin_harrow --adventure tin_valley --out tmp/elin.jpg

  Options:

    * `--adventure` - look only in this adventure.
    * `--out` - the file to write (default
      `priv/static/images/characters/<adventure>/<id>_sheet.<ext>`, where
      `<ext>` matches the returned image MIME type).
    * `--aspect` - the aspect ratio (default `16:9`).
    * `--dry-run` - check the fields and print the prompt. No xAI call.

  A missing visual field stops the task with an alert and a non-zero exit.
  The task makes no xAI call in that case. The xAI call needs `XAI_API_KEY`.
  """

  use Mix.Task

  alias Mix.Tasks.Visuals.Output
  alias TalesForge.Characters.{VisualPrompt, Visuals}

  @switches [
    adventure: :string,
    out: :string,
    aspect: :string,
    dry_run: :boolean,
    sheets_dir: :string
  ]

  @impl Mix.Task
  def run(args) do
    {opts, query} = parse!(args)
    Mix.Task.run("app.config")
    found = find!(query, opts[:adventure])
    prompt = prompt!(found)
    base = Output.sheet_base_path(found, opts[:sheets_dir])

    if opts[:dry_run],
      do:
        Mix.shell().info(
          "Dry run. Prompt:\n#{prompt}\nOut: #{Output.display_out(opts[:out], base)}"
        ),
      else:
        Output.generate!(prompt, Output.target(opts[:out], base),
          aspect_ratio: opts[:aspect] || "16:9"
        )
  end

  @doc false
  @spec find!(String.t(), String.t() | nil) :: map()
  def find!(query, adventure) do
    case Visuals.find(query, adventure) do
      {:ok, found} ->
        found

      {:error, {:not_found, _}} ->
        Mix.raise("Alert: no adventure character has the id or name #{inspect(query)}.")
    end
  end

  defp parse!(args) do
    case OptionParser.parse(args, strict: @switches) do
      {opts, [query], []} ->
        {opts, query}

      _ ->
        Mix.raise(
          "Usage: mix visuals.character <name_or_id> [--adventure ID] [--out PATH] [--aspect 16:9] [--dry-run]"
        )
    end
  end

  defp prompt!(%{character: c, path: path}) do
    case VisualPrompt.turnaround(c) do
      {:ok, prompt} ->
        prompt

      {:error, {:missing_visual_fields, missing}} ->
        Mix.raise(
          "Alert: #{c["name"] || c["id"]} (#{path}) has missing visual fields: " <>
            "#{Enum.join(missing, ", ")}. Add them to the character file."
        )
    end
  end
end
