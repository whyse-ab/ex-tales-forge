defmodule TalesForge.CharacterCreation.Begin do
  @moduledoc """
  "Begin the tale": the creation draft becomes a character and a game session,
  once its parts are ready. A temporary step of slice 2c, until the sealed page (slice 3).

  The character comes from `Begin.Character`, which asks
  `TalesForge.CharacterCreation.Derive`: the parts'
  canon ids, name and leanings and the draft's seed give the stats, skills and
  OCEAN (the picks of `TalesForge.CharacterCreation.LiveSheet`, the same ones
  the slip shows). It does not use the old step-by-step draft functions. The agreed
  paragraph (`backstory`, else the slip's line), the slip, the transcript and, when the player gave
  them, the `appearance` and `personality` cues go into the character
  map next to the sheet (docs/ui-suggestions/2026-12-03-character-creation,
  "Data"). The session is made with `TalesForge.GameSessions.create_session/1`
  and the stored draft that began it (only that row, by id) is deleted once it
  exists; the player's other drafts stay.
  """

  require Logger

  alias TalesForge.CharacterCreation.Begin.Character
  alias TalesForge.CharacterCreation.Draft
  alias TalesForge.CharacterDrafts
  alias TalesForge.GameSessions

  @doc """
  Creates the session for `draft` once its parts are ready (people, class,
  origin and a name; `TalesForge.CharacterCreation.Parts.ready?/1`), whether or
  not the GM has agreed. `row` is `{owner, draft_id}`, the stored row of the
  draft (both `nil` when it was never stored). `title` is the adventure's title
  (the session is named `"<title> · <name>"`). Returns `{:ok, session}`,
  `{:error, :not_ready}`, or `{:error, reason}`.
  """
  @spec run({String.t() | nil, Ecto.UUID.t() | nil}, Draft.t(), String.t()) ::
          {:ok, struct()} | {:error, term()}
  def run({owner, draft_id}, %Draft{} = draft, title) do
    with {:ok, character} <- Character.build(draft),
         {:ok, session} <-
           GameSessions.create_session(%{
             adventure_id: draft.adventure_id,
             name: "#{title} · #{character["name"]}",
             character: character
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
end
