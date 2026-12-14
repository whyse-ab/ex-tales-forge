defmodule TalesForge.GMOutputTrimTest do
  @moduledoc """
  The GM reply is prose only (decision 0009): the narrative, and
  location_name outside production. The GM writes no state: context_summary
  and npc_memory_updates are gone from the schema, the prompt and the struct.
  maxLength / maxItems in the strict schema stop xAI from reusing the prompt
  cache, so the schema has none. state_updates (discarded by TurnProcessor) and overlay_deltas (never read)
  are gone from the schema, the prompt and the struct, and so is gm_notes
  (dropped 2026-10-18; playtest QA reads the turn's session events instead).
  """
  use TalesForge.DataCase, async: false
  alias TalesForge.Characters.People

  alias TalesForge.AI.GMReasoning
  alias TalesForge.AI.LLM
  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.AI.Prompt.Files
  alias TalesForge.Turn.Context
  alias TalesForge.Turn.Intent
  alias TalesForge.Turn.Processor
  alias TalesForge.Turn.Sessions
  alias TalesForge.Turn.Structs.GMStructuredResponse
  alias TalesForge.Turn.Structs.PlayerAction

  @removed_fields ~w(context_summary npc_memory_updates)

  setup do
    on_exit(fn ->
      System.delete_env("LLM_PROVIDER")
      System.delete_env("XAI_API_KEY")
    end)

    :ok
  end

  test "the narration schema has narrative first and no bookkeeping" do
    schema = LLM.narration_schema()
    %Jason.OrderedObject{values: props} = schema["properties"]

    assert Enum.map(props, &elem(&1, 0)) == ~w(narrative location_name)

    props = Map.new(props)
    refute Map.has_key?(props, "state_updates")
    refute Map.has_key?(props, "overlay_deltas")
    refute Map.has_key?(props, "gm_notes")

    assert schema["required"] == ["narrative"]
  end

  test "the narration schema has no maxLength / maxItems (they disable xAI prompt caching)" do
    json = Jason.encode!(LLM.narration_schema())
    refute json =~ "maxLength"
    refute json =~ "maxItems"
    refute json =~ "minLength"
    refute json =~ "minItems"
  end

  test "the GM prompt asks for no bookkeeping fields" do
    for role <- [:local, :playtest, :production], field <- @removed_fields do
      refute Files.gm_system(role) =~ field
    end
  end

  test "a reply with the removed fields still decodes; they are ignored" do
    legacy = %{
      "narrative" => "n",
      "state_updates" => [%{"path" => "npcs/marta_kellen.json", "patch" => %{"mood" => "angry"}}],
      "overlay_deltas" => %{"tension" => 0.2},
      "gm_notes" => "ignored",
      "context_summary" => "- The GM's own situation",
      "npc_memory_updates" => [%{"npc_id" => "marta_kellen", "summary" => "A GM memory."}]
    }

    gm = GMStructuredResponse.decode(legacy)
    assert gm.narrative == "n"

    for field <- @removed_fields do
      refute Map.has_key?(gm, String.to_atom(field))
    end

    assert gm.raw == legacy
  end

  test "a GM reply with context_summary and npc_memory_updates changes no state" do
    {:ok, session} = Sessions.create_session(%{name: "Trimmed GM"})
    pack_lines = session.world_state["situation_lines"]
    assert pack_lines != []
    context = Context.build_intent_context(session)

    player_action =
      "look around the tavern"
      |> Intent.heuristic_intent(context)
      |> Intent.validate_player_action(context)
      |> PlayerAction.encode()

    System.put_env("LLM_PROVIDER", "xai")
    System.put_env("XAI_API_KEY", "test-key")

    reply = %{
      "narrative" => "Marta sets down a mug and watches the door.",
      "npc_memory_updates" => [
        %{"npc_id" => "marta_kellen", "summary" => "The stranger asked nothing and paid."}
      ],
      "context_summary" => "- Weary Pilgrim, evening\n- Marta is wary of the door"
    }

    Req.Test.stub(TalesForge.AI.LLM, fn conn ->
      Req.Test.json(conn, %{
        "choices" => [%{"message" => %{"role" => "assistant", "content" => Jason.encode!(reply)}}],
        "usage" => %{"prompt_tokens" => 100, "completion_tokens" => 40}
      })
    end)

    assert {:ok, %{turn_count: 1}} =
             Processor.run(session.id, {"look around the tavern", player_action})

    session = Sessions.get_session!(session.id)

    assert session.world_state["situation_lines"] == pack_lines

    # The raw reply still reaches reports.
    assert [event] = GMReasoning.list_for_session(session.id)
    assert event.payload["gm_reply"] == reply
    refute Map.has_key?(event.payload, "gm_notes")

    memories = People.get(session.id, "marta_kellen").runtime_state["memories"] || []
    refute Enum.any?(memories, &(&1["summary"] =~ "asked nothing and paid"))

    # The next GM turn sees the pack's situation, not the GM's text.
    prompt = Assemble.format_gm_prompt(Context.build_gm_context(session))
    refute prompt =~ "Marta is wary of the door"
    assert prompt =~ List.first(pack_lines)
  end
end
