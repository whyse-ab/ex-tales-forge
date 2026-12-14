defmodule TalesForge.Turn.Trade.TradeReplayC1b90ed0Test do
  @moduledoc """
  Issue #847: session c1b90ed0 (Elara, prod, 2026-12-10), replayed with the
  turn pipeline harness (`TalesForge.TurnPipeline.Replay`) from the recorded
  player text and the recorded Jev read of the buy. The GM is the mock GM
  with the prose of the session.

    * Turn 1: no trade. Brenna slides a free mug of ale over. The prose
      check logs one `prose mismatch` with the turn number and the goods.
    * Turn 2: Jev put the item in the target (`target: "stew_bowl"`). The
      engine books the stew at 5c on this first clear request.

    * Turn 3: the player asks the price. Jev read `buy` with
      `target: "innkeep"` and no item. The engine quotes the stew and
      moves nothing. Brenna's "Five copper for the stew" is a quote, not a
      coin mismatch.
    * Turn 4: the player pays ("Here is for the stew, ..."). Jev named no
      item, the words name the stew, and the stew was paid on turn 2: the
      engine refuses a second charge.
  """
  use TalesForge.DataCase, async: false

  import ExUnit.CaptureLog

  alias TalesForge.TurnPipeline.Replay

  @brenna_stock [
    %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2, "quantity" => 72},
    %{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5, "quantity" => 20},
    %{"id" => "bread_cheese", "name" => "Bread and Cheese", "price_copper" => 2, "quantity" => 30}
  ]

  @free_mug ~s("First one on the house for a civil tongue on a night like this." ) <>
              "Brenna slides a mug of ale over to you."

  @served_stew "Brenna takes your coins, lifts a shallow earthenware bowl " <>
                 "and sets the stew in front of you."

  @quoted_price ~s("Five copper for the stew, love, and it's hot from the pot ) <>
                  ~s(with good root vegetables and a bit of mutton.")

  # Not the prose of the session: there the stew was not paid on turn 2, so
  # turn 4 booked it. Here it is paid, and the GM is told nothing is owed.
  @already_paid "Brenna waves the coins away. \"The stew was yours at the first asking, " <>
                  "love, and it is paid.\" She wipes the bar and waits for your answer."

  @item %{
    "id" => "c1b90ed0",
    "pending_on" => ["replay_harness"],
    "context" => %{
      "world" => "1e9114ed",
      "location_id" => "valley_inn",
      "stock" => %{"innkeep" => @brenna_stock},
      "inventory" => [%{"id" => "travel_cloak", "name" => "travel cloak", "quantity" => 1}],
      "coins" => %{"copper" => 40, "silver" => 0, "gold" => 0},
      "clock_minute" => 1080
    },
    "turns" => [
      %{
        "text" => "Good evening. A bit chilly don't you say?",
        "gm_mock_prose" => @free_mug,
        "expect" => %{
          "intent" => %{"actions" => [%{"action" => "speak", "target" => "innkeep"}]},
          "outcome" => %{"coins_delta_copper" => 0, "items_added" => []},
          "post_check" => %{"mismatches" => 1},
          "mismatch_kinds" => ["item"]
        }
      },
      %{
        "text" => "that stew sounds nice, I'll have some of that please",
        "gm_mock_prose" => @served_stew,
        "expect" => %{
          "intent" => %{
            "actions" => [
              %{
                "action" => "buy",
                "target" => "stew_bowl",
                "parameters" => %{"price_copper" => 5}
              }
            ]
          },
          "outcome" => %{"accepted" => ["buy"], "rejected" => [], "coins_delta_copper" => -5},
          "post_check" => %{"mismatches" => 0}
        }
      },
      %{
        "text" => "thank you, how much for the stew?",
        "gm_mock_prose" => @quoted_price,
        "expect" => %{
          "intent" => %{
            "actions" => [%{"action" => "buy", "target" => "innkeep", "parameters" => %{}}]
          },
          "outcome" => %{"coins_delta_copper" => 0},
          "post_check" => %{"mismatches" => 0}
        }
      },
      %{
        "text" => "Here is for the stew, and yes I am looking for some gainful employment",
        "gm_mock_prose" => @already_paid,
        "expect" => %{
          "intent" => %{
            "actions" => [%{"action" => "buy", "target" => "innkeep", "parameters" => %{}}]
          },
          "outcome" => %{
            "accepted" => [],
            "rejected" => [%{"action" => "buy", "reason" => "rejected"}],
            "coins_delta_copper" => 0
          },
          "post_check" => %{"mismatches" => 0}
        }
      }
    ]
  }

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)
  end

  test "the stew is charged once, on turn 2, and the free mug of turn 1 is logged" do
    log = capture_log(fn -> assert Replay.run(@item) == :ok end)

    assert [line] = Regex.scan(~r/prose mismatch [^\n]*/, log) |> List.flatten()
    assert line =~ "turn=1 "
    assert line =~ "mug of ale"
  end
end
