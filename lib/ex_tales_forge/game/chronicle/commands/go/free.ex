defmodule TalesForge.Game.Chronicle.Commands.Go.Free do
  @moduledoc "Free-text `/go` to a character or through a door, before the place move (#1312)."

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Go
  alias TalesForge.Game.Chronicle.Commands.Go.Door
  alias TalesForge.Game.Chronicle.Commands.Go.Words
  alias TalesForge.Game.Chronicle.Facts

  @spec run([Facts.row()], String.t(), Command.t()) :: term()
  def run(rows, actor, %Command{} = command) do
    world = Facts.world(rows)
    from = Facts.place(rows, actor)

    Words.resolve(rows, command) || door({rows, actor}, command, {world, from}) ||
      Go.run(rows, actor, command)
  end

  defp door({rows, actor}, command, place) do
    case Door.destination(command, elem(place, 0), elem(place, 1)) do
      nil -> nil
      to -> Go.run(rows, actor, %{command | where: to, input: "/go"})
    end
  end
end
