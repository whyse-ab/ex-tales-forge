defmodule TalesForge.Ops.Eval.Chronicle.Report do
  @moduledoc """
  The score and the report section of the `:chronicle` reader (#974,
  `TalesForge.Ops.Eval.Chronicle`).
  """

  @doc """
  The score of the `scored` rows: accuracy overall and for each shape
  (`category`), the misses, the Jev calls and the cost.
  """
  @spec evaluate([map()]) :: map()
  def evaluate(scored) do
    pairs = Enum.map(scored, &{&1.item, &1.readings.chronicle})

    %{
      overall: right(pairs),
      shapes: shapes(pairs),
      misses: for({item, r} <- pairs, not right?(item, r), do: miss(item, r))
    }
    |> Map.merge(calls(Enum.map(pairs, &elem(&1, 1))))
  end

  defp shapes(pairs) do
    pairs
    |> Enum.group_by(fn {item, _r} -> item["category"] end)
    |> Enum.map(fn {shape, group} -> {shape, right(group)} end)
    |> Enum.sort()
  end

  # The Jev calls and their cost: a reply from the cache costs nothing on this run.
  defp calls(readings) do
    {cached, called} = readings |> Enum.filter(& &1.called) |> Enum.split_with(& &1.cached)

    %{
      jev_calls: length(called),
      cached: length(cached),
      errors: Enum.count(readings, &(&1.status == :error)),
      cost: Enum.sum_by(readings, & &1.cost),
      spent: Enum.sum_by(called, & &1.cost)
    }
  end

  defp right?(item, r), do: r.command == get_in(item, ["gold", "command"])

  defp right(pairs) do
    correct = Enum.count(pairs, fn {item, r} -> right?(item, r) end)

    %{
      correct: correct,
      n: length(pairs),
      rate: if(pairs == [], do: nil, else: correct / length(pairs))
    }
  end

  defp miss(item, r) do
    %{
      id: item["id"],
      shape: item["category"],
      text: item["text"],
      expected: get_in(item, ["gold", "command"]),
      got: r.command || "error"
    }
  end

  @doc "The report section of the score `m` (`evaluate/1`): accuracy overall and per shape, then the misses."
  @spec section(map()) :: String.t()
  def section(m) do
    [
      "## chronicle",
      "",
      "Accuracy: **#{ratio(m.overall)}**. Jev calls: #{m.jev_calls} " <>
        "(#{m.cached} more from the cache). Errors: #{m.errors}. Cost: $#{usd(m.cost)}.",
      "",
      "| Shape | Right | Accuracy |",
      "|---|---|---|",
      Enum.map_join(m.shapes, "\n", fn {shape, r} ->
        "| #{shape} | #{ratio(r)} | #{pct(r.rate)} |"
      end),
      "",
      "### Misses",
      "",
      misses(m.misses)
    ]
    |> Enum.join("\n")
  end

  defp misses([]), do: "None."

  defp misses(misses) do
    "| Id | Shape | Text | Expected | Got |\n|---|---|---|---|---|\n" <>
      Enum.map_join(misses, "\n", fn m ->
        "| #{m.id} | #{m.shape} | #{String.replace(m.text, "|", "\\|")} | `#{m.expected}` | `#{m.got}` |"
      end)
  end

  defp ratio(%{correct: correct, n: n, rate: rate}), do: "#{correct}/#{n} (#{pct(rate)})"

  defp pct(nil), do: "—"
  defp pct(x), do: "#{Float.round(x * 100, 1)}%"

  defp usd(x), do: :erlang.float_to_binary(x / 1, decimals: 5)
end
