defmodule TalesForge.Game.Chronicle.Offline do
  @moduledoc """
  The chronicle with no session, for the eval of the live free-text read
  (#974, `TalesForge.Ops.Eval.Chronicle`). Pure: no database and no Jev
  call. The eval posts the Jev request itself, with its key and its cache.
  """

  alias TalesForge.AI.Jev
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Start
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Chronicle.Talk.Read

  @typedoc "A character of a scene (`t:TalesForge.Game.Chronicle.Start.character/0`)."
  @type character :: Start.character()

  @doc """
  The chronicle rows of a scene: the starting facts of `characters` in the
  world state `world`, as for a new session (`Start.scene/2`), then `facts`.
  """
  @spec rows(map(), [character()], [map()]) :: [Chronicle.row()]
  def rows(world, characters, facts),
    do: Chronicle.rows(Start.scene(Start.Places.of(world), characters) ++ facts)

  @doc """
  The Jev request of the live free-text pick (`Talk.Models.read/3`) for
  `text` and `commands`, with no session: the same question and options.
  """
  @spec pick_request(String.t(), [String.t()]) :: {:ok, map()} | :none
  def pick_request(text, commands),
    do:
      text
      |> Jev.pick_request(elem(Read.options(commands), 0),
        question: Talk.Models.question(),
        purpose: "chronicle_read"
      )
      |> Read.relabel(commands)

  @doc """
  The command that Elixir picks before Jev for the free text `text` of
  `actor` on `rows` (`Talk.Read.answer/3`), or nil when Jev reads the text.
  """
  @spec answer([Chronicle.row()], String.t(), String.t()) :: String.t() | nil
  def answer(rows, actor, text), do: Read.answer(rows, actor, text)

  @doc """
  The catalogue line of the slash input `input` of `actor` on `rows`, as
  `Allowed.commands/3` writes it. A `/say` or `'` input is the
  `/say` line when the engine finds a listener, or `"none"` when the engine
  refuses. Other input is its own line, in lower case.
  """
  @spec line([Chronicle.row()], String.t(), String.t()) :: String.t()
  def line(rows, actor, input) do
    with {:ok, {Commands.Say, args}} <- Commands.parse(input),
         {:said, _facts, _reply} <- Commands.Say.run(rows, actor, args) do
      "/say"
    else
      {:refused, _reason} -> "none"
      _other -> input |> String.trim() |> String.downcase()
    end
  end
end
