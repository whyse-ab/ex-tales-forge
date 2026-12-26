defmodule TalesForge.Game.Chronicle.TalkReadTest do
  # Issue #977: the free-text read with slot questions. No test makes a Jev call.
  use ExUnit.Case, async: true

  alias TalesForge.AI.Jev
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Talk.Read

  @inn [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{
      "fact" => "hook",
      "id" => "osric_shares",
      "text" => "Osric has a nest.",
      "names" => ["osric"]
    },
    %{"fact" => "place", "id" => "inn", "name" => "Inn", "exits" => ["square"]},
    %{"fact" => "place", "id" => "square", "name" => "Square", "exits" => ["inn"]}
  ]

  @offer %{
    "fact" => "offer",
    "status" => "proposed",
    "proposed_by" => "brenna",
    "to" => "gavin",
    "exchange" => %{
      "holder_a" => "brenna",
      "holder_b" => "gavin",
      "out_a" => %{"items" => %{"axe" => 1}},
      "out_b" => %{"coins" => 1}
    }
  }

  defp rows(facts),
    do: Enum.map(facts, &%{kind: "chronicle.fact", tick: 0, actor: nil, payload: &1})

  defp cobb,
    do: [
      %{"fact" => "thing", "id" => "cobb", "name" => "Cobb", "kind" => "person"},
      %{"fact" => "at", "thing" => "cobb", "place" => "inn"}
    ]

  defp rusk,
    do: [
      %{"fact" => "thing", "id" => "rusk", "name" => "Rusk", "kind" => "person"},
      %{"fact" => "at", "thing" => "rusk", "place" => "inn"}
    ]

  # The words that the stub "Jev" answers for every slot question.
  defp jev(answers), do: fn _menu -> {:ok, answers} end

  describe "the yes/no rule" do
    test "while an offer is open, a short yes is /accept and a short no is /decline" do
      rows = rows(@inn ++ [@offer])

      for text <- ["ok", "yes", "Yes.", "yeah", "yep", "aye", "sure"] do
        assert %Command{verb: :accept, actor: "gavin"} = Read.answer(rows, "gavin", text)
      end

      for text <- ["no", "nah", "nope", "no thanks", "No, thanks!"] do
        assert %Command{verb: :decline, actor: "gavin"} = Read.answer(rows, "gavin", text)
      end

      assert Read.answer(rows, "gavin", "hmm") == nil
      assert Read.answer(rows, "gavin", "yes, but how much?") == nil
    end

    test "with no open offer, a short yes or no is speech for Jev" do
      rows = rows(@inn)

      for text <- ["ok", "yes", "sure", "no", "nah", "no thanks"] do
        assert Read.answer(rows, "gavin", text) == nil, text
      end
    end
  end

  test "a scene with 10 people and 20 items builds one Jev request, each question at most 254 options" do
    people =
      for i <- 1..10,
          fact <- [
            %{"fact" => "thing", "id" => "p#{i}", "name" => "Person #{i}", "kind" => "person"},
            %{"fact" => "at", "thing" => "p#{i}", "place" => "inn"}
          ],
          do: fact

    items =
      for i <- 1..20,
          do: %{"fact" => "thing", "id" => "i#{i}", "name" => "item #{i}", "kind" => "item"}

    menu = Allowed.commands(rows(@inn ++ people ++ items), "gavin")

    assert length(menu.slots.person) == 11
    assert length(menu.slots.item) == 22
    assert {:ok, request} = Jev.pick_request("Hello", Read.questions(menu), purpose: "test")
    assert Keyword.keys(request.questions) == [:verb, :person, :item, :hook, :place]

    for {_key, {_question, labels}} <- request.questions do
      assert map_size(labels) <= 255
    end
  end

  describe "the Command that Elixir builds" do
    defp built(rows, answers, text \\ ""), do: Read.command({rows, "gavin"}, text, answers)

    defp slots({:ok, %Command{} = c}),
      do: {:ok, Map.take(c, [:verb, :who, :what, :where, :about, :words])}

    defp slots(other), do: other

    test "a verb with an item and a person fills who and what with ids" do
      rows = rows(@inn ++ cobb())

      assert slots(built(rows, %{verb: "/give", person: "cobb", item: "axe"})) ==
               {:ok,
                %{
                  verb: :give,
                  who: "cobb",
                  what: {:all, "axe"},
                  where: nil,
                  about: nil,
                  words: nil
                }}

      assert slots(built(rows, %{verb: "/give", person: "cobb", item: "1 copper"})) ==
               {:ok,
                %{verb: :give, who: "cobb", what: {:coins, 1}, where: nil, about: nil, words: nil}}

      assert slots(built(rows, %{verb: "/ask", person: "brenna", hook: "osric_shares"})) ==
               {:ok,
                %{
                  verb: :ask,
                  who: "brenna",
                  what: nil,
                  where: nil,
                  about: "osric_shares",
                  words: nil
                }}
    end

    test "a slot answer that the verb does not use is ignored" do
      rows = rows(@inn)

      answers = %{
        verb: "/look",
        person: "brenna",
        item: "axe",
        hook: "osric_shares",
        place: "square"
      }

      assert slots(built(rows, answers)) ==
               {:ok, %{verb: :look, who: nil, what: nil, where: nil, about: nil, words: nil}}

      assert {:ok, %Command{verb: :go, where: "square", who: nil}} =
               built(rows, %{answers | verb: "/go"})
    end

    test "none, or a verb that is not offered, builds no command" do
      rows = rows(@inn)
      assert built(rows, %{verb: nil, person: "brenna"}) == nil
      assert built(rows, %{verb: "/accept"}) == nil
      assert Read.pick({rows, "gavin"}, "sits by the fire", jev(%{verb: nil})) == nil
    end

    test "a missing argument is a clarify" do
      rows = rows(@inn ++ cobb())

      assert {:clarify, %{verb: "give", argument: :item, problem: :missing}} =
               built(rows, %{verb: "/give", person: "cobb", item: nil})
    end

    test "#1079: a question to Brenna that names no lead is /say to her, not a clarify" do
      text = "Brenna, who around here knows about the silver mine or the tin cut?"

      # Speech plays a turn, so the GM answers it and RecentTurns keeps it
      # for the follow-up ("the first person you just mentioned").
      assert {:ok, %Command{verb: :say, who: "brenna", words: ^text}} =
               Read.pick(
                 {rows(@inn), "gavin"},
                 text,
                 jev(%{verb: "/ask", person: "brenna", hook: nil})
               )

      assert {:ok, %Command{verb: :ask, who: "brenna"}} =
               built(rows(@inn), %{verb: "/ask", person: "brenna", hook: "osric_shares"})
    end

    test "/say gets the speaker's own words, and the one other person here when Jev names nobody" do
      assert {:ok, %Command{verb: :say, words: "Good evening, mam", who: "brenna"}} =
               Read.pick(
                 {rows(@inn), "gavin"},
                 " Good evening, mam ",
                 jev(%{verb: "/say", person: nil})
               )
    end

    test "/say goes to the person Jev names, and names nobody when more people are here" do
      rows = rows(@inn ++ cobb())

      assert {:ok, %Command{words: "Evening", who: "cobb"}} =
               Read.pick({rows, "gavin"}, "Evening", jev(%{verb: "/say", person: "cobb"}))

      assert {:ok, %Command{words: "Evening", who: nil}} =
               Read.pick({rows, "gavin"}, "Evening", jev(%{verb: "/say", person: nil}))
    end

    test "with three people here, /say goes to the person Jev names, also when not the first" do
      rows = rows(@inn ++ cobb() ++ rusk())

      assert {:ok, %Command{words: "Rusk, any work?", who: "rusk"}} =
               Read.pick({rows, "gavin"}, "Rusk, any work?", jev(%{verb: "/say", person: "rusk"}))
    end

    test "with three people here and no open offer, /say has no listener when Jev names nobody" do
      rows = rows(@inn ++ cobb() ++ rusk())

      assert {:ok, %Command{words: "rusk any work?", who: nil}} =
               Read.pick({rows, "gavin"}, "rusk any work?", jev(%{verb: "/say", person: nil}))
    end

    test "with three people here and an open offer, /say goes to the seller when Jev names nobody" do
      rows = rows(@inn ++ cobb() ++ rusk() ++ [@offer])

      assert {:ok, %Command{words: "any work?", who: "brenna"}} =
               Read.pick({rows, "gavin"}, "any work?", jev(%{verb: "/say", person: nil}))
    end

    test "with an open offer, a person Jev does not name is the seller" do
      rows = rows(@inn ++ cobb() ++ [@offer])

      assert {:ok, %Command{verb: :buy, what: {:all, "axe"}, who: "brenna"}} =
               Read.pick({rows, "gavin"}, "I'll buy the axe", jev(%{verb: "/buy", item: "axe"}))
    end
  end
end
