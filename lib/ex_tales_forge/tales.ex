defmodule TalesForge.Tales do
  @moduledoc """
  "Your tales" on the home page: the sessions and the open character drafts
  that a viewer may see, as one list, last played first (`updated_at`).

  Who may see what is decided in one place, `scope/2`:

    * a draft belongs to its owner, so a viewer sees only their own drafts;
    * `game_sessions` has no owner column yet, so a team member sees every
      session, and anyone else sees none. When the column arrives, its filter
      goes into the second clause of `scope/2`, and nothing else changes.
  """

  import Ecto.Query, only: [limit: 2, order_by: 2, where: 3]

  alias TalesForge.CharacterCreation.Parts
  alias TalesForge.CharacterDrafts.Listing
  alias TalesForge.Game.Adventures
  alias TalesForge.GameCharacter.Store
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.GameSession
  alias TalesForge.Tales.Tale

  # More than the home page shows; "Show older tales" reveals the rest.
  @max 50

  defmodule Viewer do
    @moduledoc "Who is looking: their `owner` key (as on their drafts) and whether they are on the team."
    @enforce_keys [:owner, :team?]
    defstruct [:owner, :team?]

    @type t :: %__MODULE__{owner: String.t(), team?: boolean()}
  end

  @doc "Starts a tale at once as the pack's ready-made character; `:error` when the adventure is not offered or the session cannot start."
  @spec quick_start(String.t()) :: {:ok, Ecto.UUID.t()} | :error
  def quick_start(adventure) do
    with {:ok, %Adventures{id: id}} <- Adventures.fetch(adventure),
         {:ok, session} <- GameSessions.create_session(%{adventure_id: id}) do
      {:ok, session.id}
    else
      _ -> :error
    end
  end

  @doc "`list/1` for a team member (the home page is team-only until X sign-in)."
  @spec for_team_member(String.t()) :: [Tale.t()]
  def for_team_member(owner), do: list(%Viewer{owner: owner, team?: true})

  @doc "The viewer's tales, last played first."
  @spec list(Viewer.t()) :: [Tale.t()]
  def list(%Viewer{} = viewer) do
    titles = Map.new(Adventures.list(), &{&1.id, &1.title})

    (session_tales(viewer, titles) ++ draft_tales(viewer, titles))
    |> Enum.sort_by(& &1.updated_at, {:desc, DateTime})
    |> Enum.take(@max)
  end

  defp session_tales(viewer, titles) do
    GameSession
    |> scope(viewer)
    |> order_by(desc: :updated_at, desc: :id)
    |> limit(@max)
    |> Repo.all()
    |> Store.put_sheets()
    |> Enum.map(&session_tale(&1, titles))
  end

  # The one place that says which sessions a viewer sees.
  defp scope(query, %Viewer{team?: true}), do: query
  defp scope(query, %Viewer{}), do: where(query, [s], false)

  defp session_tale(%GameSession{world_state: world} = session, titles) do
    %Tale{
      kind: :session,
      id: session.id,
      name: blank_to_nil(get_in(world, ["character", "name"])),
      place: place(titles, world["adventure_id"], world["location_name"]),
      status: status(session.status),
      updated_at: session.updated_at
    }
  end

  defp draft_tales(%Viewer{owner: owner}, titles) do
    for {id, draft, updated_at} <- Listing.owned(owner) do
      %Tale{
        kind: :draft,
        id: id,
        adventure_id: draft.adventure_id,
        name: blank_to_nil(Parts.value(draft.parts, "name")),
        place: place(titles, draft.adventure_id, nil),
        status: :unfinished,
        updated_at: updated_at
      }
    end
  end

  defp status("paused"), do: :paused
  defp status("completed"), do: :ended
  defp status("dead"), do: :dead
  defp status(_active), do: :active

  # "Tin Valley · Valley Inn". A place named for the nest is left out: the home
  # page carries no orc copy (Fredrik, 2026-12-05).
  defp place(titles, adventure_id, location) do
    title = Map.get(titles, adventure_id, "A tale")

    if blank_to_nil(location) && not Regex.match?(~r/\b(orc|nest)\b/i, location),
      do: "#{title} · #{location}",
      else: title
  end

  defp blank_to_nil(value) when is_binary(value),
    do: if(String.trim(value) == "", do: nil, else: String.trim(value))

  defp blank_to_nil(_), do: nil
end
