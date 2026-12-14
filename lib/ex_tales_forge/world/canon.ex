defmodule TalesForge.World.Canon do
  @moduledoc """
  Session versus canon: the founder review of one session against its
  world seed.

  1. `review/1` reads the seed (`TalesForge.World.Canon.Seed`) and the session
     (`TalesForge.World.Canon.SessionSnapshot`), runs the pure diff
     (`TalesForge.World.Canon.Diff`) and labels the leftover free text with one
     classifier call (`TalesForge.World.Canon.Classifier`).
  2. `decide/1` stores the founder decision on one difference
     (`TalesForge.World.Canon.Decision`). No decision changes the session or the
     seed files. "Add to canon" stores a proposed seed patch
     (`TalesForge.World.Canon.SeedPatch`) for a pull request.

  A founder starts the review with a button on the admin page. The turn
  pipeline never calls this module.
  """

  import Ecto.Query

  alias TalesForge.World.Canon.{
    Classifier,
    Decision,
    Diff,
    Difference,
    Seed,
    SessionSnapshot
  }

  alias TalesForge.World.Canon.Decision.Ruling

  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

  @typedoc "The result of `review/1`."
  @type review :: %{
          differences: [Difference.t()],
          decisions: %{String.t() => Decision.t()},
          labels: :ok | :error
        }

  @doc """
  Reviews one session. `labels` is `:error` when the classifier call
  failed; the free-text rows then have no label.
  """
  @spec review(GameSession.t()) :: review()
  def review(%GameSession{} = session) do
    seed = Seed.load(session.world_state || %{})

    {status, differences} =
      session
      |> SessionSnapshot.from_session()
      |> Diff.diff(seed)
      |> Classifier.label(session.id)

    %{differences: differences, decisions: decisions(session.id), labels: status}
  end

  @doc "The stored decisions of a session, by difference key."
  @spec decisions(String.t()) :: %{String.t() => Decision.t()}
  def decisions(session_id) do
    Repo.all(from d in Decision, where: d.game_session_id == ^session_id)
    |> Map.new(&{&1.diff_key, &1})
  end

  @doc """
  Stores the founder decision on one difference. `action` is
  `"session_only"`, `"add_to_canon"` or `"error"`. A later decision on the
  same difference replaces the earlier one.
  """
  @spec decide(Ruling.t()) :: {:ok, Decision.t()} | {:error, Ecto.Changeset.t()}
  def decide(%Ruling{} = ruling) do
    ruling
    |> Ruling.decision()
    |> Repo.insert(
      on_conflict: {:replace, [:action, :founder, :difference, :seed_patch, :updated_at]},
      conflict_target: [:game_session_id, :diff_key],
      returning: true
    )
  end
end

defmodule TalesForge.World.Canon.Classifier.Adapter do
  @moduledoc """
  The behaviour of a `TalesForge.World.Canon.Classifier` adapter (the Jev adapter,
  the test stub). A leaf: adapters and the classifier both depend on it.
  """

  @typedoc "One leftover item: the difference key, the entity id and the session text."
  @type item :: %{key: String.t(), entity_id: String.t(), text: String.t()}

  @doc "Labels the items in one call. Returns a label for each key that the adapter labelled."
  @callback classify([item()], session_id :: String.t()) ::
              {:ok, %{String.t() => String.t()}} | {:error, term()}
end

