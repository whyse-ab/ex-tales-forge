defmodule TalesForge.Characters.Memory.Relationships do
  @moduledoc """
  Relationship facts: `character_memories` rows of kind `relationship`.
  Unmet pairs seed initial trust from the target character's CHA.
  """

  alias TalesForge.Characters.Memory.Relationships.Store

  @spec sheet_scores(Ecto.UUID.t(), Ecto.UUID.t() | nil) :: {float(), float()}
  defdelegate sheet_scores(session_id, holder_id), to: Store

  @spec score(Ecto.UUID.t() | nil, Ecto.UUID.t() | nil) :: float()
  defdelegate score(holder_id, target_id), to: Store

  @spec recorded_score(Ecto.UUID.t() | nil, Ecto.UUID.t() | nil) :: float() | nil
  defdelegate recorded_score(holder_id, target_id), to: Store

  @spec character_cha(Ecto.UUID.t() | nil) :: integer() | nil
  defdelegate character_cha(character_id), to: Store

  @spec player_id(Ecto.UUID.t()) :: Ecto.UUID.t() | nil
  defdelegate player_id(session_id), to: Store

  @spec peer_id(Ecto.UUID.t() | nil, String.t() | nil) :: Ecto.UUID.t() | nil
  defdelegate peer_id(character_id, slug), to: Store

  @spec bump(Ecto.UUID.t(), String.t(), number()) :: {:ok, number()}
  def bump(session_id, npc_id, delta) when is_number(delta),
    do: Store.write(session_id, npc_id, {:inc, delta})

  @spec put(Ecto.UUID.t(), String.t(), number()) :: {:ok, number()}
  def put(session_id, npc_id, score) when is_number(score),
    do: Store.write(session_id, npc_id, {:set, score})
end
