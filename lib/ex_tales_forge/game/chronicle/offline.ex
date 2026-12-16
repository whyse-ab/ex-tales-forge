defmodule TalesForge.Game.Chronicle.Offline do
  @moduledoc """
  The chronicle with no session, for the eval of the live free-text read
  (#974, `TalesForge.Ops.Eval.Chronicle`). Pure: no database and no Jev
  call. The eval posts the Jev request itself, with its key and its cache.
  """

  alias TalesForge.AI.Jev
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Start
  alias TalesForge.Game.Chronicle.Talk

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
  The Jev request of the live free-text read (`Talk.Models.read/3`) for
  `text` and `menu`, with no session: the same slot questions.
  """
  @spec pick_request(String.t(), Allowed.menu()) :: {:ok, map()} | :none
  def pick_request(text, menu),
    do: Jev.pick_request(text, Talk.Read.questions(menu), purpose: "chronicle_read")

  @doc "The command line that Elixir builds from the slot `answers` (`Talk.Read.line/2`)."
  @spec assemble(Allowed.menu(), %{atom() => String.t() | nil}) :: {:ok, String.t()} | :none
  def assemble(menu, answers), do: Talk.Read.line(menu, answers)

  @doc "`/accept` or `/decline` for a short yes or no to an open offer, else nil (`Talk.Read.answer/3`)."
  @spec answer([Chronicle.row()], String.t(), String.t()) :: String.t() | nil
  def answer(rows, actor, text), do: Talk.Read.answer(rows, actor, text)

  @doc """
  The command line of the slash input `input` of `actor` on `rows`, as
  `Talk.Read.line/2` builds it. A `/say` or `'` input is the
  `/say to <person>` line of the listener that the engine finds, or `"none"`
  when the engine refuses. Other input is its own line, in lower case.
  """
  @spec line([Chronicle.row()], String.t(), String.t()) :: String.t()
  def line(rows, actor, input) do
    with {:ok, {Commands.Say, args}} <- Commands.parse(input),
         {:said, [%{"listener" => listener} | _offer], _reply} <-
           Commands.Say.run(rows, actor, args) do
      "/say to " <> Facts.word(rows, listener)
    else
      {:refused, _reason} -> "none"
      _other -> input |> String.trim() |> String.downcase()
    end
  end
end
