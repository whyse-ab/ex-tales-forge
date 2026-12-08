defmodule TalesForge.IntentEval.Saydo do
  @moduledoc """
  The Say/Do hint of an eval item (`mix intent.eval --saydo`).

  The fixtures record no switch. The `:correct` hint comes from the gold
  action: `speak` is `"say"`, any other action is `"do"`. The `:wrong` hint is
  the opposite. The hint goes in `context["saydo"]`, where the live path also
  puts it, so `TalesForge.Game.JevIntent.state/2` is the one place that reads it.
  """

  @doc """
  The `context` with the hint of `item` in `"saydo"`, or unchanged for `nil`.

      iex> alias TalesForge.IntentEval.Saydo
      iex> item = %{"gold" => %{"action" => "speak"}}
      iex> Saydo.put(%{}, item, :correct)
      %{"saydo" => "say"}
      iex> Saydo.put(%{}, item, :wrong)
      %{"saydo" => "do"}
      iex> Saydo.put(%{}, %{"gold" => %{"action" => "buy"}}, :correct)
      %{"saydo" => "do"}
      iex> Saydo.put(%{}, item, nil)
      %{}
  """
  @spec put(map(), map(), :correct | :wrong | nil) :: map()
  def put(context, _item, nil), do: context

  def put(context, item, mode) do
    say? = item["gold"]["action"] == "speak"
    Map.put(context, "saydo", if(say? == (mode == :correct), do: "say", else: "do"))
  end
end
