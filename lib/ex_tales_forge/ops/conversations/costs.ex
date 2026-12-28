defmodule TalesForge.Ops.Conversations.Costs do
  @moduledoc false

  import Ecto.Query

  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @cost_purposes ~w(conversation conversation_judge)

  @spec with_costs([map()]) :: [map()]
  def with_costs([]), do: []

  def with_costs(conversations) do
    ids = Enum.map(conversations, & &1.id)

    costs =
      AICall
      |> where([c], c.purpose in ^@cost_purposes)
      |> where([c], fragment("?->>'conversation_id'", c.meta) in ^ids)
      |> group_by([c], fragment("?->>'conversation_id'", c.meta))
      |> select([c], {fragment("?->>'conversation_id'", c.meta), sum(c.cost_micro_usd)})
      |> Repo.all()
      |> Map.new()

    Enum.map(conversations, &Map.put(&1, :cost_micro_usd, costs[&1.id] || 0))
  end
end
