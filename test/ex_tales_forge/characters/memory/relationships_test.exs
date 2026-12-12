defmodule TalesForge.Characters.Memory.RelationshipsTest do
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.Characters.Memory
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.{Rows, Store}
  alias TalesForge.GameSessions
  alias TalesForge.Repo

  setup do
    {:ok, session} = GameSessions.create_session(%{name: "Facts", adventure_id: "tin_valley"})
    %{session: session}
  end

  defp facts(holder_id),
    do:
      Repo.all(
        from m in Memory.Entry,
          where: m.character_id == ^holder_id and m.kind == "relationship"
      )

  test "two facts of one pair hold different scores, and each read is the holder's own",
       %{session: session} do
    brenna = Store.get_by_slug(session.id, "innkeep")
    elara = Store.get_by_slug(session.id, "elara_voss")

    {:ok, 0.6} = Relationships.put(session.id, "innkeep", 0.6)

    %Memory.Entry{}
    |> Memory.Entry.changeset(%{
      character_id: elara.id,
      target_character_id: brenna.id,
      kind: "relationship",
      tier: "fact",
      text: "Relationship score",
      score: -0.4
    })
    |> Repo.insert!()

    assert Relationships.score(brenna.id, elara.id) == 0.6
    assert Relationships.score(elara.id, brenna.id) == -0.4
    assert Rows.get(session.id, "innkeep").runtime_state["relationship_score"] == 0.6
    assert Relationships.toward_player([brenna.id, elara.id]) == %{brenna.id => 0.6}
  end

  test "a pair with no fact scores 0.0", %{session: session} do
    brenna = Store.get_by_slug(session.id, "innkeep")
    elara = Store.get_by_slug(session.id, "elara_voss")

    assert Relationships.score(brenna.id, elara.id) == 0.0
    assert Rows.get(session.id, "innkeep").runtime_state["relationship_score"] == 0.0
  end

  test "bump adds to one fact per pair", %{session: session} do
    brenna = Store.get_by_slug(session.id, "innkeep")

    assert {:ok, 0.25} = Relationships.bump(session.id, "innkeep", 0.25)
    assert {:ok, score} = Relationships.bump(session.id, "innkeep", 0.25)
    assert_in_delta score, 0.5, 1.0e-9
    assert [%{score: ^score, tier: "fact"}] = facts(brenna.id)
  end

  test "bump of an unknown NPC does nothing", %{session: session} do
    assert Relationships.bump(session.id, "nobody", 1.0) == {:ok, 0.0}
    assert Relationships.bump(session.id, "elara_voss", 1.0) == {:ok, 0.0}
  end

  test "memory reads leave out the facts", %{session: session} do
    brenna = Store.get_by_slug(session.id, "innkeep")
    {:ok, _} = Relationships.bump(session.id, "innkeep", 0.1)

    assert Store.list_memories(brenna) == []
  end
end
