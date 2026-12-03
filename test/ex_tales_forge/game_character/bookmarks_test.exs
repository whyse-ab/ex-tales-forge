defmodule TalesForge.GameCharacter.BookmarksTest do
  @moduledoc """
  The passages a player marks: only a GM turn of the character's own session,
  once per character and turn, with an excerpt read from the turn when listed.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.GameCharacter.Bookmarks
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.{CharacterBookmark, Turn}

  doctest TalesForge.GameCharacter.Bookmarks

  defp session(name) do
    {:ok, session} = GameSessions.create_session(%{name: name, adventure_id: "tin_valley"})
    session
  end

  defp turn(session, n, narrative) do
    %Turn{}
    |> Turn.changeset(%{
      game_session_id: session.id,
      turn_number: n,
      player_action: "I act #{n}",
      narrative: narrative
    })
    |> Repo.insert!()
  end

  setup do
    mine = session("Mine")
    other = session("Other")
    {:ok, mine: mine, other: other, cid: Bookmarks.character_id(mine.id)}
  end

  test "the player character of a session is found, and a stranger is not", %{cid: cid} do
    assert is_binary(cid)
    assert Bookmarks.character_id(Ecto.UUID.generate()) == nil
  end

  test "toggle marks, then unmarks, one row per character and turn", %{mine: mine, cid: cid} do
    t = turn(mine, 1, "Osric waves you in.")

    assert {:ok, :added, %Turn{id: id}} = Bookmarks.toggle(cid, t.id)
    assert id == t.id
    assert Repo.aggregate(CharacterBookmark, :count) == 1
    assert Bookmarks.marked_ids(cid) == MapSet.new([t.id])

    assert {:ok, :removed, _} = Bookmarks.toggle(cid, t.id)
    assert Repo.aggregate(CharacterBookmark, :count) == 0
    assert {:ok, :added, _} = Bookmarks.toggle(cid, t.id)
  end

  test "the unique index refuses a second row for the same pair", %{mine: mine, cid: cid} do
    t = turn(mine, 1, "A door.")
    attrs = %{character_id: cid, turn_id: t.id}

    assert {:ok, _} = %CharacterBookmark{} |> CharacterBookmark.changeset(attrs) |> Repo.insert()

    assert {:error, changeset} =
             %CharacterBookmark{} |> CharacterBookmark.changeset(attrs) |> Repo.insert()

    assert %{character_id: ["has already been taken"]} = errors_on(changeset)
  end

  test "a turn of another session, a missing turn, a bad id and an empty turn are refused", %{
    mine: mine,
    other: other,
    cid: cid
  } do
    foreign = turn(other, 1, "Not yours.")
    empty = turn(mine, 1, "")
    pending = turn(mine, 2, nil)

    for id <- [foreign.id, Ecto.UUID.generate(), "not-a-uuid", empty.id, pending.id, nil, 7] do
      assert Bookmarks.toggle(cid, id) == {:error, :not_found}, inspect(id)
    end

    assert Repo.aggregate(CharacterBookmark, :count) == 0
  end

  test "a character that is not the session's player cannot mark", %{mine: mine} do
    t = turn(mine, 1, "A door.")

    npc =
      TalesForge.GameCharacter.Store.list_for_session(mine.id)
      |> Enum.find(&(&1.controller == "gm"))

    assert Bookmarks.toggle(npc.id, t.id) == {:error, :not_found}
  end

  test "fetch_marked only gives back a marked turn", %{mine: mine, cid: cid} do
    t = turn(mine, 1, "A door.")
    assert Bookmarks.fetch_marked(cid, t.id) == {:error, :not_found}

    {:ok, :added, _} = Bookmarks.toggle(cid, t.id)
    assert {:ok, %Turn{}} = Bookmarks.fetch_marked(cid, t.id)
  end

  test "list is in story order and reads its excerpt from the turn now", %{mine: mine, cid: cid} do
    late = turn(mine, 3, "The road\nnorth   is long.")
    early = turn(mine, 1, "Osric waves you in.")
    {:ok, :added, _} = Bookmarks.toggle(cid, late.id)
    {:ok, :added, _} = Bookmarks.toggle(cid, early.id)

    assert [
             %{turn_id: early_id, turn_number: 1, excerpt: "Osric waves you in."},
             %{turn_number: 3, excerpt: "The road north is long."}
           ] = Bookmarks.list(cid)

    assert early_id == early.id

    early |> Ecto.Changeset.change(narrative: "Osric frowns.") |> Repo.update!()
    assert [%{excerpt: "Osric frowns."}, _] = Bookmarks.list(cid)
  end

  test "the table has no text column: nothing of the passage is copied" do
    assert CharacterBookmark.__schema__(:fields) ==
             [:id, :character_id, :turn_id, :inserted_at]
  end

  test "a bookmark goes with its turn and with its character", %{mine: mine, cid: cid} do
    t1 = turn(mine, 1, "One.")
    t2 = turn(mine, 2, "Two.")
    {:ok, :added, _} = Bookmarks.toggle(cid, t1.id)
    {:ok, :added, _} = Bookmarks.toggle(cid, t2.id)

    Repo.delete!(t1)
    assert Repo.aggregate(CharacterBookmark, :count) == 1

    Repo.delete!(Repo.get!(TalesForge.Schemas.GameCharacter, cid))
    assert Repo.aggregate(CharacterBookmark, :count) == 0
  end
end
