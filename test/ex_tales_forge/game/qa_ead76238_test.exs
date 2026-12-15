defmodule TalesForge.Game.QaEad76238Test do
  @moduledoc """
  Regression fixtures from Gentry's playtest QA on 2026-10-14 07:13
  (session ead76238, Crossroads Hamlet, `TURN_APPLY_OUTCOMES=on`):
  `test/fixtures/qa/gentry_ead76238.json` has the player text, the Jev read
  and the stored GM prose of each turn.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Checks.ProseCheck
  alias TalesForge.Game.Sessions

  @fixture "test/fixtures/qa/gentry_ead76238.json" |> File.read!() |> Jason.decode!()

  setup do
    {:ok, session} = Sessions.create_session(%{name: "QA", adventure_id: "crossroads_ledger"})
    world = session.world_state

    world =
      world
      |> Map.put("location_id", "weary_pilgrim")
      |> put_in(["character", "location_id"], "weary_pilgrim")

    %{session: %{session | world_state: world}}
  end

  defp fixture(n), do: Enum.find(@fixture["turns"], &(&1["turn"] == n))

  test "turn 1: /go old mill keeps the character here with one refusal",
       %{session: session} do
    me = TalesForge.Game.Chronicle.Cast.player(session.id)
    said = TalesForge.Game.slash_command(session.id, me, "/go old mill")

    assert {:refused, reason} = said.outcome
    assert reason =~ "there's no old mill you know of"

    assert Repo.get!(TalesForge.Game.Schemas.GameSession, session.id).world_state["location_id"] ==
             "weary_pilgrim"
  end

  test "turn 2: /go weary pilgrim while in the inn plays no walk", %{session: session} do
    me = TalesForge.Game.Chronicle.Cast.player(session.id)

    assert %{outcome: {:refused, _}} =
             TalesForge.Game.slash_command(session.id, me, "/go weary pilgrim")

    assert Repo.get!(TalesForge.Game.Schemas.GameSession, session.id).world_state["location_id"] ==
             "weary_pilgrim"
  end

  test "turn 11: the false kill claim gets a correction" do
    [claim] = PremiseCheck.claims(fixture(11)["player_action"])
    assert claim.kind == :kill
    assert claim.target =~ "bandit chief"

    [finding] =
      PremiseCheck.check(fixture(11)["player_action"], %{
        inventory: [],
        coins: %{},
        combat_wins: 0
      })

    assert finding.correction =~ "Invent no bounty, reward, token or story"
  end

  test "turns 11 and 13: items handed over in the prose and not in the record are bugs" do
    record = %{
      "coins" => %{"delta_copper" => 0},
      "items" => %{"gained" => [], "lost" => []},
      "location" => %{"from" => "weary_pilgrim", "to" => "weary_pilgrim"},
      "clock" => %{"tick_before" => 106, "tick_after" => 107}
    }

    for n <- [11, 13] do
      kinds = fixture(n)["gm_prose"] |> ProseCheck.check(record) |> Enum.map(& &1.kind)
      assert :item in kinds, "turn #{n}"
    end
  end
end
