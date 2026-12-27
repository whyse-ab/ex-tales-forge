defmodule TalesForge.Game.Chronicle.Commands.Listener do
  @moduledoc """
  The listener of a `/say` (#964, #1010, #1015, decisions 0061 and 0062).
  Pure.

  The listener is the person named, when that person is here. A person who
  is not here is refused. With no person named, the words go to the room:

    * with one other person here, that person is the listener;
    * with more characters here, the character a role or an epithet in the
      words addresses (`TalesForge.Game.Chronicle.Commands.Epithet`), else the
      most likely responder
      (`TalesForge.Game.Chronicle.Commands.Responder`) is the listener, or
      nil: nobody answers and the words fall flat;
    * with nobody here, the engine refuses: "nobody here hears you".
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Epithet
  alias TalesForge.Game.Chronicle.Commands.Listener.Explicit
  alias TalesForge.Game.Chronicle.Facts

  @doc """
  The listener of the `/say` `command` on `rows`: `{:ok, person}`,
  `{:room, person}` for words to the room (`person` is nil when nobody
  answers), or a refusal.
  """
  @spec of([Facts.row()], Command.t()) ::
          {:ok, String.t()} | {:room, String.t() | nil} | {:refused, String.t()}
  def of(rows, %Command{actor: actor, who: who} = command) do
    here = Facts.perceived(rows, actor).people
    who = Explicit.of(rows, command, here) || who

    cond do
      who == nil -> room(rows, command, here)
      who in here -> {:ok, who}
      who in Facts.people(rows) -> {:refused, "you see no #{Facts.word(rows, who)} here"}
      true -> {:refused, "you see no #{Command.typed(command, :who)} here"}
    end
  end

  defp room(_rows, _command, [one]), do: {:ok, one}
  defp room(_rows, _command, []), do: {:refused, "nobody here hears you"}
  defp room(rows, command, many), do: {:room, Epithet.answerer(rows, command, many)}
end
