defmodule TalesForge.Scenario.SayTest do
  @moduledoc "`/say` as a script of typed commands (#964). No Jev, no LLM."
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.Scenario

  defp brenna(s), do: id(s, "innkeep")

  test "/say books one said fact with the words as typed and uses one tick" do
    s = play(new(:tin_valley), ["/say Good evening, mam to brenna holt"])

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
    s = play(new(:tin_valley), ["/say Hello"])
    assert_booked(s, [%{"fact" => "said", "listener" => brenna(s), "words" => "Hello"}])
  end

  test "\"to\" that names no person is part of the words" do
    s = play(new(:tin_valley), ["/say Welcome to the inn"])

    assert_booked(s, [
      %{"fact" => "said", "listener" => brenna(s), "words" => "Welcome to the inn"}
    ])
  end

  test "with two people here and no listener named, the engine refuses" do
    s = new(:tin_valley)
    s = seed(s, [%{"fact" => "at", "thing" => id(s, "guild_steward"), "place" => "valley_inn"}])

    s = play(s, ["/say Hello"])
    assert_refused(s, "say who you speak to: Osric Vane or Brenna Holt")

    s = play(s, ["/say Hello to osric vane"])
    assert_booked(s, [%{"fact" => "said", "listener" => id(s, "guild_steward")}])
  end

  test "a listener who is not here is refused, and a bare /say asks what to say" do
    s = play(new(:tin_valley), ["/say Hello to osric vane"])
    assert_refused(s, "you see no osric vane here")

    s = play(s, ["/say"])
    assert_clarify(s, %{verb: "say", argument: :words, problem: :missing})
  end
end
