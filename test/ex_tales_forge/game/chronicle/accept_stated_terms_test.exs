defmodule TalesForge.Game.Chronicle.AcceptStatedTermsTest do
  @moduledoc """
  Issue #1276: accepting the terms a character stated closes the deal, with no
  Persuasion roll. Jev is stubbed and answers `speak` with skill `persuasion`.
  """
  # async: false - uses stub_llm and the intent_jev switch (mutates app env)
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.TalkStub
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions

  @listener Enum.find(Ids.present_character_ids(), &(&1 != Ids.keeper_id()))
  @terms "Three gold each is what we can bear."

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    mode = Application.get_env(:ex_tales_forge, :intent_jev)

    {:ok, session} =
      Sessions.create_session(%{name: "Accept stated terms", adventure_id: "tin_valley"})

    id = session.id
    _ = Chronicle.run(id, :start)
    TalkStub.put(:pid, self())

    on_exit(fn ->
      Application.put_env(:jev, :endpoints, endpoints)

      if mode,
        do: Application.put_env(:ex_tales_forge, :intent_jev, mode),
        else: Application.delete_env(:ex_tales_forge, :intent_jev)

      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
      if pid = Instance.whereis(id), do: GenServer.stop(pid)
    end)

    Application.put_env(:ex_tales_forge, :intent_jev, :on)

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )

    Req.Test.stub(Jev.HTTP, fn conn ->
      {request, conn} = Jev.Test.request(conn)
      questions = request["questions"] || request[:questions] || %{}

      if Map.has_key?(questions, "gut") or Map.has_key?(questions, :gut),
        do: Jev.Test.respond(conn, gut: :o7),
        else:
          Jev.Test.respond(conn,
            action: :speak,
            skill: :persuasion,
            later: :none,
            safety: :benign,
            confidence: %{action: 0.9, safety: 0.97}
          )
    end)

    test_pid = self()

    stub_llm(fn
      kind, user, _system when kind in [:gm, :character_voice] ->
        send(test_pid, {:prompt, kind, user})
        %{"narrative" => next_line()}

      _kind, _user, _system ->
        :default
    end)

    me = Chronicle.Cast.player(id)
    listener = Session.id(id, @listener)
    %{id: id, me: me, listener: listener}
  end

  defp name, do: Ids.character(@listener)["name"]

  defp next_line do
    case TalkStub.get(:lines, []) do
      [line | _rest] -> line
      [] -> "The stub narrates."
    end
  end

  defp say(id, text) do
    TalkStub.put(:reads, %{text => %{verb: "/say"}})
    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, text)
    assert_received {:prompt, _kind, prompt}
    prompt
  end

  defp stated(id) do
    TalkStub.put(:lines, [@terms])
    say(id, "#{name()}, what pay do you offer?")
    TalkStub.put(:lines, [])
  end

  defp last_turn(id) do
    Sessions.get_session!(id)
    |> Repo.preload(:turns)
    |> Map.get(:turns)
    |> Enum.max_by(& &1.turn_number)
  end

  defp agreed(id), do: id |> Chronicle.load() |> Facts.facts("agreed")

  defp goods(id, who),
    do: {Chronicle.inventory(Chronicle.load(id), who), Chronicle.purse(Chronicle.load(id), who)}

  defp assert_accepted(id, me, listener, prompt) do
    mechanical = last_turn(id).mechanical_resolution
    assert mechanical["notes"] == "No skill check required."
    assert mechanical["roll"] in [nil, 0]

    assert [%{"who" => ^me, "with" => ^listener, "terms" => terms}] = agreed(id)
    assert terms =~ "Three gold"
    assert prompt =~ "The player accepted your stated terms"
    assert prompt =~ "The deal is closed"
  end

  test "'Three gold it is then. Happy?' accepts the stated terms with no roll", %{
    id: id,
    me: me,
    listener: listener
  } do
    stated(id)
    before = {goods(id, me), goods(id, listener)}
    prompt = say(id, "Three gold it is then. Happy?")
    assert_accepted(id, me, listener, prompt)
    assert {goods(id, me), goods(id, listener)} == before
  end

  test "'Deal' accepts the stated terms with no roll", %{id: id, me: me, listener: listener} do
    stated(id)
    prompt = say(id, "Deal")
    assert_accepted(id, me, listener, prompt)
  end

  test "'We accept your pay and terms.' accepts the stated terms with no roll", %{
    id: id,
    me: me,
    listener: listener
  } do
    stated(id)
    prompt = say(id, "We accept your pay and terms.")
    assert_accepted(id, me, listener, prompt)
  end

  test "a later turn with the same listener still shows the agreement", %{id: id} do
    stated(id)
    say(id, "Deal")
    prompt = say(id, "Let's get the wagons on the road")
    assert prompt =~ "accepted your stated terms"
    assert prompt =~ "deal is closed"
  end

  test "a counter-offer is not acceptance, and Persuasion rolls", %{id: id} do
    stated(id)
    say(id, "how about 4 gold, meeting in the middle?")
    assert agreed(id) == []
    mechanical = last_turn(id).mechanical_resolution
    assert mechanical["skill"] == "persuasion"
    assert is_integer(mechanical["roll"])
  end

  test "a different amount is not acceptance", %{id: id} do
    stated(id)
    say(id, "Five gold it is then")
    assert agreed(id) == []
  end

  test "with a trade offer open, deal still buys the offer", %{id: id, me: me} do
    Sessions.submit_message(
      id,
      "/say How much for an ale? to #{Ids.character(Ids.keeper_id())["name"]}"
    )

    assert Offers.open(Chronicle.load(id), me)

    before = Chronicle.purse(Chronicle.load(id), me)
    TalkStub.put(:reads, %{"deal" => "/accept"})
    Sessions.submit_message(id, "deal")
    assert Offers.open(Chronicle.load(id), me) == nil
    assert agreed(id) == []
    assert Chronicle.purse(Chronicle.load(id), me) < before
  end
end
