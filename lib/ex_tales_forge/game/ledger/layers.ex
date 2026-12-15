defmodule TalesForge.Game.Ledger.Layers do
  @moduledoc """
  Allowed commands as merged layers (#899, after Evennia's command sets).
  Pure.

  A layer is `%{mode: :add | :replace | :remove, commands: [%{verb, targets}]}`.
  The layers come in priority order, lowest first: base, place, visible
  things and NPCs, then state layers from facts. The merge starts empty and
  applies each layer in turn:

    * `:add` adds the layer's commands. A verb already there gets the
      layer's targets added.
    * `:replace` replaces the commands so far with the layer's commands.
    * `:remove` takes the layer's commands away. A verb loses the named
      targets, or goes away when the layer names no targets.

  Players and NPCs use the same merge.
  """

  alias TalesForge.Game.Ledger.Facts

  @typedoc "One layer of commands, with its mode."
  @type layer :: %{mode: :add | :replace | :remove, commands: [Facts.allowed()]}

  @doc "The commands after the layers are merged in order."
  @spec merge([layer()]) :: [Facts.allowed()]
  def merge(layers), do: Enum.reduce(layers, [], &apply_layer(&2, &1))

  defp apply_layer(_commands, %{mode: :replace, commands: new}), do: new

  defp apply_layer(commands, %{mode: :add, commands: new}),
    do: Enum.reduce(new, commands, &add(&2, &1))

  defp apply_layer(commands, %{mode: :remove, commands: gone}),
    do: commands |> Enum.map(&remove(&1, gone)) |> Enum.reject(&is_nil/1)

  defp add(commands, %{verb: verb, targets: targets}) do
    if Enum.any?(commands, &(&1.verb == verb)) do
      Enum.map(commands, fn
        %{verb: ^verb, targets: have} = c -> %{c | targets: have ++ (targets -- have)}
        c -> c
      end)
    else
      commands ++ [%{verb: verb, targets: targets}]
    end
  end

  defp remove(%{verb: verb, targets: targets} = command, gone) do
    removals = Enum.filter(gone, &(&1.verb == verb))
    left = targets -- Enum.flat_map(removals, & &1.targets)

    cond do
      removals == [] -> command
      Enum.any?(removals, &(&1.targets == [])) -> nil
      left == [] and targets != [] -> nil
      true -> %{command | targets: left}
    end
  end

  @doc "`[%{verb: verb, targets: targets}]`, or nothing when the verb needs targets and has none. `/look`, `/leads`, `/accept` and `/decline` take no targets."
  @spec verb(String.t(), [String.t()]) :: [Facts.allowed()]
  def verb(verb, targets \\ [])

  def verb(verb, targets) when verb in ["/look", "/leads", "/accept", "/decline"],
    do: [%{verb: verb, targets: targets}]

  def verb(_verb, []), do: []
  def verb(verb, targets), do: [%{verb: verb, targets: targets}]
end
