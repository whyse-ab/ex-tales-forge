defmodule TalesForge.Characters.Roster.SeenTest do
  @known ~w(elin_harrow ness_corrow aldo_of_brennick)
  @moduledoc """
  Issue #1029 (decision 0069): the GM narrator gets only what the player
  character knows and observes. The opening scene prompt and the GM turn
  prompt of a fresh Valley Inn game have no stranger name, no `own_name`
  and no psyche, mood, stock, hooks, secrets or memories of an NPC. After a
  `knows` fact, that NPC shows by name.
  """
  use TalesForge.DataCase, async: true

  @moduletag :capture_log

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.AI.Prompt.Files
  alias TalesForge.Characters.People
  alias TalesForge.Game.Actions.ActionResult
  alias TalesForge.Game.Actions.MechanicalResolution
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Context
  alias TalesForge.Game.Sessions

  @keeper Ids.keeper_id()

  @secret "I keep a second ledger under the floor of the cellar"
  @memory "The drover paid two silver for a room."

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Seen", adventure_id: "tin_valley"})
    clear_chronicle!(session.id)
    _started = Chronicle.run(session.id, :start)

    brenna = People.get(session.id, @keeper)

    People.update!(
      brenna,
      Map.put(brenna.runtime_state, "memories", [
        %{"summary" => @secret, "secret" => true},
        %{"summary" => @memory}
      ])
    )

    %{id: session.id}
  end

  # The opening scene prompt and the GM turn prompt, as one text each.
  defp prompts(id) do
    context = id |> Sessions.get_session!() |> Context.build_gm_context()

    turn = %Files.GmTurn{
      mechanical: %MechanicalResolution{skill: "insight", roll: 14, outcome: "success"},
      player_action: %PlayerAction{
        overall_intent: "I look around",
        action: %SingleAction{action_type: :observe, target: nil}
      },
      handler: %ActionResult{handler: "observe", skill: "insight"},
      turn_number: 1
    }

    {text(Assemble.scene_messages(context)), text(Assemble.gm_messages(context, turn)), context}
  end

  # The starting memories (#1108) name people that the character knows of
  # from the road, so the checks below skip that section.
  defp text(messages),
    do:
      messages
      |> Enum.map_join("\n", & &1.content)
      |> String.replace(~r/## Starting memories.*?(?=\n## |\z)/s, "")

  defp present(context) do
    slugs = context.intent_context["present_npcs"]
    for %{npc_id: slug} = person <- People.list(context.session_id), slug in slugs, do: person
  end

  test "a fresh Valley Inn game: no stranger name and no NPC internals in the GM prompts",
       %{id: id} do
    {scene, gm, context} = prompts(id)
    people = present(context)
    rows = Chronicle.load(id)
    assert length(people) > 1

    for prompt <- [scene, gm] do
      assert prompt =~ "rolled sleeves dusted with flour"
      assert prompt =~ "## Present people (as the character sees them)"

      for key <- ~w(own_name personality personality_traits mood stock hooks allowed_moves
                    memories meeting relationship concern_focus maslow ocean),
          do: refute(prompt =~ ~s("#{key}":), key)

      refute prompt =~ @secret
      refute prompt =~ @memory
      refute prompt =~ "## Meeting the character"
      refute prompt =~ "## What the NPCs remember"

      for %{personality: definition, npc_id: slug} <- people do
        # The three hired swords are known by name at start (#1107).
        unless slug in @known, do: refute(prompt =~ definition["name"], definition["name"])
        if definition["personality"], do: refute(prompt =~ definition["personality"], slug)

        for %{"id" => item} <- Map.get(Cast.stock(id, [slug]), slug, []),
            do: refute(prompt =~ ~s("id": "#{item}"), item)
      end

      for %{text: hook} <- Hooks.hooks(rows), do: refute(prompt =~ hook, hook)
    end
  end

  test "after a knows fact, Brenna shows by name in the GM prompts", %{id: id} do
    {_scene, gm, _context} = prompts(id)
    refute gm =~ "Brenna Holt"

    Chronicle.run(id, {:know, Cast.player(id), Session.id(id, @keeper)})
    {scene, gm, _context} = prompts(id)

    for prompt <- [scene, gm] do
      assert prompt =~ ~s("name": "Brenna Holt")
      assert prompt =~ ~s("id": "#{@keeper}")
      refute prompt =~ "Marit Harrow"
      refute prompt =~ @secret
    end
  end

  test "the task prompts tell the GM never to name a stranger and drop 'the one object that matters'" do
    for file <- ~w(scene_system.txt gm_system/head.txt) do
      prompt = File.read!(Path.join("priv/prompts", file))

      refute prompt =~ "the one object that matters", file
      refute prompt =~ "the one detail that matters", file
      assert prompt =~ "Never name a person the character does not know.", file

      assert prompt =~ "Never invent objects that are not in the facts, and never list props.",
             file
    end
  end
end
