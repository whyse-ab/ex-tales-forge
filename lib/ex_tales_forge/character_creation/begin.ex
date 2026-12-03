defmodule TalesForge.CharacterCreation.Begin do
  @moduledoc """
  "Begin the tale": the agreed creation conversation becomes a character and a
  game session. A temporary step of slice 2c, until the sealed page (slice 3).

  The character comes from `TalesForge.CharacterCreation.Derive`: the agreed
  canon ids, the agreed name and the draft's seed give the stats, skills and
  OCEAN. It does not use the old step-by-step draft functions. The agreed
  paragraph (`backstory`), the slip and the transcript go into the character
  map next to the sheet (docs/ui-suggestions/2026-12-03-character-creation,
  "Data"). The session is made with `TalesForge.GameSessions.create_session/1`
  and the stored draft that began it (only that row, by id) is deleted once it
  exists; the player's other drafts stay.
  """

  require Logger

  alias TalesForge.CharacterCreation.{Conversation, Derive, Draft, Proposal}
  alias TalesForge.CharacterDrafts
  alias TalesForge.GameSessions

  @doc """
  Creates the session for the agreed `draft`. `row` is `{owner, draft_id}`, the
  stored row of the draft (both `nil` when it was never stored). `title` is the
  adventure's title (the session is named `"<title> · <name>"`). Returns `{:ok, session}`,
  `{:error, :not_agreed}` when the GM has not agreed, or `{:error, reason}`.
  """
  @spec run({String.t() | nil, Ecto.UUID.t() | nil}, Draft.t(), String.t()) ::
          {:ok, struct()} | {:error, term()}
  def run(
        {owner, draft_id},
        %Draft{conversation: %Conversation{agreed: %Proposal{} = agreed} = talk} = draft,
        title
      ) do
    picks = %{
      people: agreed.people_id,
      class: agreed.class_id,
      origin: agreed.origin_id,
      name: agreed.name,
      seed_key: draft.seed_key
    }

    with {:ok, sheet} <- Derive.character(draft.adventure_id, picks),
         {:ok, session} <-
           GameSessions.create_session(%{
             adventure_id: draft.adventure_id,
             name: "#{title} · #{sheet["name"]}",
             character: Map.merge(sheet, story(agreed, talk))
           }) do
      CharacterDrafts.delete(owner, draft_id)
      {:ok, session}
    else
      {:error, reason} = error ->
        Logger.error(
          "creation begin failed adventure=#{draft.adventure_id} reason=#{inspect(reason)}"
        )

        error
    end
  end

  def run(_row, %Draft{}, _title), do: {:error, :not_agreed}

  defp story(%Proposal{} = agreed, %Conversation{} = talk) do
    %{
      "backstory" => agreed.paragraph,
      "slip" => %{
        "name" => talk.slip.name,
        "origin" => talk.slip.origin,
        "line" => talk.slip.line
      },
      "transcript" =>
        for({role, text} <- talk.turns, do: %{"role" => to_string(role), "text" => text})
    }
  end
end
