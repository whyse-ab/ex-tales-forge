defmodule TalesForge.Game.Chronicle.Offline do
  @moduledoc """
  The chronicle with no session, for the eval of the live free-text read
  (#974, `TalesForge.Ops.Eval.Chronicle`). Pure: no database and no Jev
  call. The eval posts the Jev request itself, with its key and its cache.
  """

  alias TalesForge.AI.Jev
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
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

  @doc """
  The command line of the `Command` that Elixir builds from the slot
  `answers` of the free `text` of `actor` on `rows`, or `"none"`
  (`Offline.Line.assemble/3`).
  """
  @spec assemble({[Chronicle.row()], String.t()}, String.t(), %{atom() => String.t() | nil}) ::
          String.t()
  defdelegate assemble(who, text, answers), to: __MODULE__.Line

  @doc """
  The command line of `/accept` or `/decline` for a short yes or no to an
  open offer, else nil (`Offline.Line.answer/3`).
  """
  @spec answer([Chronicle.row()], String.t(), String.t()) :: String.t() | nil
  defdelegate answer(rows, actor, text), to: __MODULE__.Line

  @doc """
  The command line of the slash input `input` of `actor` on `rows`
  (`Offline.Line.line/3`).
  """
  @spec line([Chronicle.row()], String.t(), String.t()) :: String.t()
  defdelegate line(rows, actor, input), to: __MODULE__.Line
end
