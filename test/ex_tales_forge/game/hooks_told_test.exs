defmodule TalesForge.Game.HooksToldTest do
  @moduledoc """
  Hooks told once (#899): the game records which hooks an NPC told the player
  character, and the GM prompt lists only the hooks not told yet.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Characters
  alias TalesForge.Characters.Roster
  alias TalesForge.Game.HooksTold
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn
  alias TalesForge.World.Pack

  doctest HooksTold
  doctest TalesForge.Characters.Hooks

  setup do
    {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})
    %{session: session, brenna: Characters.get(session.id, "innkeep").row.id}
  end

  test "a reply that names Osric records the told fact", %{session: session, brenna: brenna} do
    HooksTold.record(session.id, ["innkeep"], ~s(Brenna leans in. "Osric Vane pays good silver."))

    assert HooksTold.told(session.id) == MapSet.new([{brenna, "osric_job"}])
  end

  test "a reply that does not name a hook records nothing", %{session: session} do
    HooksTold.record(session.id, ["innkeep"], ~s(Brenna wipes a mug. "Cold night out there."))

    assert HooksTold.told(session.id) == MapSet.new()
  end

  test "a hook of an NPC that is not present is not recorded", %{session: session} do
    HooksTold.record(session.id, [], "Osric Vane pays good silver.")

    assert HooksTold.told(session.id) == MapSet.new()
  end

  test "a told hook is not listed in the prompt; an untold hook is", %{session: session} do
    HooksTold.record(session.id, ["innkeep"], "Osric Vane pays good silver.")

    prompt = Roster.format_gm_sections(session.id, ["innkeep"], told: HooksTold.told(session.id))

    refute prompt =~ "Osric Vane, the Guild steward"
    assert prompt =~ "Caldern Voss, a Guild pick"
  end

  test "an NPC with all hooks told has no hooks in the prompt", %{session: session} do
    brenna = Characters.get(session.id, "innkeep")

    told =
      for %{"id" => id} <- brenna.personality["hooks"],
          into: MapSet.new(),
          do: {brenna.row.id, id}

    refute Roster.format_gm_sections(session.id, ["innkeep"], told: told) =~ ~s("hooks")
  end

  test "every pack hook has an id, unique per NPC" do
    for npc <- Pack.load("tin_valley", ["inn_world", "antagonist"]).npcs,
        hooks = List.wrap(npc["hooks"]),
        hooks != [] do
      ids = Enum.map(hooks, & &1["id"])
      assert Enum.all?(ids, &is_binary/1), npc["id"]
      assert ids == Enum.uniq(ids), npc["id"]
    end
  end

  test "after a turn names Osric, the next GM prompt no longer lists the Osric hook", %{
    session: session
  } do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    test_pid = self()

    stub_llm(fn
      :gm, user, _system ->
        send(test_pid, {:gm_prompt, user})
        %{"narrative" => ~s(Brenna grins. "Osric Vane up in the Market Square pays good silver.")}

      _kind, _user, _system ->
        :default
    end)

    action = %{
      "overall_intent" => "I ask Brenna for work.",
      "action" => %{"action_type" => "speak", "target" => "innkeep", "parameters" => %{}},
      "deferred_actions" => [],
      "confidence" => 0.9
    }

    {:ok, _} = Turn.run(session.id, {"Any work?", action})
    assert_received {:gm_prompt, first}
    assert first =~ "Osric Vane, the Guild steward"

    {:ok, _} = Turn.run(session.id, {"Any work?", action})
    assert_received {:gm_prompt, second}
    refute second =~ "Osric Vane, the Guild steward"
    assert second =~ "Caldern Voss, a Guild pick"
  end
end
