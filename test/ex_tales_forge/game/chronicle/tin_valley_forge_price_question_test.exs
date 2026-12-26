defmodule TalesForge.Game.Chronicle.TinValleyForgePriceQuestionTest do
  @moduledoc """
  Issue #1267, Tin Valley content: at Brask's forge, Gentry's two lines reach
  Hilde Brask, and her reply can name the hunting knife and the short sword.
  Jev is the stub (TalesForge.Game.Chronicle.TalkStub), and the LLM is stubbed.
  """
  # async: false - sets global Application env keys for TalkStub and the LLM stub
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Sessions

  @first "Hilde Brask? How much for a good hunting knife, and what would a short sword cost me?"
  @second "I mean I want to buy a blade — what price for a hunting knife, and what price for a short sword?"
  @prices "You sell these goods at these prices: hunting knife for 1 silver 5 copper, spearhead for 2 silver and short sword for 6 silver."

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Forge", adventure_id: "tin_valley"})
    id = session.id
    _ = Chronicle.run(id, :start)

    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
      Application.delete_env(:ex_tales_forge, :chronicle_talk_reads)
    end)

    test_pid = self()

    stub_llm(fn
      kind, user, _system when kind in [:gm, :character_voice] ->
        send(test_pid, {:prompt, user})
        %{"narrative" => "The stub narrates."}

      _kind, _user, _system ->
        :default
    end)

    Sessions.submit_message(id, "/go market square")
    Sessions.submit_message(id, "/go smithy")
    me = Chronicle.Cast.player(id)
    assert Facts.place(Chronicle.load(id), me) == "smithy"

    %{id: id, me: me, hilde: Session.id(id, "smith"), ide: Session.id(id, "ide_fenn")}
  end

  defp say(id, text) do
    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{text => %{verb: "/say"}})
    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, text)
    assert_received {:prompt, prompt}
    prompt
  end

  defp last_said(id, me) do
    id
    |> Chronicle.load()
    |> Facts.facts("said")
    |> Enum.filter(&(&1["speaker"] == me))
    |> List.last()
  end

  test "Gentry's two lines at Brask's forge reach Hilde Brask, with her prices",
       %{id: id, me: me, hilde: hilde, ide: ide} do
    people = Facts.perceived(Chronicle.load(id), me).people
    assert Enum.sort(people) == Enum.sort([hilde, ide])

    for line <- [@first, @second] do
      prompt = say(id, line)
      assert %{"listener" => ^hilde} = last_said(id, me)
      assert prompt =~ ~s("name": "Hilde Brask")
      assert prompt =~ @prices
    end

    assert Chronicle.open_offer(Chronicle.load(id), me) == nil
  end
end
