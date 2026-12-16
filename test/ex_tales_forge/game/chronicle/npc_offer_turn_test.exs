defmodule TalesForge.Game.Chronicle.NpcOfferTurnTest do
  # Issue #921 (#924 review): through the turn, an NPC's offer line is read by
  # Jev into an open offer, and the player's "Yes." accepts it. The goods and
  # the coin move through the chronicle. Jev and the LLM are stubbed
  # (TalesForge.Game.Chronicle.TalkStub).
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn

  @line "A bowl of stew, five copper."

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "NPC offer turn", adventure_id: "tin_valley"})

    id = session.id
    me = Chronicle.Cast.player(id)
    brenna = Chronicle.Cast.seller(id, "innkeep")

    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())

    on_exit(fn ->
      for key <- [:chronicle_talk_pid, :chronicle_talk_reads, :chronicle_talk_lines],
          do: Application.delete_env(:ex_tales_forge, key)
    end)

    %{id: id, me: me, brenna: brenna}
  end

  defp speak(id, text, target) do
    action = %PlayerAction{
      overall_intent: text,
      action: %SingleAction{action_type: :speak, target: target}
    }

    Turn.run(id, {text, PlayerAction.encode(action)})
  end

  defp held(id, who),
    do: Enum.sort(for(s <- Chronicle.inventory(Chronicle.load(id), who), do: {s.id, s.quantity}))

  test "an NPC offer in a speak turn opens the offer, and \"Yes.\" buys it on the chronicle",
       %{id: id, me: me, brenna: brenna} do
    assert is_binary(brenna)
    Application.put_env(:ex_tales_forge, :chronicle_talk_lines, [@line])
    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{@line => "/offer Bowl of Stew"})
    stew_before = Facts.quantity(Chronicle.load(id), "stew_bowl", brenna)
    purse_before = Chronicle.purse(Chronicle.load(id), me)

    assert {:ok, payload} = speak(id, "What do you have to eat?", "innkeep")
    assert_received {:llm_speak, _system, _user}
    assert_received {:jev_read, @line, _commands}

    assert %{seller: ^brenna, item: "stew_bowl"} = Chronicle.open_offer(Chronicle.load(id), me)
    assert inspect(payload) =~ @line
    assert held(id, me) |> List.keyfind("stew_bowl", 0) == nil
    assert Chronicle.purse(Chronicle.load(id), me) == purse_before

    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{"Yes." => "/accept"})
    assert {:ok, %{status: :chronicle, said: said}} = Sessions.submit_message(id, "Yes.")
    assert said.command == "/accept"
    # A short yes to an open offer is /accept in Elixir, before Jev (#977).
    refute_received {:jev_read, "Yes.", _commands}

    # Brenna serves the stew, so the player eats it on the spot: it leaves
    # her stock and goes to "gone", and the player pays for it.
    assert Facts.quantity(Chronicle.load(id), "stew_bowl", brenna) == stew_before - 1
    assert Facts.quantity(Chronicle.load(id), "stew_bowl", "gone") == 1
    assert held(id, me) |> List.keyfind("stew_bowl", 0) == nil
    assert Chronicle.purse(Chronicle.load(id), me) == purse_before - 5
    assert Chronicle.open_offer(Chronicle.load(id), me) == nil
  end

  test "a refused NPC offer line appends nothing to the narration and moves nothing",
       %{id: id, me: me} do
    Application.put_env(:ex_tales_forge, :chronicle_talk_lines, ["Fresh bread, two copper."])

    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
      "Fresh bread, two copper." => "/offer bread"
    })

    before = held(id, me)
    purse_before = Chronicle.purse(Chronicle.load(id), me)

    assert {:ok, payload} = speak(id, "What do you have to eat?", "innkeep")

    refute inspect(payload) =~ "Fresh bread"
    assert Chronicle.open_offer(Chronicle.load(id), me) == nil
    assert held(id, me) == before
    assert Chronicle.purse(Chronicle.load(id), me) == purse_before
  end
end
