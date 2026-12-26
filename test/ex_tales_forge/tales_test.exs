defmodule TalesForge.TalesTest do
  use TalesForge.DataCase, async: true

  import Ecto.Query, only: [from: 2]

  alias TalesForge.Characters
  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Drafts
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Tales
  alias TalesForge.Game.Tales.Viewer
  alias TalesForge.Repo

  @team %Viewer{owner: "wren", team?: true}

  defp session!(name, updated_at) do
    {:ok, session} =
      Sessions.create_session(%{name: name, adventure_id: "tin_valley"})

    from(s in GameSession, where: s.id == ^session.id)
    |> Repo.update_all(set: [updated_at: updated_at])

    session
  end

  # Lightweight rows: the 50-row cap and the order need no seeded Chronicle (#1279).
  defp bare_session!(name, updated_at) do
    Repo.insert!(%GameSession{
      name: name,
      world_state: %{"adventure_id" => "tin_valley"},
      inserted_at: updated_at,
      updated_at: updated_at
    })
  end

  # create_session/1 seeds Elara at the Valley Inn; this sets the character row's name
  # (nil: no character row, as in a session from before characters had rows) and the place.
  defp set_world!(session, name, location) do
    character =
      from(c in Characters.Schemas.GameCharacter, where: c.game_session_id == ^session.id)

    if name,
      do: Repo.update_all(character, set: [name: name]),
      else: Repo.delete_all(character)

    world =
      session.id
      |> Sessions.get_session!()
      |> Map.fetch!(:world_state)
      |> Map.delete("character")
      |> Map.put("location_name", location)

    from(s in GameSession, where: s.id == ^session.id)
    |> Repo.update_all(set: [world_state: world])

    session
  end

  defp draft!(owner, updated_at) do
    {:ok, id} = Drafts.create(owner, CC.new("tin_valley", seed_key: owner))

    from(d in TalesForge.Characters.Drafts.StoredDraft, where: d.id == ^id)
    |> Repo.update_all(set: [updated_at: updated_at])

    id
  end

  test "sessions and drafts come as one list, last played first" do
    old = session!("Old", ~U[2026-12-01 10:00:00Z])
    new = session!("New", ~U[2026-12-05 10:00:00Z])
    draft = draft!("wren", ~U[2026-12-03 10:00:00Z])

    assert [{:session, new.id}, {:draft, draft}, {:session, old.id}] ==
             for(tale <- Tales.list(@team), do: {tale.kind, tale.id})
  end

  test "the sort is by updated_at, not by when the session began" do
    first = session!("First", ~U[2026-12-05 09:00:00Z])
    _second = session!("Second", ~U[2026-12-02 09:00:00Z])

    assert [%{id: id} | _] = Tales.list(@team)
    assert id == first.id
  end

  test "a draft belongs to its owner: another player's draft is never listed" do
    mine = draft!("wren", ~U[2026-12-03 10:00:00Z])
    _theirs = draft!("tove", ~U[2026-12-04 10:00:00Z])

    assert [%{kind: :draft, id: ^mine}] = Tales.list(@team)
  end

  test "the filter seam: a viewer who is not on the team sees no session" do
    session!("Someone's", ~U[2026-12-05 10:00:00Z])
    mine = draft!("wren", ~U[2026-12-03 10:00:00Z])

    assert [%{kind: :draft, id: ^mine}] = Tales.list(%Viewer{owner: "wren", team?: false})
    assert Tales.list(%Viewer{owner: "nobody", team?: false}) == []
  end

  test "a row reads: the sheet name, the place, and the status in a word" do
    session = session!("Tin Valley", ~U[2026-12-05 10:00:00Z])
    set_world!(session, " Merrin ", "Market Square")
    from(s in GameSession, where: s.id == ^session.id) |> Repo.update_all(set: [status: "dead"])

    assert [%{name: "Merrin", place: "Swords of Tin Valley · Market Square", status: :dead}] =
             Tales.list(@team)
  end

  test "an unnamed hero has no name, and a place named for the nest is left out" do
    "Tin Valley" |> session!(~U[2026-12-05 10:00:00Z]) |> set_world!(nil, "Orc nest")

    assert [%{name: nil, place: "Swords of Tin Valley", status: :active}] = Tales.list(@team)
  end

  test "at most 50 are listed, newest first" do
    for n <- 1..55, do: bare_session!("S#{n}", DateTime.add(~U[2026-11-01 00:00:00Z], n, :hour))

    tales = Tales.list(@team)
    assert length(tales) == 50

    assert Enum.map(tales, & &1.updated_at) ==
             Enum.sort(Enum.map(tales, & &1.updated_at), {:desc, DateTime})
  end
end
