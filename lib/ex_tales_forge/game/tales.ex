defmodule TalesForge.Game.Tales.Tale do
  @moduledoc """
  One row of "Your tales": a session being played (`kind: :session`) or a
  character draft that has not begun a tale yet (`kind: :draft`).
  `name` is the character's name, `nil` when there is none. `status` says
  where the tale stands; the home page turns it into words.
  """

  @enforce_keys [:kind, :id, :adventure_title, :place, :status, :updated_at]
  defstruct [:kind, :id, :adventure_id, :adventure_title, :name, :place, :status, :updated_at]

  @type status :: :active | :paused | :ended | :dead | :unfinished

  @type t :: %__MODULE__{
          kind: :session | :draft,
          id: Ecto.UUID.t(),
          adventure_id: String.t() | nil,
          adventure_title: String.t(),
          name: String.t() | nil,
          place: String.t(),
          status: status(),
          updated_at: DateTime.t()
        }
end

defmodule TalesForge.Game.Tales do
  @moduledoc """
  "Your tales" on the home page: the sessions and the open character drafts
  that a viewer may see, as one list, last played first (`updated_at`).

  Who may see what is decided in one place, `scope/2`:

    * a draft belongs to its owner, so a viewer sees only their own drafts;
    * a team member sees every session; anyone else sees only the sessions
      with their `owner` key (an X player's id, or `"reviewer:<id>"`).

  `open!/2` applies the same rule to one session (`/play/:id`).
  """

  import Ecto.Query, only: [limit: 2, order_by: 2, where: 3]

  alias TalesForge.Characters
  alias TalesForge.Characters.Creation.Parts
  alias TalesForge.Characters.Drafts.Listing
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Tales.Tale
  alias TalesForge.Repo
  alias TalesForge.World.Adventures

  # More than the home page shows; "Show older tales" reveals the rest.
  @max 50

  defmodule Viewer do
    @moduledoc "Who is looking: their `owner` key (as on their drafts and sessions), whether they are on the team, and the name the header shows (`TalesForge.Accounts.PlayerAuth`)."
    @enforce_keys [:owner, :team?]
    defstruct [:owner, :team?, :label]

    @type t :: %__MODULE__{owner: String.t(), team?: boolean(), label: String.t() | nil}
  end

  @resumable [:active, :paused, :unfinished]

  @doc """
  The viewer's most recent resumable tale (`:active` or `:paused` session,
  or `:unfinished` character draft), or `nil` when there is none.
  """
  @spec latest_active(Viewer.t()) :: Tale.t() | nil
  def latest_active(%Viewer{} = viewer) do
    viewer
    |> list()
    |> Enum.find(&(&1.status in @resumable))
  end

  defmodule NotFound do
    @moduledoc "The session is another player's: a 404, the same as a missing one."
    defexception message: "game session not found", plug_status: 404
  end

  @doc "The session with `id` when `viewer` may open it (a team member, or the session's owner). Raises a 404 otherwise."
  @spec open!(Ecto.UUID.t(), Viewer.t()) :: GameSession.t()
  def open!(id, viewer) do
    session = Sessions.get_session!(id)
    if visible?(session, viewer), do: session, else: raise(NotFound)
  end

  defp visible?(_session, %Viewer{team?: true}), do: true
  defp visible?(%GameSession{owner: owner}, %Viewer{owner: owner}) when is_binary(owner), do: true
  defp visible?(_session, _viewer), do: false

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
    |> Characters.put_sheets()
    |> Enum.map(&session_tale(&1, titles))
  end

  # The one place that says which sessions a viewer sees.
  defp scope(query, %Viewer{team?: true}), do: query
  defp scope(query, %Viewer{owner: owner}), do: where(query, [s], s.owner == ^owner)

  defp session_tale(%GameSession{world_state: world} = session, titles) do
    adventure_id = world["adventure_id"]

    %Tale{
      kind: :session,
      id: session.id,
      adventure_id: adventure_id,
      adventure_title: Map.get(titles, adventure_id, "A tale"),
      name: blank_to_nil(get_in(world, ["character", "name"])),
      place: place(titles, adventure_id, world["location_name"]),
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
        adventure_title: Map.get(titles, draft.adventure_id, "A tale"),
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

  defp blank_to_nil(value) when is_binary(value), do: value |> String.trim() |> present()

  defp blank_to_nil(_), do: nil

  defp present(""), do: nil
  defp present(text), do: text
end