defmodule TalesForge.World.Canon.Classifier do
  @moduledoc """
  The edge for the model call of the session review: it labels the
  `:free_text` differences with one label from
  `TalesForge.World.Canon.Difference.labels/0`.

  The adapter (`TalesForge.World.Canon.Classifier.Adapter`) comes from
  `config :ex_tales_forge, :canon_classifier, ...` (default
  `TalesForge.World.Canon.Classifier.Jev`). The adapter returns labels only. It
  writes no canon text.
  """

  alias TalesForge.World.Canon.Difference

  @doc """
  Labels the `:free_text` differences in the list with one adapter call.
  Other differences stay as they are. A label outside the fixed set becomes
  `"other"`. On an adapter error, the differences keep no label.
  """
  @spec label([Difference.t()], String.t()) :: {:ok | :error, [Difference.t()]}
  def label(differences, session_id) do
    items =
      for %Difference{kind: :free_text} = d <- differences,
          do: %{key: d.key, entity_id: d.entity_id, text: to_string(d.session["text"])}

    case items do
      [] -> {:ok, differences}
      items -> apply_labels(adapter().classify(items, session_id), differences)
    end
  end

  defp apply_labels({:ok, labels}, differences) do
    {:ok,
     Enum.map(differences, fn
       %Difference{kind: :free_text} = d -> %{d | label: fixed(Map.get(labels, d.key))}
       d -> d
     end)}
  end

  defp apply_labels({:error, _reason}, differences), do: {:error, differences}

  defp fixed(nil), do: nil
  defp fixed(label) when is_atom(label), do: fixed(Atom.to_string(label))
  defp fixed(label), do: if(label in Difference.labels(), do: label, else: "other")

  defp adapter,
    do:
      Application.get_env(
        :ex_tales_forge,
        :canon_classifier,
        TalesForge.World.Canon.Classifier.Jev
      )
end

defmodule TalesForge.World.Canon.Classifier.Jev do
  @moduledoc """
  The Jev adapter of `TalesForge.World.Canon.Classifier`: one Jev call labels at
  most #{20} leftover items. Each item gets one question with the fixed
  labels as answers, so Jev returns labels and no prose. The call writes one
  `ai_calls` row (purpose `canon_review`, call_type `jev`).
  """

  @behaviour TalesForge.World.Canon.Classifier.Adapter

  require Logger

  alias TalesForge.AI.Calls
  alias TalesForge.World.Canon.Difference

  @model "jev-1.13.0"
  @purpose "canon_review"
  @max_items 20
  @timeout_ms 15_000

  @impl true
  def classify(items, session_id) do
    items = Enum.take(items, @max_items)
    keys = items |> Enum.with_index(1) |> Map.new(fn {item, i} -> {:"item_#{i}", item.key} end)
    started = System.monotonic_time(:millisecond)

    result =
      TalesForge.AI.Jev.post(state(items), questions(items),
        model: @model,
        max_retries: 0,
        receive_timeout: @timeout_ms
      )

    elapsed = System.monotonic_time(:millisecond) - started

    case result do
      {:ok, reply} ->
        record(session_id, {"ok", elapsed}, reply)
        {:ok, Map.new(keys, fn {q, key} -> {key, reply[q]} end)}

      {:error, reason} ->
        record(session_id, {"error", elapsed}, %{})
        Logger.warning("canon review jev failed session=#{session_id} reason=#{inspect(reason)}")
        {:error, reason}
    end
  rescue
    e -> {:error, {:crashed, Exception.message(e)}}
  end

  @doc false
  @spec state([TalesForge.World.Canon.Classifier.Adapter.item()]) :: String.t()
  def state(items) do
    lines =
      items
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {item, i} -> "#{i}. [#{item.entity_id}] #{item.text}" end)

    "Facts from one game session that the world seed does not hold. " <>
      "Each fact is about an entity that the seed does not name.\n\n" <> lines
  end

  @doc false
  @spec questions([TalesForge.World.Canon.Classifier.Adapter.item()]) :: keyword()
  def questions(items) do
    items
    |> Enum.with_index(1)
    |> Enum.map(fn {_item, i} ->
      {:"item_#{i}",
       {"Which label fits fact #{i}? new_npc: a new person. changed_place: a place differs " <>
          "from the seed. conflict: it contradicts the seed. other: none of these.",
        Difference.labels()}}
    end)
  end

  defp record(session_id, {status, latency_ms}, reply) do
    input = get_in(reply, [:usage, :input_tokens]) || 0

    Calls.record(%{
      purpose: @purpose,
      call_type: "jev",
      model: Map.get(reply, :model) || @model,
      status: status,
      latency_ms: latency_ms,
      game_session_id: session_id,
      usage: %{input_tokens: input, output_tokens: 0, cost_ticks: round(input * 0.042) * 10_000}
    })
  end
end
