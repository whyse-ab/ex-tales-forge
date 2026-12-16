defmodule TalesForge.Game.Chronicle.Offline.Line do
  @moduledoc """
  The command lines that the eval compares with the gold lines
  (`TalesForge.Game.Chronicle.Offline`): the eval rules on top of
  `Command.line/2`. A `/say` names its listener. Words to the room name
  the person who answers, or are `/say` when the room answers as a group
  (#1010). A refused `/say` is `"none"`, or `/say` for a free-text read. A clarify or
  an unknown verb is the input, trimmed and in lower case. Pure.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Talk

  @doc """
  The command line of the `Command` that Elixir builds from the slot
  `answers` of the free `text` of `actor` on `rows`, or `"none"`
  (`Talk.Read.command/3`).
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

  @doc "The command line of the slash input `input` of `actor` on `rows`."
  @spec line([Chronicle.row()], String.t(), String.t()) :: String.t()
  def line(rows, actor, input) do
    case Commands.parse({rows, actor}, input) do
      {:ok, command} -> said_line(rows, command) || "none"
      _clarify_or_error -> input |> String.trim() |> String.downcase()
    end
  end

  # The line of `command`. A `/say` names its listener
  # (`Commands.Listener.of/2`), or is nil when the engine refuses.
  defp said_line(rows, %Command{verb: :say} = command) do
    case Commands.Listener.of(rows, command) do
      {:refused, _reason} -> nil
      {_to, who} -> Command.line(rows, %{command | who: who})
    end
  end

  defp said_line(rows, command), do: Command.line(rows, command)
end
