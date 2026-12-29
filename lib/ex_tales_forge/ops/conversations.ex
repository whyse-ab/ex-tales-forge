defmodule TalesForge.Ops.Conversations do
  @moduledoc false

  import Ecto.Query

  alias TalesForge.Ops.Conversations.Adventures
  alias TalesForge.Ops.Conversations.Conversation
  alias TalesForge.Ops.Conversations.Costs
  alias TalesForge.Ops.Conversations.FactCheck
  alias TalesForge.Ops.Conversations.Round
  alias TalesForge.Ops.Conversations.Rounds
  alias TalesForge.Ops.Conversations.Runner
  alias TalesForge.Ops.Conversations.Selection
  alias TalesForge.Ops.Conversations.SetupVersion
  alias TalesForge.Repo

  @spec lines_per_character() :: pos_integer()
  defdelegate lines_per_character, to: Conversation

  @spec adventures() :: [%{id: String.t(), title: String.t()}]
  defdelegate adventures, to: Adventures, as: :list

  @spec characters(String.t()) :: [%{id: String.t(), name: String.t(), data: map()}]
  defdelegate characters(adventure_id), to: Adventures

  @spec default_goal(map()) :: String.t()
  defdelegate default_goal(character), to: Adventures

  @spec subscribe() :: :ok | {:error, term()}
  def subscribe, do: Phoenix.PubSub.subscribe(TalesForge.PubSub, Runner.topic())

  @spec setup_versions(String.t(), String.t(), String.t()) :: [SetupVersion.t()]
  defdelegate setup_versions(adventure_id, char_a, char_b), to: Rounds

  @spec start_round(map()) :: {:ok, Round.t()} | {:error, String.t()}
  defdelegate start_round(params), to: Rounds

  @spec list_rounds() :: [map()]
  defdelegate list_rounds, to: Rounds

  @spec comparison_rows(map()) :: [{map() | nil, map() | nil, [String.t()]}]
  def comparison_rows(%{left_conversation: left, right_conversation: right}) do
    left_offers = FactCheck.offers(left.setups)
    right_offers = FactCheck.offers(right.setups)

    for {l, r} <- pairs(left.lines, right.lines) do
      {l, r, side_flags({"Left", l}, left_offers) ++ side_flags({"Right", r}, right_offers)}
    end
  end

  defp side_flags({label, %{"text" => text}}, offers),
    do: Enum.map(FactCheck.check(text, offers), &"#{label}: #{&1}")

  defp side_flags(_line, _offers), do: []

  defp pairs([], []), do: []

  defp pairs(left, right) do
    [{List.first(left), List.first(right)} | pairs(Enum.drop(left, 1), Enum.drop(right, 1))]
  end

  @spec get_round(term()) :: map() | nil
  defdelegate get_round(id), to: Rounds

  @spec choose_round(term(), String.t(), String.t() | nil) :: {:ok, map()} | {:error, String.t()}
  defdelegate choose_round(id, choice, note \\ nil), to: Rounds, as: :choose

  @spec agreement_counts() :: %{
          agreed: non_neg_integer(),
          disagreed: non_neg_integer(),
          tie: non_neg_integer()
        }
  defdelegate agreement_counts, to: Rounds

  @spec ranking() :: [map()]
  defdelegate ranking, to: Rounds

  @spec list() :: [map()]
  def list do
    Runner.fail_interrupted()

    Conversation
    |> order_by([c], desc: c.inserted_at, desc: c.id)
    |> Repo.all()
    |> Costs.with_costs()
  end

  @spec get(term()) :: map() | nil
  def get(id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %Conversation{} = conversation <- Repo.get(Conversation, id) do
      [conversation] |> Costs.with_costs() |> hd()
    else
      _ -> nil
    end
  end

  @spec start(map()) :: {:ok, Conversation.t()} | {:error, String.t()}
  def start(params) do
    adventure_id = params["adventure_id"]
    a = params["character_a"]
    b = params["character_b"]

    with :ok <- Selection.check_adventure(adventure_id),
         characters = Adventures.characters(adventure_id),
         {:ok, first} <- Selection.find_character(characters, a),
         {:ok, second} <- Selection.find_character(characters, b),
         :ok <- Selection.check_different(first, second) do
      insert_and_launch(
        adventure_id,
        setup(first, params["goal_a"]),
        setup(second, params["goal_b"])
      )
    end
  end

  defp insert_and_launch(adventure_id, setup_a, setup_b) do
    Runner.fail_interrupted()

    {:ok, conversation} =
      %Conversation{}
      |> Conversation.changeset(%{
        adventure_id: adventure_id,
        scenario: Adventures.scenario(adventure_id),
        setups: %{"a" => setup_a, "b" => setup_b},
        status: "running",
        git_sha: TalesForge.Ops.git_sha()
      })
      |> Repo.insert()

    Runner.launch(conversation)
    {:ok, conversation}
  end

  defp setup(character, goal) do
    goal =
      case goal && String.trim(goal) do
        text when is_binary(text) and text != "" -> text
        _ -> Adventures.default_goal(character)
      end

    %{"id" => character.id, "name" => character.name, "goal" => goal, "data" => character.data}
  end
end
