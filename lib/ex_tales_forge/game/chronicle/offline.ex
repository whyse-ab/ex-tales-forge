defmodule TalesForge.Game.Chronicle.Offline do
  @moduledoc """
  The chronicle with no session, for the eval of the live free-text read
  (#974, `TalesForge.Ops.Eval.Chronicle`). Pure: no database and no Jev
  call. The eval posts the Jev request itself, with its key and its cache.
  """

  alias TalesForge.AI.Jev
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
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
  (`Talk.Read.command/3`, `Command.line/2`). A `/say` names its listener,
  or is `/say` when the engine refuses.
  """
  @spec assemble({[Chronicle.row()], String.t()}, String.t(), %{atom() => String.t() | nil}) ::
          String.t()
  def assemble({rows, actor}, text, answers) do
    case Talk.Read.command({rows, actor}, text, answers) do
      {:ok, command} -> said_line(rows, command) || "/say"
      _clarify_or_none -> "none"
    end
  end

  @doc """
  The command line of `/accept` or `/decline` for a short yes or no to an
  open offer, else nil (`Talk.Read.answer/3`).
  """
  @spec answer([Chronicle.row()], String.t(), String.t()) :: String.t() | nil
  def answer(rows, actor, text) do
    case Talk.Read.answer(rows, actor, text) do
      nil -> nil
      command -> Command.line(rows, command)
    end
  end

  @doc """
  The command line of the slash input `input` of `actor` on `rows`
  (`Command.line/2`). A `/say` or `'` input is the `/say to <person>` line
  of its listener, or `"none"` when the engine refuses. A clarify or an
  unknown verb is the input, trimmed and in lower case.
  """
  @spec line([Chronicle.row()], String.t(), String.t()) :: String.t()
  def line(rows, actor, input) do
    case Commands.parse({rows, actor}, input) do
      {:ok, command} -> said_line(rows, command) || "none"
      _clarify_or_error -> input |> String.trim() |> String.downcase()
    end
  end

  # The line of `command`. A `/say` names its listener
  # (`Commands.Say.listener/2`), or is nil when the engine refuses.
  defp said_line(rows, %Command{verb: :say} = command) do
    case Commands.Say.listener(rows, command) do
      {:ok, who} -> Command.line(rows, %{command | who: who})
      {:refused, _reason} -> nil
    end
  end

  defp said_line(rows, command), do: Command.line(rows, command)
end
