defmodule Mix.Tasks.Character.Talk do
  @shortdoc "Talks directly to a character in a scene (#1218)"

  @moduledoc """
  Talks directly to a character in a scene through the real character voice
  call (`TalesForge.Ops.CharacterTalk`).

      mix character.talk <adventure> <character_slug> [options]
      mix character.talk --scene <path.json> [options]

  The first form is interactive: it reads player lines from stdin until
  `/quit` or the end of input, and prints the character's reply after each
  line. The second form runs every turn of a JSON scene file in order and
  prints a Markdown transcript.

  ## Options

    * `--place` — the place id of the scene (default: where the character starts).
    * `--trust` — the character's relationship score toward the player.
    * `--items` — comma list of item ids that lie in the scene place.
    * `--witnesses` — comma list of character slugs that are also at the place.
      With this option, only the witnesses, the player and the character are there.
    * `--known` — the character knows the player's name.
    * `--player-name` — the player's name.
    * `--player-sex` — `female` or `male`.
    * `--show-prompt` — prints the assembled character voice prompt before each call.
    * `--dry-run` — builds the scene and prints the assembled prompt of each
      turn, and calls no LLM.
    * `--scene` — the JSON scene file of the scripted runner.
    * `--out` — writes the Markdown transcript to this file.
  """

  use Mix.Task

  alias TalesForge.Ops.CharacterTalk

  @switches [
    place: :string,
    trust: :integer,
    items: :string,
    witnesses: :string,
    known: :boolean,
    player_name: :string,
    player_sex: :string,
    show_prompt: :boolean,
    dry_run: :boolean,
    scene: :string,
    out: :string
  ]

  @impl Mix.Task
  def run(args) do
    {opts, rest, invalid} = OptionParser.parse(args, strict: @switches)
    Mix.Task.run("app.start")

    result =
      cond do
        invalid != [] ->
          {:error, "unknown option #{invalid |> Enum.map(&elem(&1, 0)) |> Enum.join(", ")}"}

        opts[:scene] ->
          scripted(opts)

        true ->
          interactive(opts, rest)
      end

    case result do
      :ok -> :ok
      {:error, message} -> Mix.raise(message)
    end
  end

  defp scripted(opts) do
    with {:ok, scene} <- CharacterTalk.read_scene(opts[:scene]),
         {:ok, exchanges} <- CharacterTalk.run_file(opts[:scene], run_opts(opts)) do
      unless opts[:dry_run], do: output(opts, CharacterTalk.markdown(scene, exchanges))
      :ok
    end
  end

  defp output(opts, text) do
    case opts[:out] do
      nil -> IO.write(text)
      path -> File.write!(path, text)
    end
  end

  defp interactive(opts, [adventure, character | _rest]) do
    scene =
      opts
      |> Keyword.take([:place, :trust, :known, :player_name, :player_sex])
      |> Map.new()
      |> Map.merge(%{adventure: adventure, character: character})
      |> put_list(:items, opts[:items])
      |> put_list(:witnesses, opts[:witnesses])

    case CharacterTalk.repl(scene, &read_line/0, run_opts(opts)) do
      {:ok, _exchanges} -> :ok
      error -> error
    end
  end

  defp interactive(_opts, _rest),
    do:
      {:error,
       "usage: mix character.talk <adventure> <character_slug> [options], or --scene <path.json>"}

  defp put_list(scene, _key, nil), do: scene

  defp put_list(scene, key, text),
    do: Map.put(scene, key, text |> String.split(",", trim: true) |> Enum.map(&String.trim/1))

  defp read_line do
    case IO.gets("") do
      :eof -> :eof
      {:error, _reason} -> :eof
      line -> line
    end
  end

  defp run_opts(opts), do: Keyword.take(opts, [:show_prompt, :dry_run])
end
