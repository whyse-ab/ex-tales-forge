defmodule TalesForge.CharacterCreation.Begin do
  @moduledoc """
  "Begin the tale": the creation draft becomes a character and a game session,
  once its parts are ready. A temporary step of slice 2c, until the sealed page (slice 3).

  The character comes from `Begin.Character`, which asks
  `TalesForge.CharacterCreation.Derive`: the parts'
  canon ids, name and leanings and the draft's seed give the stats, skills and
  OCEAN (the picks of `TalesForge.CharacterCreation.LiveSheet`, the same ones
  the page shows). It does not use the old step-by-step draft functions. The
  Story part (`backstory`), the transcript and, when they are set, the Look
  (`appearance`), Carry (`personality`) and Sex parts go into the character
  map next to the sheet (docs/ui-suggestions/2026-12-03-character-creation,
  "Data"). The session is made with `TalesForge.GameSessions.create_session/1`
  and the stored draft that began it (only that row, by id, and only while it is
  the version the page saw) is deleted with it; the player's other drafts stay.
  """

  require Logger

  alias TalesForge.CharacterCreation.Begin.{Character, Session}
  alias TalesForge.CharacterCreation.Draft

  @doc """
  Creates the session for `draft` once its parts are ready (people, class,
  origin and a name; `TalesForge.CharacterCreation.Parts.ready?/1`), whether or
  not the GM has agreed. `row` is `{owner, draft_id, stamp}`: the stored row of
  the draft and the stamp the page last saw (all `nil` when it was never
  stored). The row is taken only while it still has that stamp, in the same
  transaction as the session (`TalesForge.CharacterCreation.Begin.Session`); a
  row that changed meanwhile makes no session. `title` is the adventure's title
  (the session is named `"<title> · <name>"`). Returns `{:ok, session}`,
  `{:error, :stale}`, `{:error, :not_ready}`, or `{:error, reason}`.
  """
  @spec run({String.t() | nil, Ecto.UUID.t() | nil, DateTime.t() | nil}, Draft.t(), String.t()) ::
          {:ok, struct()} | {:error, term()}
  def run(row, %Draft{} = draft, title) do
    with {:ok, character} <- Character.build(draft),
         {:ok, session} <-
           Session.create(row, %{
             owner: elem(row, 0),
             adventure_id: draft.adventure_id,
             name: "#{title} · #{character["name"]}",
             character: character
           }) do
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
