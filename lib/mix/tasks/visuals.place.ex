defmodule Mix.Tasks.Visuals.Place do
  @shortdoc "Makes the establishing image of an adventure place"

  @moduledoc """
  Makes the establishing image of a place from its data and grid (decision 0091).
  The prompt comes from `TalesForge.World.VisualPrompt.place/2`.

      mix visuals.place tin_valley valley_inn --out tmp/inn.jpg

  Options:

    * `--out` - the file to write (default
      `priv/static/images/places/<adventure>/<place_id>.<ext>`, where `<ext>`
      matches the returned image MIME type).
    * `--z` - the grid level (default `0`).
    * `--aspect` - the aspect ratio (default `16:9`).

  A missing visual field stops the task with an alert. The xAI call needs `XAI_API_KEY`.
  """

  use Mix.Task

  alias Mix.Tasks.Visuals.Output
  alias TalesForge.World
  alias TalesForge.World.VisualPrompt

  @switches [out: :string, z: :integer, aspect: :string, places_dir: :string]
  @places_dir "priv/static/images/places"

  @impl Mix.Task
  def run(args) do
    {opts, adventure, place_id} = parse!(args)
    Mix.Task.run("app.config")
    base = Path.join([opts[:places_dir] || @places_dir, adventure, place_id])

    adventure
    |> prompt!(place_id, opts[:z] || 0)
    |> Output.generate!(Output.target(opts[:out], base), aspect_ratio: opts[:aspect] || "16:9")
  end

  defp prompt!(adventure, place_id, z) do
    grid = adventure |> World.grids() |> World.place_grid(place_id, z)

    case VisualPrompt.place(place!(adventure, place_id), grid) do
      {:ok, prompt} ->
        prompt

      {:error, {:missing_visual_fields, fields}} ->
        Mix.raise("Alert: the place #{place_id} has no #{Enum.join(fields, ", ")}.")
    end
  end

  defp place!(adventure, place_id) do
    case Map.fetch(World.pack(adventure, []).locations, place_id) do
      {:ok, place} -> place
      :error -> Mix.raise("Alert: #{adventure} has no place #{place_id}.")
    end
  end

  defp parse!(args) do
    case OptionParser.parse(args, strict: @switches) do
      {opts, [adventure, place_id], []} ->
        {opts, adventure, place_id}

      _ ->
        Mix.raise("Usage: mix visuals.place <adventure> <place_id> [--out PATH] [--z LEVEL]")
    end
  end
end
