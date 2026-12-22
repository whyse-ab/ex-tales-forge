defmodule TalesForge.Game.Chronicle.MemoriesTest do
  @moduledoc """
  Issue #1173: the engine books earned memories from chronicle events, keeps
  the newest max(8, INT) active, and the GM gets an INT reasoning cue.
  """
  use TalesForge.DataCase, async: false

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias TalesForge.Game
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Memories
  alias TalesForge.Game.Context
  alias TalesForge.Game.Sessions
  alias TalesForgeWeb.PlayComponents

  doctest Memories

  @start [
    %{"fact" => "place", "id" => "inn", "name" => "Valley Inn"},
    %{"fact" => "thing", "id" => "pc", "name" => "Tam", "kind" => "person", "player" => true},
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

    rows = rows([start | earned])

    low = Memories.active(rows, "pc", 5)
    assert low.starting == [start]
    assert Enum.map(low.earned, & &1["title"]) == for(n <- 20..13//-1, do: "M#{n}")
    assert length(Memories.active(rows, "pc", 14).earned) == 14
    assert length(Chronicle.Facts.facts(rows, "memory")) == 21
  end

  test "the INT reasoning cue has one band for each INT range" do
    assert Context.reasoning_cue(3) =~ "raw physical facts only"
    assert Context.reasoning_cue(11) =~ "raw physical facts only"
    assert Context.reasoning_cue(12) =~ "one short inner observation"
    refute Context.reasoning_cue(13) =~ "why"
    assert Context.reasoning_cue(14) =~ ~s("why" question)
    refute Context.reasoning_cue(15) =~ "who benefits"
    assert Context.reasoning_cue(16) =~ "who benefits"
    assert Context.reasoning_cue(18) =~ "Never name a suspect"
  end

  test "the fixed prefix has the cue and the starting memories; the turn has the earned memories" do
    world = %{
      "character" => %{"name" => "Tam", "stats" => %{"INT" => 16}},
      "starting_memories" => [%{"title" => "The job", "text" => "Guard the wagon."}]
    }

    sheet = Context.character_sheet(world)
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
    assert Enum.any?(Chronicle.Facts.things(rows), fn {id, t} -> id == player and t["player"] end)

    Chronicle.seed(game.id, rows, [
      %{
        "fact" => "memory",
        "who" => player,
        "key" => "met:x",
        "title" => "Met Old Rook",
        "text" => "You met Old Rook."
      }
    ])

    memories = Game.memories(game)
    assert hd(memories)["title"] == "The job & terms"
    assert List.last(memories)["title"] == "Met Old Rook"
    assert Context.build_gm_context(game).memories |> Enum.map(& &1["title"]) == ["Met Old Rook"]

    html = render_component(&PlayComponents.state_panel/1, character: %{}, memories: memories)
    assert html =~ "The job &amp; terms"
    assert html =~ "You met Old Rook."
  end
end
