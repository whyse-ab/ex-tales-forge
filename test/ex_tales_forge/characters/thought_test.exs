defmodule TalesForge.Characters.ThoughtTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.Characters.{Moment, Store, Thought}
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  doctest Thought

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Thought", adventure_id: "tin_valley"})
    chars = Store.list_for_session(session.id)
    pc = Enum.find(chars, &(&1.controller != "gm"))
    npc = Enum.find(chars, &(&1.controller == "gm"))
    %{session: session, pc: pc, npc: npc}
  end

  defp remember!(pc, about, weight) do
    {:ok, _} =
      Store.add_memory(pc, %{
        kind: "memory",
        tier: "long",
        text: "warm: shared bread at the inn",
        about: [about],
        weight: weight,
        tick: 3
      })
  end

  @rest [%{"kind" => "time.passed", "location_id" => "inn", "payload" => %{"delta_ticks" => 40}}]

  test "a sleep trigger gives a sleep thought, logged as purpose thought", %{
    session: session,
    pc: pc
  } do
    remember!(pc, "inn", 1.0)
    thought = Thought.for_turn(moment(session, @rest, %{"location_id" => "inn"}, 1))
    assert thought["trigger"] == "sleep"
    refute Map.has_key?(thought, "about_name")
    assert String.length(thought["text"]) <= 220
    refute thought["text"] =~ ~r/\d/
    assert Repo.get_by!(AICall, purpose: "thought").call_type == "llm"
  end

  test "a person trigger beats a sleep trigger; one person thought per scene", %{
    session: session,
    pc: pc,
    npc: npc
  } do
    remember!(pc, npc.slug, 1.0)
    world = %{"location_id" => "inn", "present_npcs" => [npc.slug]}

    thought = Thought.for_turn(moment(session, @rest, world, 1))
    assert thought["trigger"] == "person"
    assert thought["about_name"] == npc.name

    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 1,
      player_action: "x",
      narrative: "y",
      thought: thought
    })

    assert Thought.for_turn(moment(session, [], world, 2)) == nil
    assert Thought.for_turn(moment(session, @rest, world, 2))["trigger"] == "sleep"
  end

  test "no memory, no thought", %{session: session} do
    assert Thought.for_turn(moment(session, @rest, %{}, 1)) == nil
  end

  test "a long text is cut to 220 characters" do
    long = String.duplicate("soft ", 80)
    assert String.length(Thought.clean(long)) <= 220
  end

  test "the transcript shows a stored thought after its GM entry", %{
    session: session
  } do
    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 1,
      player_action: "sleep",
      narrative: "You sleep.",
      thought: %{"text" => "The day sits softly with me.", "trigger" => "sleep"}
    })

    load = fn -> session.id |> Sessions.get_session!() |> Repo.preload([:turns, :scenes]) end

    roles = load.() |> Sessions.transcript() |> Enum.map(& &1.role)
    assert Enum.take(roles, -3) == ["player", "gm", "thought"]
  end

  defp moment(session, events, world, turn_number),
    do: %Moment{
      session_id: session.id,
      actor: get_in(session.world_state, ["character", "id"]),
      events: events,
      world: world,
      turn_number: turn_number
    }
end
