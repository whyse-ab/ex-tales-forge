defmodule TalesForge.Ops.Conversations.Rounds do
  @moduledoc false

  import Ecto.Query

  alias TalesForge.Ops.Conversations.Adventures
  alias TalesForge.Ops.Conversations.Conversation
  alias TalesForge.Ops.Conversations.Costs
  alias TalesForge.Ops.Conversations.Round
  alias TalesForge.Ops.Conversations.Runner
  alias TalesForge.Ops.Conversations.SetupVersion
  alias TalesForge.Repo

  @spec setup_versions(String.t(), String.t(), String.t()) :: [SetupVersion.t()]
  def setup_versions(adventure_id, char_a, char_b) do
    {c1, c2} = SetupVersion.pair(char_a, char_b)

    SetupVersion
    |> where([v], v.adventure_id == ^adventure_id)
    |> where([v], v.character_a_id == ^c1 and v.character_b_id == ^c2)
    |> order_by([v], desc: v.authored, asc: v.inserted_at, asc: v.id)
    |> Repo.all()
  end

  @spec start_round(map()) :: {:ok, Round.t()} | {:error, String.t()}
  def start_round(params) do
    with {:ok, pair_ctx} <- resolve_pair(params),
         {:ok, {spec_a, spec_b}} <- resolve_versions(pair_ctx, params) do
      insert_and_launch_round(pair_ctx, spec_a, spec_b)
    end
  end

  defp resolve_pair(params) do
    adventure_id = params["adventure_id"]

    with :ok <- check_adventure(adventure_id),
         characters = Adventures.characters(adventure_id),
         {:ok, first} <- find_character(characters, params["character_a"]),
         {:ok, second} <- find_character(characters, params["character_b"]),
         :ok <- check_different_characters(first, second) do
      {:ok, %{adventure_id: adventure_id, first: first, second: second}}
    end
  end

  defp resolve_versions(pair_ctx, params) do
    with {:ok, spec_a} <- resolve_version(pair_ctx, params, "version_a"),
         {:ok, spec_b} <- resolve_version(pair_ctx, params, "version_b"),
         :ok <- check_different_versions(spec_a, spec_b) do
      {:ok, {spec_a, spec_b}}
    end
  end

  @spec list_rounds() :: [map()]
  def list_rounds do
    Runner.fail_interrupted()

    Round
    |> order_by([r], desc: r.inserted_at, desc: r.id)
    |> preload([
      :left_conversation,
      :right_conversation,
      :setup_version_a,
      :setup_version_b,
      :winner_setup_version
    ])
    |> Repo.all()
    |> hydrate_rounds()
  end

  @spec get_round(term()) :: map() | nil
  def get_round(id) do
    Runner.fail_interrupted()

    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Round{} = round <-
           Round
           |> where([r], r.id == ^uuid)
           |> preload([
             :setup_version_a,
             :setup_version_b,
             :winner_setup_version,
             left_conversation: :setup_version,
             right_conversation: :setup_version
           ])
           |> Repo.one() do
      [round] |> hydrate_rounds() |> hd()
    else
      _ -> nil
    end
  end

  @spec choose(term(), String.t(), String.t() | nil) :: {:ok, map()} | {:error, String.t()}
  def choose(id, choice, note \\ nil) do
    with true <- choice in Round.choices() or {:error, "Pick a valid choice."},
         %{} = round <- get_round(id) || {:error, "This round is not found."},
         :ok <- check_ready_for_choice(round) do
      save_choice(round, choice, trim_note(note))
    end
  end

  @spec agreement_counts() :: %{
          agreed: non_neg_integer(),
          disagreed: non_neg_integer(),
          tie: non_neg_integer()
        }
  def agreement_counts do
    counts =
      Round
      |> where([r], not is_nil(r.choice) and r.agreement in ["agreed", "disagreed", "tie"])
      |> group_by([r], r.agreement)
      |> select([r], {r.agreement, count(r.id)})
      |> Repo.all()
      |> Map.new()

    %{
      agreed: Map.get(counts, "agreed", 0),
      disagreed: Map.get(counts, "disagreed", 0),
      tie: Map.get(counts, "tie", 0)
    }
  end

  @spec ranking() :: [map()]
  def ranking do
    versions = Repo.all(SetupVersion)

    compared =
      Round
      |> where([r], not is_nil(r.choice))
      |> select([r], %{
        a: r.setup_version_a_id,
        b: r.setup_version_b_id,
        winner: r.winner_setup_version_id
      })
      |> Repo.all()

    versions
    |> Enum.group_by(&{&1.adventure_id, &1.character_a_id, &1.character_b_id})
    |> Enum.map(&build_pair_ranking(&1, compared))
    |> Enum.sort_by(&{&1.adventure_id, &1.pair_label})
  end

  defp build_pair_ranking({{adventure_id, c1, c2}, pair_versions}, compared) do
    names = character_names_map(adventure_id)
    label = "#{Map.get(names, c1, c1)} and #{Map.get(names, c2, c2)}"

    rows =
      pair_versions
      |> Enum.map(fn version ->
        wins = Enum.count(compared, &(&1.winner == version.id))
        comparisons = Enum.count(compared, &(&1.a == version.id or &1.b == version.id))
        %{version: version, wins: wins, comparisons: comparisons}
      end)
      |> Enum.sort_by(&{-&1.wins, &1.comparisons, &1.version.name})

    %{adventure_id: adventure_id, pair_label: label, rows: rows}
  end

  defp character_names_map(adventure_id) do
    adventure_id
    |> Adventures.characters()
    |> Map.new(&{&1.id, &1.name})
  rescue
    _ -> %{}
  end

  defp insert_and_launch_round(pair_ctx, spec_a, spec_b) do
    Runner.fail_interrupted()

    {:ok, {round, conv_a, conv_b}} =
      Repo.transaction(fn ->
        ver_a = persist_version!(pair_ctx, spec_a)
        ver_b = persist_version!(pair_ctx, spec_b)
        conv_a = insert_conversation!(pair_ctx, ver_a)
        conv_b = insert_conversation!(pair_ctx, ver_b)
        [left, right] = Enum.shuffle([conv_a, conv_b])

        round =
          %Round{}
          |> Round.changeset(%{
            adventure_id: pair_ctx.adventure_id,
            character_a_id: pair_ctx.first.id,
            character_b_id: pair_ctx.second.id,
            setup_version_a_id: ver_a.id,
            setup_version_b_id: ver_b.id,
            left_conversation_id: left.id,
            right_conversation_id: right.id
          })
          |> Repo.insert!()

        {round, attach_round!(conv_a, round.id), attach_round!(conv_b, round.id)}
      end)

    Runner.launch(conv_a)
    Runner.launch(conv_b)
    {:ok, round}
  end

  defp attach_round!(conversation, round_id) do
    conversation
    |> Conversation.changeset(%{round_id: round_id})
    |> Repo.update!()
  end

  defp insert_conversation!(pair_ctx, version) do
    setup_a = setup_from_version(pair_ctx.first, version.entries)
    setup_b = setup_from_version(pair_ctx.second, version.entries)

    %Conversation{}
    |> Conversation.changeset(%{
      adventure_id: pair_ctx.adventure_id,
      scenario: Adventures.scenario(pair_ctx.adventure_id),
      setups: %{"a" => setup_a, "b" => setup_b},
      setup_version_id: version.id,
      status: "running"
    })
    |> Repo.insert!()
  end

  defp setup_from_version(character, entries) do
    entry = Map.get(entries, character.id, %{})
    goal = non_empty(entry["goal"], Adventures.default_goal(character))
    direction = trim_string(entry["direction"])

    %{
      "id" => character.id,
      "name" => character.name,
      "goal" => goal,
      "direction" => direction,
      "data" => character.data
    }
  end

  defp persist_version!(_pair_ctx, {:saved, version}), do: version

  defp persist_version!(pair_ctx, {:new_authored, entries}) do
    {c1, c2} = SetupVersion.pair(pair_ctx.first.id, pair_ctx.second.id)

    %SetupVersion{}
    |> SetupVersion.changeset(%{
      adventure_id: pair_ctx.adventure_id,
      character_a_id: c1,
      character_b_id: c2,
      name: "Authored",
      authored: true,
      entries: entries
    })
    |> Repo.insert!()
  end

  defp persist_version!(pair_ctx, {:new, name, entries}) do
    {c1, c2} = SetupVersion.pair(pair_ctx.first.id, pair_ctx.second.id)

    %SetupVersion{}
    |> SetupVersion.changeset(%{
      adventure_id: pair_ctx.adventure_id,
      character_a_id: c1,
      character_b_id: c2,
      name: name,
      authored: false,
      entries: entries
    })
    |> Repo.insert!()
  end

  defp resolve_version(pair_ctx, params, prefix) do
    case trim_string(params[prefix]) do
      "" -> {:error, "Pick two setup versions."}
      "authored" -> resolve_authored(pair_ctx)
      "new" -> resolve_new(pair_ctx, params, prefix)
      id -> resolve_saved(pair_ctx, id)
    end
  end

  defp resolve_authored(pair_ctx) do
    {c1, c2} = SetupVersion.pair(pair_ctx.first.id, pair_ctx.second.id)

    case SetupVersion
         |> where([v], v.adventure_id == ^pair_ctx.adventure_id)
         |> where([v], v.character_a_id == ^c1 and v.character_b_id == ^c2 and v.authored == true)
         |> limit(1)
         |> Repo.one() do
      %SetupVersion{} = version ->
        {:ok, {:saved, version}}

      nil ->
        entries = %{
          pair_ctx.first.id => %{
            "goal" => Adventures.default_goal(pair_ctx.first),
            "direction" => ""
          },
          pair_ctx.second.id => %{
            "goal" => Adventures.default_goal(pair_ctx.second),
            "direction" => ""
          }
        }

        {:ok, {:new_authored, entries}}
    end
  end

  defp resolve_new(pair_ctx, params, prefix) do
    name = trim_string(params["#{prefix}_name"])

    if name == "" do
      {:error, "Give each new setup version a name."}
    else
      entries = %{
        pair_ctx.first.id => %{
          "goal" =>
            non_empty(params["#{prefix}_goal_a"], Adventures.default_goal(pair_ctx.first)),
          "direction" => trim_string(params["#{prefix}_direction_a"])
        },
        pair_ctx.second.id => %{
          "goal" =>
            non_empty(params["#{prefix}_goal_b"], Adventures.default_goal(pair_ctx.second)),
          "direction" => trim_string(params["#{prefix}_direction_b"])
        }
      }

      {:ok, {:new, name, entries}}
    end
  end

  defp resolve_saved(pair_ctx, id) do
    {c1, c2} = SetupVersion.pair(pair_ctx.first.id, pair_ctx.second.id)

    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %SetupVersion{} = version <-
           SetupVersion
           |> where([v], v.id == ^uuid and v.adventure_id == ^pair_ctx.adventure_id)
           |> where([v], v.character_a_id == ^c1 and v.character_b_id == ^c2)
           |> Repo.one() do
      {:ok, {:saved, version}}
    else
      _ -> {:error, "Pick a saved setup version for these two characters."}
    end
  end

  defp check_different_versions({:saved, %{id: id}}, {:saved, %{id: id}}),
    do: {:error, "Pick two different setup versions."}

  defp check_different_versions({:new_authored, _}, {:new_authored, _}),
    do: {:error, "Pick two different setup versions."}

  defp check_different_versions(_a, _b), do: :ok

  defp check_ready_for_choice(%{status: "ready"}), do: :ok

  defp check_ready_for_choice(%{status: "compared"}),
    do: {:error, "A choice was already saved for this round."}

  defp check_ready_for_choice(_round), do: {:error, "This round cannot be compared."}

  defp save_choice(round, choice, note) do
    left = round.left_conversation
    right = round.right_conversation

    winner_id =
      case choice do
        "left" -> left.setup_version_id
        "right" -> right.setup_version_id
        "both_bad" -> nil
      end

    agreement = Round.agreement(choice, left.judge_score, right.judge_score)
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {count, _} =
      from(r in Round, where: r.id == ^round.id and is_nil(r.choice))
      |> Repo.update_all(
        set: [
          choice: choice,
          winner_setup_version_id: winner_id,
          agreement: agreement,
          note: note,
          chosen_at: now,
          updated_at: now
        ]
      )

    if count == 1 do
      {:ok, get_round(round.id)}
    else
      {:error, "A choice was already saved for this round."}
    end
  end

  defp hydrate_rounds([]), do: []

  defp hydrate_rounds(rounds) do
    convs =
      rounds
      |> Enum.flat_map(&[&1.left_conversation, &1.right_conversation])
      |> Costs.with_costs()
      |> Map.new(&{&1.id, &1})

    Enum.map(rounds, fn round ->
      left = Map.fetch!(convs, round.left_conversation_id)
      right = Map.fetch!(convs, round.right_conversation_id)

      round
      |> Map.put(:left_conversation, left)
      |> Map.put(:right_conversation, right)
      |> Map.put(:status, Round.status(round, left, right))
      |> Map.put(:failure_reason, Round.failure_reason(left, right))
    end)
  end

  defp check_adventure(id) do
    if Adventures.known?(id), do: :ok, else: {:error, "Pick an adventure."}
  end

  defp find_character(characters, id) when is_binary(id) and id != "" do
    case Enum.find(characters, &(&1.id == id)) do
      nil -> {:error, "Pick two characters of the adventure."}
      character -> {:ok, character}
    end
  end

  defp find_character(_characters, _id), do: {:error, "Pick two characters of the adventure."}

  defp check_different_characters(%{id: id}, %{id: id}),
    do: {:error, "Pick two different characters."}

  defp check_different_characters(_first, _second), do: :ok

  defp trim_string(value) when is_binary(value), do: String.trim(value)
  defp trim_string(_), do: ""

  defp trim_note(value) do
    case trim_string(value) do
      "" -> nil
      text -> text
    end
  end

  defp non_empty(value, default) do
    case trim_string(value) do
      "" -> default
      text -> text
    end
  end
end
