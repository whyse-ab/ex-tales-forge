defmodule TalesForge.Characters.Mind.StoreTest do
  @moduledoc """
  #1231 (decision 0116): persistence edge tests for `TalesForge.Characters.Mind.Store`
  (via `TalesForge.Characters.compute_mind/3` and `apply_mind_deltas/3`).
  """
  use TalesForge.DataCase, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Characters
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Game.Sessions

  @aldo_id Ids.character_ids() |> Enum.find(&String.starts_with?(&1, "aldo"))
  @witnesses List.wrap(hd(hd(Ids.character(@aldo_id)["postures"])["when"]["witnesses_present"]))

  @pins ["wagon_pin", "water_gate_pin"]

  describe "compute_mind/3 and apply_mind_deltas/3" do
    test "applying deltas for the same turn number twice changes persisted state only once" do
      {:ok, game} = Sessions.create_session(%{adventure_id: "tin_valley"})

      move = %{items: @pins, witnesses: @witnesses, command: :say, turn_number: 3}
      {deltas, strategy} = Characters.compute_mind(game.id, @aldo_id, move)

      assert :ok == Characters.apply_mind_deltas(game.id, @aldo_id, deltas)
      aldo_after_first = Characters.get(game.id, @aldo_id)

      trust_after_first =
        Relationships.score(aldo_after_first.row.id, Relationships.player_id(game.id))

      # Applying the same deltas (same turn_number) a second time is a no-op.
      assert :ok == Characters.apply_mind_deltas(game.id, @aldo_id, deltas)
      aldo_after_second = Characters.get(game.id, @aldo_id)

      trust_after_second =
        Relationships.score(aldo_after_second.row.id, Relationships.player_id(game.id))

      assert trust_after_first < deltas.trust_before
      assert trust_after_second == trust_after_first
      assert aldo_after_second.row.mood == deltas.mood
      assert aldo_after_second.row.runtime["posture"] == "exposed_publicly_cornered"
      assert aldo_after_second.row.runtime["strategy"] == strategy
      assert aldo_after_second.row.runtime["mind_turn"] == 3
    end

    test "returns nil on compute and :ok on apply for an unknown character" do
      {:ok, game} = Sessions.create_session(%{adventure_id: "tin_valley"})

      assert Characters.compute_mind(game.id, "nobody", %{kind: :neutral}) == nil
      assert Characters.apply_mind_deltas(game.id, "nobody", %{changed?: false}) == :ok
    end
  end
end
