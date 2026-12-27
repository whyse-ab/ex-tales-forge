defmodule TalesForge.Game.Chronicle.Commands.Go.Door do
  @moduledoc "The place on the other side of the door for free text that opens the door (#1312). Pure."

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.GridWalk
  alias TalesForge.Game.Rules.Movement

  @going_in ~r/\benter|\b(?:go|going|step|stepping|walk|walking|head|heading) (?:in|inside)\b/iu

  @spec destination(Command.t(), map(), String.t() | nil) :: String.t() | nil
  def destination(%Command{where: "door", input: input} = command, world, from)
      when is_binary(input) do
    if Command.slash?(command), do: nil, else: other_side(input, world, from)
  end

  def destination(_command, _world, _from), do: nil

  defp other_side(input, world, from) do
    case child_door(world, from) do
      nil -> if Regex.match?(@going_in, input), do: nil, else: Movement.way_out(world, from)
      child -> child
    end
  end

  defp child_door(world, from) do
    case GridWalk.context(world, from, GridWalk.opts()) do
      {_grid, pos, doors} ->
        case Map.get(doors, pos.cell) do
          %{id: id} -> id
          nil -> nil
        end

      nil ->
        nil
    end
  end
end
