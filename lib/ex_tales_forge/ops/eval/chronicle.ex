defmodule TalesForge.Ops.Eval.Chronicle do
  @moduledoc """
  The `:chronicle` reader of the eval (#974): the live free-text read
  (`TalesForge.Game.Chronicle.Talk.player/3`) on one row, its score and its
  report section.

  Input that starts with `/` or `'` goes to the parser. A short yes or no
  to an open offer is `/accept` or `/decline` in Elixir, as in the live game
  (#977). Other text gets the one Jev call with the slot questions of the
  row's scene (`TalesForge.Ops.Eval.Scene`), posted through
  `TalesForge.Ops.Eval.JevCall` (`--cache`, `--api-key`), and Elixir builds
  the command line from the answers. The reading is that line (with no
  `/say` words) or `"none"`, and it is right when it is `gold.command`. The
  LLM narration does not run.
  """

  require Logger

  alias TalesForge.AI.Jev
  alias TalesForge.Game
  alias TalesForge.Ops.Eval.{JevCall, Scene}

  # The receive timeout of the live pick (`TalesForge.AI.Jev.Pick`).
  @pick_timeout_ms 15_000

  @typedoc """
  The reading of one row: the command line (or `"none"`), the path
  (`:parser` or `:jev`), if Jev was asked and if the reply came from the cache.
  """
  @type reading :: %{
          reader: :chronicle,
          status: :ok | :error,
          path: :parser | :elixir | :jev,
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
    context = item["context"] || %{}

    case Game.chronicle_answer(Scene.rows(context), Scene.actor(), item["text"]) do
      nil -> jev(item, context, jev_opts)
      command -> reading(:elixir, command, %{})
    end
  end

  defp jev(item, context, jev_opts) do
    menu = Scene.commands(context)

    case Game.chronicle_pick_request(item["text"], menu) do
      {:ok, request} ->
        pick(item, {menu, request}, Keyword.put_new(jev_opts, :timeout_ms, @pick_timeout_ms))

      :none ->
        reading(:jev, "none", %{})
    end
  end

  defp pick(item, {_menu, request}, jev_opts) do
    case JevCall.post(Map.take(request, [:state, :questions]), jev_opts) do
      {:ok, reply, meta} ->
        {:ok, answers} = Jev.picked({:ok, reply}, request.labels)
        rows = Scene.rows(item["context"] || %{})
        command = Game.chronicle_assemble({rows, Scene.actor()}, item["text"], answers)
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
end
