defmodule TalesForge.Characters.Memory.RelationshipsTest do
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.Memory
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Store
  alias TalesForge.Game.Rules.Catalogue
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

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
    assert npc_score(session.id, "innkeep") == 0.6
  end

  # Issue 856: the fact is the only store. Changing it alone changes the
  # profile that the refusal rules read.
  test "the fact alone sets the profile score and the refusals", %{session: session} do
    profile = fn ->
      [npc] = Characters.notice_profiles(session.id, ["innkeep"])
      Map.put(npc, "personality_traits", %{"agreeableness" => 2})
    end

    {:ok, 0.5} = Relationships.put(session.id, "innkeep", 0.5)
    assert profile.()["relationship"] == 0.5
    refute Catalogue.refuses_gift?(profile.())
    refute Catalogue.refuses_trade?(profile.())

    {:ok, -0.5} = Relationships.put(session.id, "innkeep", -0.5)
    assert profile.()["relationship"] == -0.5
    assert Catalogue.refuses_gift?(profile.())
    assert Catalogue.refuses_trade?(profile.())
  end

  test "peer_id names a character of the same session by slug", %{session: session} do
    brenna = Store.get_by_slug(session.id, "innkeep")
    elara = Store.get_by_slug(session.id, "elara_voss")

    assert Relationships.peer_id(brenna.id, "elara_voss") == elara.id
    assert Relationships.peer_id(brenna.id, "nobody") == nil
    assert Relationships.peer_id(nil, "elara_voss") == nil
    assert Relationships.score(brenna.id, nil) == 0.0
  end

  test "a pair with no fact scores 0.0", %{session: session} do
    brenna = Store.get_by_slug(session.id, "innkeep")
    elara = Store.get_by_slug(session.id, "elara_voss")

    assert Relationships.score(brenna.id, elara.id) == 0.0
    assert npc_score(session.id, "innkeep") == 0.0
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
