defmodule TalesForge.Game.Chronicle.Start.Adventure do
  @moduledoc """
  The adventure data that speech routing reads, booked at the start (#1205).

  The `features` fact gets the `"adventure_id"` of the world, and each
  character's `traits` fact gets the `"aliases"` of its definition: the
  titles or nicknames of that one character, from the adventure's character
  definitions.
  """

  @doc "The starting `places` facts with the adventure id on the `features` fact."
  @spec put_id([map()], Ecto.UUID.t()) :: [map()]
  def put_id(places, session_id) do
    case adventure_id(session_id) do
      id when is_binary(id) ->
        Enum.map(places, fn
          %{"fact" => "features"} = fact -> Map.put(fact, "adventure_id", id)
          fact -> fact
        end)

      _none ->
        places
    end
  end

  @doc "The `traits` fact of a character with the `aliases` of its definition."
  @spec put_aliases(map(), map()) :: map()
  def put_aliases(fact, %{"aliases" => [_ | _] = aliases}), do: Map.put(fact, "aliases", aliases)
  def put_aliases(fact, _definition), do: fact

  defp adventure_id(session_id) do
    import Ecto.Query

    world =
      TalesForge.Repo.one(
        from s in TalesForge.Game.Schemas.GameSession,
          where: s.id == ^session_id,
          select: s.world_state
      ) || %{}

    world["adventure_id"]
  end
end
