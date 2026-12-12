defmodule TalesForge.NPCTest do
  use TalesForge.DataCase, async: false
  alias TalesForge.GameCharacter.{Relationships, Rows, Store}

  alias TalesForge.GameCharacter.Roster
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas
  doctest TalesForge.GameCharacter.Person
  doctest TalesForge.GameCharacter.Attrs

  test "create_session seeds the NPCs' character rows from priv/npcs" do
    assert {:ok, session} = GameSessions.create_session(%{name: "NPC Seed"})

    row = Repo.get_by(Schemas.GameCharacter, game_session_id: session.id, slug: "marta_kellen")
    assert row.controller == "gm"
    assert row.origin == %{"source" => "pack", "definition_id" => "marta_kellen"}
    assert row.location_id == "weary_pilgrim"
    assert row.runtime["memories"] == []

    inst = Rows.get(session.id, "marta_kellen")
    assert inst.personality["name"] == "Marta Kellen"
    assert inst.runtime_state["location_id"] == "weary_pilgrim"
    assert relationship(session.id, "marta_kellen") == 0.0
    assert "marta_kellen" in session.world_state["present_npcs"]

    henrik = Rows.get(session.id, "worried_merchant")
    assert henrik.personality["name"] == "Henrik Bale"
    assert henrik.runtime_state["location_id"] == "crossroads_square"
  end

  test "sync_present_npcs only lists NPCs at current location" do
    assert {:ok, session} = GameSessions.create_session(%{name: "NPC Presence"})

    assert ["marta_kellen"] = Roster.sync_present_npcs(session.id, "weary_pilgrim")
    assert ["worried_merchant"] = Roster.sync_present_npcs(session.id, "crossroads_square")

    inst = Rows.get(session.id, "marta_kellen")

    Rows.update!(inst, Map.put(inst.runtime_state, "location_id", "crossroads_square"))

    assert ["marta_kellen", "worried_merchant"] =
             Roster.sync_present_npcs(session.id, "crossroads_square")
             |> Enum.sort()

    assert [] = Roster.sync_present_npcs(session.id, "weary_pilgrim")
  end

  # The NPC's score toward the player character, read from its fact.
  defp relationship(session_id, slug),
    do:
      Relationships.score(
        Store.get_by_slug(session_id, slug).id,
        Relationships.player_id(session_id)
      )
end
