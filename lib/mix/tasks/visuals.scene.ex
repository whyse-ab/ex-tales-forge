defmodule Mix.Tasks.Visuals.Scene do
  @shortdoc "Makes a scene image anchored to character turnaround sheets"

  @moduledoc """
  Makes a scene image from a prompt and reference images (decision 0088).
  Each `--character` adds the turnaround sheet of that character.

      mix visuals.scene --prompt "Elin at the inn door" --out tmp/door.png --character "Elin Harrow"

  Options:

    * `--prompt` - the scene text (required).
    * `--out` - the file to write (required).
    * `--character` - an adventure character id or name. Repeat for more.
    * `--ref` - a reference image path. Repeat for more.
    * `--aspect` - the aspect ratio (default `16:9`).
    * `--dry-run` - check the references and print the plan. No xAI call.

  A character with no sheet stops the task with the command that makes it.
  """

  use Mix.Task

  alias Mix.Tasks.Visuals.Character

  @switches [
    prompt: :string,
    out: :string,
    character: :keep,
    ref: :keep,
    aspect: :string,
    dry_run: :boolean,
    sheets_dir: :string
  ]

  @impl Mix.Task
  def run(args) do
    opts = parse!(args)
    Mix.Task.run("app.config")
    refs = sheets!(opts) ++ Enum.map(Keyword.get_values(opts, :ref), &ref!/1)

    if opts[:dry_run],
      do:
        Mix.shell().info(
          "Dry run. Prompt:\n#{opts[:prompt]}\nReferences: #{Enum.join(refs, ", ")}\nOut: #{opts[:out]}"
        ),
      else:
        Character.generate!(opts[:prompt], opts[:out],
          references: refs,
          aspect_ratio: opts[:aspect] || "16:9"
        )
  end

  defp sheets!(opts) do
    for query <- Keyword.get_values(opts, :character) do
      found = Character.find!(query, nil)
      path = Character.sheet_path(found, opts[:sheets_dir])

      unless File.exists?(path),
        do:
          Mix.raise(
            "Alert: #{query} has no turnaround sheet at #{path}. Run: " <>
              "mix visuals.character #{found.character["id"]} --adventure #{found.adventure}"
          )

      path
    end
  end

  defp ref!(path) do
    if File.exists?(path),
      do: path,
      else: Mix.raise("Alert: the reference image #{path} is missing.")
  end

  defp parse!(args) do
    with {opts, [], []} <- OptionParser.parse(args, strict: @switches),
         true <- is_binary(opts[:prompt]) and is_binary(opts[:out]) do
      opts
    else
      _ ->
        Mix.raise(
          ~s(Usage: mix visuals.scene --prompt "..." --out PATH [--character NAME]... [--ref PATH]... [--dry-run])
        )
    end
  end
end
