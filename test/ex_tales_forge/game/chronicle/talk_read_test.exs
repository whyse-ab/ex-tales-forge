defmodule TalesForge.Game.Chronicle.TalkReadTest do
  # Issue #977: the free-text read with slot questions. No test makes a Jev call.
  use ExUnit.Case, async: true

  alias TalesForge.AI.Jev
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Talk.Read

  @inn [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{
      "fact" => "hook",
      "id" => "osric_nest",
      "text" => "Osric has a nest.",
      "names" => ["osric"]
    },
    %{"fact" => "place", "id" => "inn", "name" => "Inn", "exits" => ["square"]},
    %{"fact" => "place", "id" => "square", "name" => "Square", "exits" => ["inn"]}
  ]

  @offer %{
    "fact" => "offer",
    "seller" => "brenna",
    "to" => "gavin",
    "item" => "axe",
    "quantity" => 1,
    "copper" => 1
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
  defp jev(answers), do: fn menu -> Read.line(menu, answers) end

  describe "the yes/no rule" do
    test "while an offer is open, a short yes is /accept and a short no is /decline" do
      rows = rows(@inn ++ [@offer])

      for text <- ["ok", "yes", "Yes.", "yeah", "yep", "aye", "sure"] do
        assert Read.answer(rows, "gavin", text) == "/accept", text
      end

      for text <- ["no", "nah", "nope", "no thanks", "No, thanks!"] do
        assert Read.answer(rows, "gavin", text) == "/decline", text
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

  describe "the command that Elixir builds" do
    test "a verb with an item and a person, in the grammar's order and with its prepositions" do
      menu = Allowed.commands(rows(@inn ++ cobb()), "gavin")

      assert Read.line(menu, %{verb: "/give", person: "cobb", item: "axe"}) ==
               {:ok, "/give axe to cobb"}

      assert Read.line(menu, %{verb: "/give", person: "cobb", item: "1 copper"}) ==
               {:ok, "/give 1 copper to cobb"}

      assert Read.line(menu, %{verb: "/ask", person: "brenna", hook: "osric_nest"}) ==
               {:ok, "/ask brenna about osric_nest"}
    end

    test "a slot answer that the verb does not use is ignored" do
      menu = Allowed.commands(rows(@inn), "gavin")

      answers = %{
        verb: "/look",
        person: "brenna",
        item: "axe",
        hook: "osric_nest",
        place: "square"
      }

      assert Read.line(menu, answers) == {:ok, "/look"}
      assert Read.line(menu, %{answers | verb: "/go"}) == {:ok, "/go square"}
    end

    test "none, or a verb that is not offered, builds no command" do
      menu = Allowed.commands(rows(@inn), "gavin")
      assert Read.line(menu, %{verb: nil, person: "brenna"}) == :none
      assert Read.line(menu, %{verb: "/accept"}) == :none
      assert Read.pick({rows(@inn), "gavin"}, "sits by the fire", jev(%{verb: nil})) == nil
    end

    test "a missing argument stays out, so the engine asks" do
      menu = Allowed.commands(rows(@inn ++ cobb()), "gavin")

      assert Read.line(menu, %{verb: "/give", person: "cobb", item: nil}) ==
               {:ok, "/give to cobb"}
    end

    test "/say gets the speaker's own words, and the one other person here when Jev names nobody" do
      assert Read.pick(
               {rows(@inn), "gavin"},
               " Good evening, mam ",
               jev(%{verb: "/say", person: nil})
             ) ==
               "/say Good evening, mam to brenna"
    end

    test "/say goes to the person Jev names, and names nobody when more people are here" do
      rows = rows(@inn ++ cobb())

      assert Read.pick({rows, "gavin"}, "Evening", jev(%{verb: "/say", person: "cobb"})) ==
               "/say Evening to cobb"

      assert Read.pick({rows, "gavin"}, "Evening", jev(%{verb: "/say", person: nil})) ==
               "/say Evening"
    end

    test "with three people here, /say goes to the person Jev names, also when not the first" do
      rows = rows(@inn ++ cobb() ++ rusk())

      assert Read.pick({rows, "gavin"}, "Rusk, any work?", jev(%{verb: "/say", person: "rusk"})) ==
               "/say Rusk, any work? to rusk"
    end

    test "with three people here and no open offer, /say has no listener when Jev names nobody" do
      rows = rows(@inn ++ cobb() ++ rusk())

      assert Read.pick({rows, "gavin"}, "rusk any work?", jev(%{verb: "/say", person: nil})) ==
               "/say rusk any work?"
    end

    test "with three people here and an open offer, /say goes to the seller when Jev names nobody" do
      rows = rows(@inn ++ cobb() ++ rusk() ++ [@offer])

      assert Read.pick({rows, "gavin"}, "any work?", jev(%{verb: "/say", person: nil})) ==
               "/say any work? to brenna"
    end

    test "with an open offer, a person Jev does not name is the seller" do
      rows = rows(@inn ++ cobb() ++ [@offer])

      assert Read.pick({rows, "gavin"}, "I'll buy the axe", jev(%{verb: "/buy", item: "axe"})) ==
               "/buy axe from brenna"
    end
  end
end
