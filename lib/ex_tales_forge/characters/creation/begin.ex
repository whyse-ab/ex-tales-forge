defmodule TalesForge.Characters.Creation.Begin do
  @moduledoc """
  "Begin the tale": the creation draft becomes a character and a game session,
  once its parts are ready. A temporary step of slice 2c, until the sealed page (slice 3).

  The character comes from `Begin.Character`, which asks
  `TalesForge.Characters.Creation.Derive`: the parts'
  canon ids, name and leanings and the draft's seed give the stats, skills and
  OCEAN (the picks of `TalesForge.Characters.Creation.LiveSheet`, the same ones
  the page shows). It does not use the old step-by-step draft functions. The
  Story part (`backstory`), the transcript and, when they are set, the Look
  (`appearance`), Carry (`personality`) and Sex parts go into the character
  map next to the sheet (docs/ui-suggestions/2026-12-03-character-creation,
  "Data"). The session is made with `TalesForge.Game.create_session/1`
  and the stored draft that began it (only that row, by id, and only while it is
  the version the page saw) is deleted with it; the player's other drafts stay.
  """

  require Logger

  alias TalesForge.Characters.Creation.Begin.{Character, Session}
  alias TalesForge.Characters.Creation.Draft

  @doc """
  Creates the session for `draft` once its parts are ready (people, class,
  origin and a name; `TalesForge.Characters.Creation.Parts.ready?/1`), whether or
  not the GM has agreed. `row` is `{owner, draft_id, stamp}`: the stored row of
  the draft and the stamp the page last saw (all `nil` when it was never
  stored). The row is taken only while it still has that stamp, in the same
  transaction as the session (`TalesForge.Characters.Creation.Begin.Session`); a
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

defmodule TalesForge.Characters.Creation.Begin.Character do
  @moduledoc """
  The character map `TalesForge.Characters.Creation.Begin` starts the tale
  with: the sheet `TalesForge.Characters.Creation.Derive` makes from the draft's
  parts (`TalesForge.Characters.Creation.LiveSheet.picks/1`), merged with what
  the page and the talk leave (`TalesForge.Characters.Creation.Story`), and the
  items the player's own Carry names (`TalesForge.Characters.Creation.Kit.with_carry/2`).
  """

  alias TalesForge.Characters.Creation.{Derive, Draft, Kit, LiveSheet, Parts, Story}

  @doc "The character for `draft`, or `{:error, :not_ready}` before its parts are ready."
  @spec build(Draft.t()) :: {:ok, map()} | {:error, term()}
  def build(%{conversation: talk, parts: parts} = draft) do
    with true <- Parts.ready?(parts) || {:error, :not_ready},
         {:ok, sheet} <- Derive.character(draft.adventure_id, LiveSheet.picks(draft)) do
      {:ok, Map.merge(Kit.with_carry(sheet, parts), Story.build(parts, talk))}
    end
  end
end

defmodule TalesForge.Characters.Creation.Begin.Session do
  @moduledoc """
  The session of `TalesForge.Characters.Creation.Begin`, made in one transaction
  with taking the draft's row: if the row changed since the page saw it,
  nothing is made and the answer is `{:error, :stale}`; if the session cannot
  be made, the row stays.

  The row is taken with `TalesForge.Characters.Drafts.claim/2`.
  """
  alias TalesForge.Characters.Drafts
  alias TalesForge.Game
  alias TalesForge.Repo

  @doc "Takes the row `{owner, id, seen}` and creates the session from `attrs` (`TalesForge.Game.create_session/1`)."
  @spec create({String.t() | nil, Ecto.UUID.t() | nil, DateTime.t() | nil}, map()) ::
          {:ok, struct()} | {:error, term()}
  def create({owner, id, seen}, attrs) do
    Repo.transaction(fn ->
      with :ok <- Drafts.claim({owner, id}, seen),
           {:ok, session} <- Game.create_session(attrs) do
        session
      else
        failed -> Repo.rollback(reason(failed))
      end
    end)
  end

  defp reason({:error, reason}), do: reason
  defp reason(:stale), do: :stale
end

defmodule TalesForge.Characters.Creation.Story do
  @moduledoc """
  What the creation page leaves on the character, next to the sheet that
  `TalesForge.Characters.Creation.Derive` makes
  (docs/ui-suggestions/2026-12-03-character-creation, "Data"): the story
  part (`backstory`), the transcript and, when they are set, the Look part
  (`appearance`, for a later portrait), the Carry part (`personality`) and the
  Sex part (`sex`). A part that is not set is not a key. Used by
  `TalesForge.Characters.Creation.Begin`.
  """

  alias TalesForge.Characters.Creation.Parts

  @texts [{"appearance", "look"}, {"personality", "carry"}, {"sex", "sex"}]

  @doc "The keys to merge into the character map, from the draft's `parts` and its `talk`."
  @spec build(Parts.t(), map() | nil) :: %{optional(String.t()) => term()}
  def build(parts, talk) do
    for {name, key} <- @texts,
        value = Parts.value(parts, key),
        into: %{"backstory" => Parts.value(parts, "paragraph"), "transcript" => transcript(talk)},
        do: {name, value}
  end

  # A draft made only with the form and the GM suggestions has no conversation.
  defp transcript(nil), do: []

  defp transcript(talk),
    do: for({role, text} <- talk.turns, do: %{"role" => to_string(role), "text" => text})
end
