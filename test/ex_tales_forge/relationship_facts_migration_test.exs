defmodule TalesForge.RelationshipFactsMigrationTest do
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.Characters.Memory
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.{Rows, Store}
  alias TalesForge.GameSessions
  alias TalesForge.Repo

  @migration "priv/repo/migrations/20261212120000_relationship_facts.exs"

  setup_all do
    [{mod, _}] = Code.require_file(@migration)
    %{mod: mod}
  end

  defp set_old(session_id, slug, relationships, runtime) do
    row = Store.get_by_slug(session_id, slug)

    Repo.query!("UPDATE characters SET relationships = $1, runtime = $2 WHERE id = $3", [
      relationships,
      Map.merge(row.runtime, runtime),
      Ecto.UUID.dump!(row.id)
    ])
  end

  test "the backfill makes one fact per NPC from the old stores", %{mod: mod} do
    {:ok, session} = GameSessions.create_session(%{name: "Backfill", adventure_id: "tin_valley"})
    Repo.delete_all(from m in Memory.Entry, where: m.kind == "relationship")

    set_old(session.id, "innkeep", %{"elara_voss" => 0.7}, %{"relationship_score" => 0.1})
    set_old(session.id, "smith", %{}, %{"relationship_score" => 0.3})
    set_old(session.id, "cobb", %{}, %{})

    run = fn -> Enum.each(mod.backfill_statements(), &Repo.query!/1) end
    run.()
    run.()

    npcs = Rows.slugs(session.id)

    assert Repo.aggregate(from(m in Memory.Entry, where: m.kind == "relationship"), :count) ==
             length(npcs)

    scores = Map.new(Rows.list(session.id), &{&1.npc_id, &1.runtime_state["relationship_score"]})
    assert scores["innkeep"] == 0.7
    assert scores["smith"] == 0.3
    assert scores["cobb"] == 0.0

    elara = Store.get_by_slug(session.id, "elara_voss")
    assert Relationships.score(Store.get_by_slug(session.id, "innkeep").id, elara.id) == 0.7
    refute Map.has_key?(Store.get_by_slug(session.id, "smith").runtime, "relationship_score")
  end
end
