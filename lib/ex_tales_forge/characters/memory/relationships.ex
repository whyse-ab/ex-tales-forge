defmodule TalesForge.Characters.Memory.Relationships do
  @moduledoc """
  Relationship facts: `character_memories` rows of kind `relationship`
  (decision 0011, issue 853).

  One fact is one holder's score toward one target character. The direction
  is the holder's view of the target, so Brenna's score toward Elara can
  differ from Elara's score toward Brenna. The table keeps one fact per
  holder, target and kind. A pair with no fact has the score 0.0.

  Only the engine writes these facts. A pack NPC's score toward the player
  character is the one relationship that play changes today.
  """

  import Ecto.Query

  alias TalesForge.Characters.Memory
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Repo

  @kind "relationship"
  @players ~w(player bot)

  @doc """
  The score of the holder `holder_id` toward the target `target_id`, 0.0
  when there is no fact.
  """
  @spec score(Ecto.UUID.t(), Ecto.UUID.t()) :: float()
  def score(holder_id, target_id) do
    Memory.Entry
    |> where([m], m.kind == @kind)
    |> where([m], m.character_id == ^holder_id and m.target_character_id == ^target_id)
    |> select([m], m.score)
    |> Repo.one()
    |> Kernel.||(0.0)
  end

  @doc """
  The score of each holder in `holder_ids` toward the player character of
  its session, by holder id. A holder with no fact is left out.
  """
  @spec toward_player([Ecto.UUID.t()]) :: %{Ecto.UUID.t() => float()}
  def toward_player(holder_ids) do
    Memory.Entry
    |> join(:inner, [m], t in GameCharacter, on: t.id == m.target_character_id)
    |> where([m, t], m.kind == @kind and m.character_id in ^holder_ids)
    |> where([_m, t], t.controller in @players)
    |> select([m], {m.character_id, m.score})
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Moves the score of the pack NPC `npc_id` toward the player character of
  the session by `delta`, and returns the new score. The result is 0.0 when
  the session has no such NPC or no player character.
  """
  @spec bump(Ecto.UUID.t(), String.t(), number()) :: {:ok, number()}
  def bump(session_id, npc_id, delta) when is_number(delta),
    do: write(session_id, npc_id, {:inc, delta})

  @doc "Sets the score of the pack NPC `npc_id` toward the player character."
  @spec put(Ecto.UUID.t(), String.t(), number()) :: {:ok, number()}
  def put(session_id, npc_id, score) when is_number(score),
    do: write(session_id, npc_id, {:set, score})

  # `change` is `{:inc, delta}` or `{:set, score}`: the first fact starts at
  # that number, and an existing fact takes the same change.
  defp write(session_id, npc_id, {op, number}) do
    with %GameCharacter{id: holder_id} <- holder(session_id, npc_id),
         %GameCharacter{id: target_id} <- player(session_id) do
      fact =
        %Memory.Entry{}
        |> Memory.Entry.changeset(%{
          character_id: holder_id,
          target_character_id: target_id,
          kind: @kind,
          tier: "fact",
          text: "Relationship score",
          score: number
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

  defp player(session_id) do
    GameCharacter
    |> where([c], c.game_session_id == ^session_id and c.controller in @players)
    |> order_by([c], asc: c.slug)
    |> limit(1)
    |> Repo.one()
  end

  defp holder(session_id, slug) do
    Repo.get_by(GameCharacter, game_session_id: session_id, slug: slug, controller: "gm")
  end
end
