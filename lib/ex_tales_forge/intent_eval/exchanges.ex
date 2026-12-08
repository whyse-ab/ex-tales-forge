defmodule TalesForge.IntentEval.Exchanges do
  @moduledoc """
  The exchanges an eval item holds, as the live window would have them
  (`TalesForge.Game.JevWindow`). An item keeps the player's last lines
  (`recent_turns`) and `last_narration`: the reply to the last line.
  """

  @doc """
  The history part of an eval context: the player's `turns`, their `exchanges`
  (the item's own, or built from the turns and `last_narration`) and the
  offer left open.
  """
  @spec history(map(), [map()]) :: map()
  def history(ctx, turns) do
    %{
      "recent_turns" => turns,
      "exchanges" => ctx["exchanges"] || of(turns, ctx["last_narration"]),
      "open_offer" => ctx["open_offer"]
    }
  end

  @doc """
  The exchanges of `turns` (`%{"action" => line}` maps, oldest first) and the
  `narration`: earlier lines have no reply, the last line has the narration.
  With no line the narration is the opening scene, an exchange with no player
  line; with neither there is none.

      iex> alias TalesForge.IntentEval.Exchanges
      iex> Exchanges.of([%{"action" => "one"}, %{"action" => "two"}], "Brenna nods.")
      [%{"player" => "one"}, %{"player" => "two", "reply" => "Brenna nods."}]
      iex> Exchanges.of([], "Rain.")
      [%{"player" => nil, "reply" => "Rain."}]
      iex> Exchanges.of([], nil)
      []
  """
  @spec of([map()], String.t() | nil) :: [TalesForge.Game.JevWindow.exchange()]
  def of([], nil), do: []
  def of([], scene), do: [%{"player" => nil, "reply" => scene}]

  def of(turns, narration) do
    {earlier, [last]} = turns |> Enum.map(& &1["action"]) |> Enum.split(-1)
    Enum.map(earlier, &%{"player" => &1}) ++ [%{"player" => last, "reply" => narration}]
  end
end
