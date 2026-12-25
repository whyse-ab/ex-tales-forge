defmodule TalesForge.Characters.Memory.RelationshipsTest do
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Characters
  alias TalesForge.Characters.Memory
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Store
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @player Ids.player_id()
  @keeper Ids.keeper_id()

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Facts", adventure_id: "tin_valley"})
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
    brenna = Store.get_by_slug(session.id, @keeper)
    elara = Store.get_by_slug(session.id, @player)

    {:ok, 0.6} = Relationships.put(session.id, @keeper, 0.6)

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
    assert npc_score(session.id, @keeper) == 0.6
  end

  # Issue 856 / #1231: the fact is the only store. Changing it alone changes the
  # score in the Mind tail (and stays out of the static sheet prefix).
  test "the fact alone sets the score in the Mind tail and stays out of the static sheet", %{
    session: session
  } do
    alias TalesForge.Characters.Mind

    {:ok, 0.5} = Relationships.put(session.id, @keeper, 0.5)
    {deltas_pos, _} = Characters.compute_mind(session.id, @keeper, %{kind: :neutral})
    assert Mind.tail(deltas_pos) =~ "Trust toward speaker: 0.50"
    refute Characters.sheet(session.id, @keeper, []) =~ ~s("relationship")

    {:ok, -0.5} = Relationships.put(session.id, @keeper, -0.5)
    {deltas_neg, _} = Characters.compute_mind(session.id, @keeper, %{kind: :neutral})
    assert Mind.tail(deltas_neg) =~ "Trust toward speaker: -0.50"
  end

  test "peer_id names a character of the same session by slug", %{session: session} do
    brenna = Store.get_by_slug(session.id, @keeper)
    elara = Store.get_by_slug(session.id, @player)

    assert Relationships.peer_id(brenna.id, @player) == elara.id
    assert Relationships.peer_id(brenna.id, "nobody") == nil
    assert Relationships.peer_id(nil, @player) == nil
    assert Relationships.score(brenna.id, nil) == 0.0
  end

  test "a pair with no fact seeds trust from the target's CHA", %{session: session} do
    brenna = Store.get_by_slug(session.id, @keeper)
    elara = Store.get_by_slug(session.id, @player)

    # Elara Hald has CHA 13 (average -> 0.0); Brenna has default CHA 10 (average -> 0.0).
    assert Relationships.score(brenna.id, elara.id) == 0.0
    assert Relationships.score(elara.id, brenna.id) == 0.0
    assert npc_score(session.id, @keeper) == 0.0
  end

  test "bump adds to one fact per pair starting from CHA first-impression trust", %{
    session: session
  } do
    brenna = Store.get_by_slug(session.id, @keeper)

    assert {:ok, 0.25} = Relationships.bump(session.id, @keeper, 0.25)
    assert {:ok, score} = Relationships.bump(session.id, @keeper, 0.25)
    assert_in_delta score, 0.5, 1.0e-9
    assert [%{score: ^score, tier: "fact"}] = facts(brenna.id)
  end

  test "bump of an unknown NPC does nothing", %{session: session} do
    assert Relationships.bump(session.id, "nobody", 1.0) == {:ok, 0.0}
    assert Relationships.bump(session.id, @player, 1.0) == {:ok, 0.0}
  end

  test "memory reads leave out the facts", %{session: session} do
    brenna = Store.get_by_slug(session.id, @keeper)
    {:ok, _} = Relationships.bump(session.id, @keeper, 0.1)

    assert Store.list_memories(brenna) == []
  end
end
