defmodule TalesForge.Game.Chronicle.MemoriesTest do
  @moduledoc """
  Issue #1173: the engine books earned memories from chronicle events, keeps
  the newest max(8, INT) active, and the GM gets an INT reasoning cue.
  """
  use TalesForge.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias TalesForge.Game
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Memories
  alias TalesForge.Game.Context
  alias TalesForge.Game.Context.Reasoning
  alias TalesForge.Game.Resolution.FrontMemories
  alias TalesForge.Game.Sessions
  alias TalesForgeWeb.PlayComponents

  doctest Memories
  doctest Reasoning

  @start [
    %{"fact" => "place", "id" => "inn", "name" => "Valley Inn"},
    %{"fact" => "thing", "id" => "pc", "name" => "Tam", "kind" => "person"},
    %{"fact" => "player", "who" => "pc"},
    %{"fact" => "thing", "id" => "elin", "name" => "Elin Harrow", "kind" => "person"},
    %{
      "fact" => "thing",
      "id" => "guild_tally_slip",
      "name" => "guild tally slip",
      "kind" => "item"
    },
    %{"fact" => "at", "thing" => "pc", "place" => "inn"},
    %{"fact" => "at", "thing" => "elin", "place" => "inn"},
    %{"fact" => "at", "thing" => "guild_tally_slip", "place" => "inn"},
    %{"fact" => "purse", "who" => "pc", "copper" => 50},
    %{"fact" => "purse", "who" => "elin", "copper" => 10},
    %{
      "fact" => "hook",
      "id" => "old_debt",
      "text" => "Elin owes the guild money.",
      "names" => ["old debt"]
    }
  ]

  defp rows(facts), do: Chronicle.rows(facts)
  defp earned(rows, facts), do: rows |> Memories.earned(rows(facts)) |> Enum.map(& &1.payload)

  test "picking up a clue books one plain-English memory, once" do
    rows = rows(@start)
    new = [%{"fact" => "at", "thing" => "guild_tally_slip", "place" => "pc"}]

    assert [memory] = earned(rows, new)
    assert memory["who"] == "pc"
    assert memory["title"] == "Guild tally slip"
    assert memory["text"] == "You picked up the guild tally slip at Valley Inn."
    refute memory["text"] =~ "_"

    booked = rows ++ rows(new) ++ rows([memory])
    assert earned(booked, new) == []
  end

  test "meeting a person, a lead, a tip and a deal are social and plot beats" do
    rows = rows(@start)

    assert [%{"title" => "Met Elin Harrow", "text" => "You met Elin Harrow at Valley Inn."}] =
             earned(rows, [%{"fact" => "knows", "who" => "pc", "person" => "elin"}])

    assert [%{"title" => "Lead: Old debt", "text" => "Elin owes the guild money."}] =
             earned(rows, [
               %{
                 "fact" => "hook.offered",
                 "character" => "pc",
                 "hook" => "old_debt",
                 "npc" => "elin"
               }
             ])

    tip = [
      %{"fact" => "purse", "who" => "pc", "copper" => 45},
      %{"fact" => "purse", "who" => "elin", "copper" => 15}
    ]

    assert [%{"title" => "Coin for Elin Harrow", "text" => "You gave 5 copper to Elin Harrow."}] =
             earned(rows, tip)

    buy = [%{"fact" => "at", "thing" => "guild_tally_slip", "place" => "pc"} | tip]
    assert [%{"title" => "Deal with Elin Harrow", "text" => text}] = earned(rows, buy)
    assert text == "You bought the guild tally slip from Elin Harrow for 5 copper."
  end

  # The memories that `request` books with `Chronicle.decide/2`, and the rows after it.
  defp decide(rows, request) do
    {_reply, new} = Chronicle.decide(rows, request)
    {for(%{payload: %{"fact" => "memory"} = m} <- new, do: m), rows ++ new}
  end

  defp command(rows, line) do
    {:ok, command} = Commands.parse({rows, "pc"}, line)
    {:command, command}
  end

  test "Chronicle.decide/2 books an earned memory once" do
    {[memory], rows} = decide(rows(@start), {:know, "pc", "elin"})
    assert memory["key"] == "met:elin"
    assert {[], _rows} = decide(rows, {:know, "pc", "elin"})
  end

  test "Chronicle.decide/2 books no gift memory when the player drops coins onto the place (#1365)" do
    start = rows(@start)

    assert {memories, after_drop} = decide(start, command(start, "/drop 5 copper"))

    assert Facts.purse(after_drop, "pc") == 45
    assert Facts.purse(after_drop, "inn") == 5
    refute Enum.any?(memories, &String.starts_with?(&1["title"], "Coin for"))
    refute Enum.any?(memories, &(&1["text"] =~ ~r/^You gave .+ to Valley Inn\.$/))
    assert memories == []
  end

  test "Chronicle.decide/2 books giving an item" do
    carried =
      rows(@start) ++ rows([%{"fact" => "at", "thing" => "guild_tally_slip", "place" => "pc"}])

    assert {[%{"title" => "Gave guild tally slip to Elin Harrow", "text" => text}], _rows} =
             decide(carried, command(carried, "/give guild tally slip to elin"))

    assert text == "You gave the guild tally slip to Elin Harrow."
  end

  test "Chronicle.decide/2 books selling an item" do
    price = %{"fact" => "price", "seller" => "elin", "item" => "guild_tally_slip", "copper" => 4}

    carried =
      rows(@start) ++
        rows([%{"fact" => "at", "thing" => "guild_tally_slip", "place" => "pc"}, price])

    assert {[%{"title" => "Deal with Elin Harrow", "text" => text}], _rows} =
             decide(carried, command(carried, "/sell guild tally slip to elin"))

    assert text =~ ~r/^You sold the guild tally slip to Elin Harrow for \d+ copper\.$/
  end

  @front %{
    id: "miners_guild",
    name: "Miners Guild of Tin Valley",
    definition: %{
      "public_facts_on" => %{"hiring_steel" => %{"text" => "The Miners Guild is hiring steel."}}
    }
  }

  test "a front that advances in view books one plain-English memory on the turn, once" do
    front = %{
      front_id: "miners_guild",
      definition: Map.put(@front.definition, "name", @front.name)
    }

    sim = %{fronts: [front], applied: [%{id: "miners_guild", move: "hiring_steel"}]}
    turn = %TalesForge.Game.Turn.State{chronicle: rows(@start), facts: []}

    turn = FrontMemories.book(turn, sim)

    assert [%{payload: %{"fact" => "memory", "key" => "front:miners_guild:hiring_steel"}}] =
             turn.facts

    assert FrontMemories.book(turn, sim).facts == turn.facts
    assert FrontMemories.book(nil, sim) == nil
  end

  test "an NPC event books no memory" do
    assert earned(rows(@start), [%{"fact" => "knows", "who" => "elin", "person" => "pc"}]) == []
  end

  test "the active window keeps starting memories and the newest max(8, INT) earned" do
    start = %{
      "fact" => "memory",
      "who" => "pc",
      "title" => "The job",
      "text" => "Guard the wagon."
    }

    earned =
      for n <- 1..20,
          do: %{
            "fact" => "memory",
            "who" => "pc",
            "key" => "k#{n}",
            "title" => "M#{n}",
            "text" => "t"
          }

    skills = %{"fact" => "skills", "who" => "pc", "skills" => %{}, "stats" => %{"INT" => 5}}
    rows = rows([skills, start | earned])

    low = Memories.active(rows, "pc")
    assert low.starting == [start]
    assert Enum.map(low.earned, & &1["title"]) == for(n <- 20..13//-1, do: "M#{n}")
    sharp = rows ++ rows([put_in(skills, ["stats", "INT"], 14)])
    assert length(Memories.active(sharp, "pc").earned) == 14
    assert length(Chronicle.Facts.facts(rows, "memory")) == 21
  end

  test "the INT reasoning cue has one band for each INT range" do
    assert Reasoning.cue(3) =~ "raw physical facts only"
    assert Reasoning.cue(11) =~ "raw physical facts only"
    assert Reasoning.cue(12) =~ "one short inner observation"
    refute Reasoning.cue(13) =~ "why"
    assert Reasoning.cue(14) =~ ~s("why" question)
    refute Reasoning.cue(15) =~ "who benefits"
    assert Reasoning.cue(16) =~ "who benefits"
    assert Reasoning.cue(18) =~ "Never name a suspect"
  end

  test "the fixed prefix has the cue and the starting memories; the turn has the earned memories" do
    world = %{
      "character" => %{"name" => "Tam", "stats" => %{"INT" => 16}}
    }

    sheet =
      Context.character_sheet(world, [%{"title" => "The job", "text" => "Guard the wagon."}])

    assert sheet =~ "## Starting memories"
    assert sheet =~ "who benefits"
    refute sheet =~ "Earned memories"

    section =
      Context.memories_section(%{
        memories: [%{"title" => "Met Elin Harrow", "text" => "You met Elin."}]
      })

    assert section =~ "## Earned memories"
    assert section =~ "- Met Elin Harrow: You met Elin."
    assert Context.memories_section(%{memories: []}) == nil
  end

  test "the session lists starting and earned memories, and the Character tab shows both" do
    {:ok, game} = Sessions.create_session(%{name: "Memories", adventure_id: "tin_valley"})
    game = Sessions.get_session!(game.id)
    player = Chronicle.Cast.player(game.id)
    rows = Chronicle.load(game.id)
    assert %{"fact" => "player", "who" => player} in Chronicle.Facts.facts(rows, "player")

    Chronicle.seed(game.id, rows, [
      %{
        "fact" => "memory",
        "who" => player,
        "key" => "met:x",
        "title" => "Met Old Rook",
        "text" => "You met Old Rook."
      }
    ])

    memories = Game.memories(game.id)
    assert hd(memories)["title"] == "The job & terms"
    assert List.last(memories)["title"] == "Met Old Rook"
    assert Context.build_gm_context(game).memories |> Enum.map(& &1["title"]) == ["Met Old Rook"]

    html = render_component(&PlayComponents.state_panel/1, character: %{}, memories: memories)
    assert html =~ "The job &amp; terms"
    assert html =~ "You met Old Rook."
  end

  test "a mind shift books a title that names the change, and the same shift books once (#1240)" do
    base = rows([%{"fact" => "player", "who" => "pc"}])
    cold = "Osric Vane went cold when pressed."

    info = %{character_id: "osric", name: "Osric Vane", turn_number: 3, text: cold}
    [row] = Memories.mind(base, info)
    assert row.payload["title"] == "Osric Vane went cold"

    stored = base ++ rows([row.payload])
    assert Memories.mind(stored, %{info | turn_number: 4}) == []

    pulled = %{info | turn_number: 5, text: "Osric Vane pulled back sharply at your words."}
    [other] = Memories.mind(stored, pulled)
    assert other.payload["title"] == "Osric Vane pulled back"
  end

  test "stored duplicate mind shifts show once, with a title that names the change (#1240)" do
    mind = fn turn, title, text ->
      %{
        "fact" => "memory",
        "who" => "pc",
        "key" => "mind:osric:#{turn}",
        "title" => title,
        "text" => text
      }
    end

    met = %{
      "fact" => "memory",
      "who" => "pc",
      "key" => "met:osric",
      "title" => "Met Osric Vane",
      "text" => "You met Osric Vane at Market Square."
    }

    cold = "Osric Vane went cold when pressed."

    rows =
      rows([
        %{"fact" => "player", "who" => "pc"},
        met,
        mind.(2, "Osric Vane", cold),
        mind.(3, "Osric Vane", cold),
        mind.(4, "Osric Vane", "Osric Vane pulled back sharply at your words.")
      ])

    shown = Memories.active(rows, "pc").earned

    assert Enum.map(shown, &{&1["title"], &1["text"]}) == [
             {"Osric Vane pulled back", "Osric Vane pulled back sharply at your words."},
             {"Osric Vane went cold", cold},
             {"Met Osric Vane", "You met Osric Vane at Market Square."}
           ]
  end
end
