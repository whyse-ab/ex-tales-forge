defmodule TalesForge.Game.CoinLineTest do
  @moduledoc """
  #833 (#662): a booked turn's GM entry carries its coin-change line, on the
  live payload (`TalesForge.Game.Records.Persist`) and when the story loads again
  (`TalesForge.Game.Sessions`).
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Game
  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  doctest TalesForge.Game.CoinLine

  test "a booked turn's GM entry carries coins, live and on reload" do
    {:ok, session} = Sessions.create_session(%{name: "Coins", adventure_id: "tin_valley"})

    adapters = %Effects{
      npc: fn _moment -> [] end,
      stream: fn _id, _chunk -> :ok end,
      gm: fn _gm -> {:ok, %GMReply{narrative: "Brenna sets down the stew."}} end
    }

    action = %{
      "overall_intent" => "buy a bowl of stew",
      "action" => %{
        "action_type" => "buy",
        "target" => "stew_bowl",
        "parameters" => %{"price_copper" => 5}
      }
    }

    assert {:ok, payload} =
             Turn.run(session.id, {"I'll have the stew, please.", action},
               adapters: adapters,
               flags: %{},
               role: :playtest
             )

    live = Enum.find(payload.entries, &(&1.role == "gm"))
    # The stew is eaten there, so no item is gained and the line has no reason.
    assert live.coins == "−5 copper"

    loaded = session.id |> Sessions.get_session!() |> Repo.preload([:turns, :scenes])
    reloaded = loaded |> Game.transcript() |> Enum.find(&(&1.role == "gm"))
    assert reloaded.coins == live.coins

    [turn] = loaded.turns
    assert Game.gm_entry(turn).coins == live.coins
  end
end
