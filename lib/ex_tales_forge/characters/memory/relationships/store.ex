defmodule TalesForge.Characters.Memory.Relationships.Store do
  @moduledoc """
  Database reads and writes for character relationship facts and CHA seeding.
  """

  import Ecto.Query

  alias TalesForge.Characters.Charisma
  alias TalesForge.Characters.Memory
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Repo

  @kind "relationship"
  @players ~w(player bot)

  @spec sheet_scores(Ecto.UUID.t(), Ecto.UUID.t() | nil) :: {float(), float()}
  def sheet_scores(session_id, holder_id) do
    player_id = player_id(session_id)
    recorded = recorded_score(holder_id, player_id)
    {recorded || initial_score(holder_id, player_id), recorded || 0.0}
  end

  @spec score(Ecto.UUID.t() | nil, Ecto.UUID.t() | nil) :: float()
  def score(holder_id, target_id) do
    case recorded_score(holder_id, target_id) do
      nil -> initial_score(holder_id, target_id)
      saved -> saved
    end
  end

  @spec recorded_score(Ecto.UUID.t() | nil, Ecto.UUID.t() | nil) :: float() | nil
  def recorded_score(holder_id, target_id) do
    if uuid?(holder_id) and uuid?(target_id) do
      Memory.Entry
      |> where([m], m.kind == @kind)
      |> where([m], m.character_id == ^holder_id and m.target_character_id == ^target_id)
      |> select([m], m.score)
      |> Repo.one()
    end
  end

  @spec character_cha(Ecto.UUID.t() | nil) :: integer() | nil
  def character_cha(character_id) do
    if uuid?(character_id) do
      GameCharacter
      |> where([c], c.id == ^character_id)
      |> select([c], {c.stats, c.definition})
      |> Repo.one()
      |> extract_cha()
    end
  end

  @spec player_id(Ecto.UUID.t()) :: Ecto.UUID.t() | nil
  def player_id(session_id) do
    GameCharacter
    |> where([c], c.game_session_id == ^session_id and c.controller in @players)
    |> order_by([c], asc: c.slug)
    |> limit(1)
    |> select([c], c.id)
    |> Repo.one()
  end

  @spec peer_id(Ecto.UUID.t() | nil, String.t() | nil) :: Ecto.UUID.t() | nil
  def peer_id(character_id, slug) when is_binary(character_id) and is_binary(slug) do
    GameCharacter
    |> join(:inner, [c], h in GameCharacter, on: h.game_session_id == c.game_session_id)
    |> where([c, h], h.id == ^character_id and c.slug == ^slug)
    |> select([c], c.id)
    |> Repo.one()
  end

  def peer_id(_character_id, _slug), do: nil

  @spec write(Ecto.UUID.t(), String.t(), {:inc | :set, number()}) :: {:ok, number()}
  def write(session_id, npc_id, {op, number}) do
    with %GameCharacter{id: holder_id} <- holder(session_id, npc_id),
         "" <> target_id <- player_id(session_id) do
      initial = if op == :inc, do: initial_score(holder_id, target_id) + number, else: number

      fact =
        %Memory.Entry{}
        |> Memory.Entry.changeset(%{
          character_id: holder_id,
          target_character_id: target_id,
          kind: @kind,
          tier: "fact",
          text: "Relationship score",
          score: initial
        })
        |> Repo.insert!(
          on_conflict: [{op, [score: number]}],
          conflict_target: [:character_id, :target_character_id, :kind],
          returning: [:score]
        )

      {:ok, fact.score}
    else
      nil -> {:ok, 0.0}
    end
  end

  defp initial_score(holder_id, target_id) do
    if uuid?(holder_id) and uuid?(target_id),
      do: Charisma.starting_trust(character_cha(target_id)),
      else: 0.0
  end

  defp extract_cha({%{cha: cha}, _def}) when is_integer(cha), do: cha
  defp extract_cha({_stats, %{"stats" => %{"CHA" => cha}}}) when is_integer(cha), do: cha
  defp extract_cha(_other), do: nil

  defp uuid?(value) when is_binary(value), do: match?({:ok, _}, Ecto.UUID.cast(value))
  defp uuid?(_value), do: false

  defp holder(session_id, slug) do
    Repo.get_by(GameCharacter, game_session_id: session_id, slug: slug, controller: "gm")
  end
end
