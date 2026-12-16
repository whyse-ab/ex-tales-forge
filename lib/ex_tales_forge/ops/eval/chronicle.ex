defmodule TalesForge.Ops.Eval.Chronicle do
  @moduledoc """
  The `:chronicle` reader of the eval (#974): the live free-text read
  (`TalesForge.Game.Chronicle.Talk.player/3`) on one row, its score and its
  report section.

  Input that starts with `/` or `'` goes to the parser. Other text goes to
  the Jev catalogue pick of the row's scene (`TalesForge.Ops.Eval.Scene`),
  posted through `TalesForge.Ops.Eval.JevCall` (`--cache`, `--api-key`).
  The reading is a catalogue line or `"none"`, and it is right when it is
  `gold.command`. The LLM narration does not run.
  """

  require Logger

  alias TalesForge.AI.Jev
  alias TalesForge.Game
  alias TalesForge.Ops.Eval.{JevCall, Scene}

  # The receive timeout of the live pick (`TalesForge.AI.Jev.Pick`).
  @pick_timeout_ms 15_000

  @typedoc """
  The reading of one row: the catalogue line (or `"none"`), the path
  (`:parser` or `:jev`), if Jev was asked and if the reply came from the cache.
  """
  @type reading :: %{
          reader: :chronicle,
          status: :ok | :error,
          path: :parser | :jev,
          command: String.t() | nil,
          called: boolean(),
          cached: boolean(),
          cost: float()
        }

  @doc "Reads the row `item` as the live game reads free text. `opts[:jev]` are the Jev options."
  @spec read(map(), keyword()) :: reading()
  def read(%{"text" => <<lead, _::binary>> = text} = item, _opts) when lead in [?/, ?'] do
    rows = Scene.rows(item["context"] || %{})
    reading(:parser, Game.chronicle_line(rows, Scene.actor(), text), %{})
  end

  def read(item, jev_opts) do
    commands = Scene.commands(item["context"] || %{})

    case Game.chronicle_pick_request(item["text"], commands) do
      {:ok, request} ->
        pick(item, request, Keyword.put_new(jev_opts, :timeout_ms, @pick_timeout_ms))

      :none ->
        reading(:jev, "none", %{})
    end
  end

  defp pick(item, request, jev_opts) do
    case JevCall.post(Map.take(request, [:state, :questions]), jev_opts) do
      {:ok, reply, meta} ->
        {_ok, command} = with :none <- Jev.picked({:ok, reply}, request.labels), do: {:ok, "none"}
        cost = get_in(reply, [:usage, :cost]) || 0.0
        reading(:jev, command, Map.merge(meta, %{called: true, cost: cost}))

      {:error, reason} ->
        Logger.warning("intent eval: jev pick error item=#{item["id"]} reason=#{inspect(reason)}")
        %{reading(:jev, nil, %{called: true}) | status: :error}
    end
  end

  defp reading(path, command, meta) do
    %{reader: :chronicle, status: :ok, path: path, command: command}
    |> Map.merge(%{called: false, cached: false, cost: 0.0})
    |> Map.merge(meta)
  end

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
