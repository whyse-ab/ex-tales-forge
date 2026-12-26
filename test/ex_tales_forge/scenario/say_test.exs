defmodule TalesForge.Scenario.SayTest do
  @moduledoc "`/say` as a script of typed commands (#964). No Jev, no LLM."
  use TalesForge.DataCase, async: true

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Scenario

  @keeper Ids.keeper_id()
  @steward Ids.character_ids()
           |> Enum.find(
             &(Ids.character(&1)["default_location_id"] == Ids.sibling_place_id() and
                 &1 != @keeper)
           )
  @ale Ids.inventory_item_id(@keeper, "Ale")

  defp brenna(s), do: id(s, @keeper)

  # Since #1001 a new tale has five more people in the common room. These
  # tests need Brenna as the only other person there, so the five go out.
  defp brenna_alone do
    s = new(:tin_valley)

    out = Ids.character_ids() -- [@keeper]

    seed(
      s,
      for(
        slug <- out,
        do: %{"fact" => "at", "thing" => id(s, slug), "place" => Ids.sibling_place_id()}
      )
    )
  end

  test "/say books one said fact with the words as typed and uses one tick" do
    s = play(new(:tin_valley), ["/say Good evening, mam to brenna"])

    assert_booked(s, [
      %{
        "fact" => "said",
        "speaker" => s.actor,
        "listener" => brenna(s),
        "words" => "Good evening, mam"
      }
    ])

    assert Scenario.last(s).tick == Scenario.last(s).tick_before + 1
    assert {:said, "You say to Brenna Holt: \"Good evening, mam\""} = Scenario.last(s).outcome
  end

  test "with Brenna the only other person here, /say Hello speaks to her" do
    s = play(brenna_alone(), ["/say Hello"])
    assert_booked(s, [%{"fact" => "said", "listener" => brenna(s), "words" => "Hello"}])
  end

  test "\"to\" that names no person is part of the words" do
    s = play(brenna_alone(), ["/say Welcome to the inn"])

    assert_booked(s, [
      %{"fact" => "said", "listener" => brenna(s), "words" => "Welcome to the inn"}
    ])
  end

  test "at the Tin Valley start, words to the room go to Brenna, with no engine text" do
    s = play(new(:tin_valley), ["'evening! cold night isnt?"])

    assert_booked(s, [
      %{
        "fact" => "said",
        "speaker" => s.actor,
        "listener" => brenna(s),
        "words" => "evening! cold night isnt?"
      }
    ])

    assert {:said, reply} = Scenario.last(s).outcome
    assert reply == "You say to the room: \"evening! cold night isnt?\""
    refute reply =~ ~r/engine/i
  end

  test "a price question to the room goes to Brenna and opens her offer" do
    s = play(new(:tin_valley), ["'what does ale cost?"])

    assert_booked(s, [
      %{"fact" => "said", "listener" => brenna(s)},
      %{
        "fact" => "offer",
        "status" => "proposed",
        "proposed_by" => brenna(s),
        "exchange" => %{
          "holder_a" => "bar_counter",
          "holder_b" => s.actor,
          "out_a" => %{"items" => %{@ale => 1}},
          "out_b" => %{"coins" => 2}
        }
      }
    ])
  end

  test "a named listener still gets the words when more people are here" do
    s = brenna_alone()
    s = seed(s, [%{"fact" => "at", "thing" => id(s, @steward), "place" => Ids.start_place_id()}])

    s = play(s, ["/say Hello to osric vane"])
    assert_booked(s, [%{"fact" => "said", "listener" => id(s, @steward)}])
  end

  test "with nobody here, /say is refused in plain words" do
    s = brenna_alone()
    s = seed(s, [%{"fact" => "at", "thing" => brenna(s), "place" => Ids.sibling_place_id()}])

    s = play(s, ["/say Hello"])
    assert_refused(s, "nobody here hears you")
  end

  test "the full name names the listener too" do
    s = play(new(:tin_valley), ["/say Good evening, mam to brenna holt"])

    assert_booked(s, [
      %{"fact" => "said", "listener" => brenna(s), "words" => "Good evening, mam"}
    ])
  end

  for {short, long} <- [
        {"'Good evening", "/say Good evening"},
        {"'Hello to brenna", "/say Hello to brenna"}
      ] do
    test "the ' shortcut: #{short} books the same said fact as #{long}" do
      short = play(brenna_alone(), [unquote(short)])
      long = play(brenna_alone(), [unquote(long)])
      [said] = Scenario.last(long).booked

      assert_booked(short, [
        %{"fact" => "said", "listener" => brenna(short), "words" => said.payload["words"]}
      ])

      assert said.payload["listener"] == brenna(long)
      assert Scenario.last(short).tick == Scenario.last(short).tick_before + 1
    end
  end

  test "a listener who is not here is refused, and a bare /say asks what to say" do
    s = play(new(:tin_valley), ["/say Hello to osric vane"])
    assert_refused(s, "you see no osric vane here")

    s = play(s, ["/say"])
    assert_clarify(s, %{verb: "say", argument: :words, problem: :missing})
  end

  describe "a price question to a seller (#989, decision 0053)" do
    test "opens the seller's offer of the item at the stock price, after the said fact" do
      s = play(new(:tin_valley), ["/say what does ale cost? to brenna"])

      assert_booked(s, [
        %{"fact" => "said", "listener" => brenna(s), "words" => "what does ale cost?"},
        %{
          "fact" => "offer",
          "status" => "proposed",
          "proposed_by" => brenna(s),
          "to" => s.actor,
          "exchange" => %{
            "holder_a" => "bar_counter",
            "holder_b" => s.actor,
            "out_a" => %{"items" => %{@ale => 1}},
            "out_b" => %{"coins" => 2}
          }
        }
      ])

      assert Scenario.last(s).tick == Scenario.last(s).tick_before + 1
      assert {:said, reply} = Scenario.last(s).outcome
      assert reply =~ "Brenna Holt offers the Ale for 2 copper."
    end

    test "then /accept buys it at that price" do
      s = new(:tin_valley)
      purse = Facts.purse(rows(s), s.actor)
      s = play(s, ["/say what does ale cost? to brenna", "/accept"])

      assert {:ok, _bought} = Scenario.last(s).outcome
      assert_purse(s, :actor, purse - 2)
    end

    test "a question that names no ware books only the said fact" do
      s = play(new(:tin_valley), ["/say what do you sell? to brenna"])
      assert_booked(s, [%{"fact" => "said", "words" => "what do you sell?"}])
      assert length(Scenario.last(s).booked) == 1
    end
  end
end
