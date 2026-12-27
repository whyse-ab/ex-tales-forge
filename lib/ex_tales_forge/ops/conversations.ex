defmodule TalesForge.Ops.Conversations do
  @moduledoc false

  import Ecto.Query

  alias TalesForge.Ops.Conversations.Adventures
  alias TalesForge.Ops.Conversations.Conversation
  alias TalesForge.Ops.Conversations.Runner
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @spec lines_per_character() :: pos_integer()
  defdelegate lines_per_character, to: Conversation

  @spec adventures() :: [%{id: String.t(), title: String.t()}]
  defdelegate adventures, to: Adventures, as: :list

  @spec characters(String.t()) :: [%{id: String.t(), name: String.t(), data: map()}]
  defdelegate characters(adventure_id), to: Adventures

  @spec default_goal(map()) :: String.t()
  def default_goal(character), do: Adventures.first_concern(character.data) || ""

  @spec subscribe() :: :ok | {:error, term()}
  def subscribe, do: Phoenix.PubSub.subscribe(TalesForge.PubSub, Runner.topic())

  @spec list() :: [map()]
  def list do
    Runner.fail_interrupted()

    Conversation
    |> order_by([c], desc: c.inserted_at, desc: c.id)
    |> Repo.all()
    |> with_costs()
  end

  @spec get(term()) :: map() | nil
  def get(id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %Conversation{} = conversation <- Repo.get(Conversation, id) do
      [conversation] |> with_costs() |> hd()
    else
      _ -> nil
    end
  end

  @spec start(map()) :: {:ok, Conversation.t()} | {:error, String.t()}
  def start(params) do
    adventure_id = params["adventure_id"]
    a = params["character_a"]
    b = params["character_b"]

    with :ok <- check_adventure(adventure_id),
         characters = Adventures.characters(adventure_id),
         {:ok, first} <- find_character(characters, a),
         {:ok, second} <- find_character(characters, b),
         :ok <- check_different(first, second) do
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
        scenario: scenario(adventure_id),
        setups: %{"a" => setup_a, "b" => setup_b},
        status: "running"
      })
      |> Repo.insert()

    Runner.launch(conversation)
    {:ok, conversation}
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

  defp check_different(%{id: id}, %{id: id}),
    do: {:error, "Pick two different characters."}

  defp check_different(_first, _second), do: :ok

  defp setup(character, goal) do
    goal =
      case goal && String.trim(goal) do
        text when is_binary(text) and text != "" -> text
        _ -> default_goal(character)
      end

    %{"id" => character.id, "name" => character.name, "goal" => goal, "data" => character.data}
  end

  defp scenario(adventure_id) do
    place = Adventures.start_place(adventure_id)

    %{
      "id" => "meet_and_talk",
      "place" => place,
      "text" => "The two characters meet in #{place["name"]} and talk."
    }
  end

  defp with_costs([]), do: []

  defp with_costs(conversations) do
    ids = Enum.map(conversations, & &1.id)

    costs =
      AICall
      |> where([c], c.purpose == "conversation")
      |> where([c], fragment("?->>'conversation_id'", c.meta) in ^ids)
      |> group_by([c], fragment("?->>'conversation_id'", c.meta))
      |> select([c], {fragment("?->>'conversation_id'", c.meta), sum(c.cost_micro_usd)})
      |> Repo.all()
      |> Map.new()

    Enum.map(conversations, &Map.put(&1, :cost_micro_usd, costs[&1.id] || 0))
  end
end
