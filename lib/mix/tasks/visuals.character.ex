defmodule Mix.Tasks.Visuals.Character do
  @shortdoc "Makes the turnaround sheet of an adventure character"

  @moduledoc """
  Makes a turnaround sheet (front, three-quarter and profile views on a plain
  background) of an adventure character from its data only (decision 0088).

      mix visuals.character "Elin Harrow" --dry-run
      mix visuals.character elin_harrow --adventure tin_valley --out tmp/elin.png

  Options:

    * `--adventure` - look only in this adventure.
    * `--out` - the file to write (default
      `priv/static/images/characters/<adventure>/<id>_sheet.png`).
    * `--aspect` - the aspect ratio (default `16:9`).
    * `--dry-run` - check the fields and print the prompt. No xAI call.

  A missing visual field stops the task with an alert and a non-zero exit.
  The task makes no xAI call in that case. The xAI call needs `XAI_API_KEY`.
  """

  use Mix.Task

  alias TalesForge.AI.Image
  alias TalesForge.Characters.{VisualPrompt, Visuals}

  @switches [
    adventure: :string,
    out: :string,
    aspect: :string,
    dry_run: :boolean,
    sheets_dir: :string
  ]
  @sheets_dir "priv/static/images/characters"

  @impl Mix.Task
  def run(args) do
    {opts, query} = parse!(args)
    Mix.Task.run("app.config")
    found = find!(query, opts[:adventure])
    prompt = prompt!(found)
    out = opts[:out] || sheet_path(found, opts[:sheets_dir])

    if opts[:dry_run],
      do: Mix.shell().info("Dry run. Prompt:\n#{prompt}\nOut: #{out}"),
      else: generate!(prompt, out, aspect_ratio: opts[:aspect] || "16:9")
  end

  @doc false
  @spec sheet_path(map(), String.t() | nil) :: String.t()
  def sheet_path(%{adventure: adventure, character: c}, dir \\ nil),
    do: Path.join([dir || @sheets_dir, adventure, c["id"] <> "_sheet.png"])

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

  @doc false
  @spec generate!(String.t(), String.t(), keyword()) :: :ok
  def generate!(prompt, out, opts) do
    {:ok, _} = Application.ensure_all_started(:req)

    case Image.generate(prompt, opts) do
      {:ok, image} ->
        File.mkdir_p!(Path.dirname(out))
        File.write!(out, image.bytes)
        Mix.shell().info("Wrote #{out} (#{image.mime}, #{image.elapsed_ms} ms).")

      {:error, reason} ->
        Mix.raise("Alert: the image call failed: #{inspect(reason)}")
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
