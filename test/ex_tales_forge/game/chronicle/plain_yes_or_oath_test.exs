defmodule TalesForge.Game.Chronicle.PlainYesOrOathTest do
  @moduledoc """
  Issue #1310: a plain yes or an oath closes the terms a character stated.
  Each line goes in through `Sessions.submit_message/2`, which plays it
  with `Talk.player/3` and runs the turn that answers it. LLM and Jev are
  stubbed. The generic tests read ids from the adventure fixture.
  """
  # async: false - uses stub_llm and the intent_jev switch (mutates app env)
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.TalkStub
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions

  @features Ids.game_features()
  @pack Ids.adventure(@features)
  @start_place Ids.start_place_id()
  @present Enum.filter(@pack.npcs, &(&1["default_location_id"] == @start_place))
  @listener Enum.find(@present, &(List.wrap(&1["stock"]) == []))

  @terms "Three silver a week and a share after the sale. Swear it on your blade and the widows."
  @replaced_source "You still have eight silver left in your pouch."

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    mode = Application.get_env(:ex_tales_forge, :intent_jev)

    id = start_game("Plain yes or oath", @pack.adventure_id)
    TalkStub.put(:pid, self())

    on_exit(fn ->
      Application.put_env(:jev, :endpoints, endpoints)

      if mode,
        do: Application.put_env(:ex_tales_forge, :intent_jev, mode),
        else: Application.delete_env(:ex_tales_forge, :intent_jev)

      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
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
      kind, user, system when kind in [:gm, :character_voice] ->
        send(test_pid, {:prompt, kind, system <> "\n" <> user})
        %{"narrative" => next_line()}

      _kind, _user, _system ->
        :default
    end)

    me = Chronicle.Cast.player(id)
    %{id: id, me: me, listener: Session.id(id, @listener["id"])}
  end

  defp start_game(name, adventure_id) do
    {:ok, session} = Sessions.create_session(%{name: name, adventure_id: adventure_id})
    id = session.id
    _ = Chronicle.run(id, :start)

    on_exit(fn ->
      if pid = Instance.whereis(id), do: GenServer.stop(pid)
    end)

    id
  end

  defp next_line do
    case TalkStub.get(:lines, []) do
      [line | _rest] -> line
      [] -> "The stub narrates."
    end
  end

  # The player says `text`. `Talk.player/3` books the `said` fact, and the
  # turn answers it. Returns the prompt the answering call received.
  defp say(id, me, text, person) do
    {_kind, prompt} = say_call(id, me, text, person)
    prompt
  end

  # As `say/4`, and returns the kind of the answering call with its prompt.
  defp say_call(id, _me, text, person) do
    TalkStub.put(:reads, %{text => %{verb: "/say", person: String.downcase(person)}})
    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, text)
    assert_received {:prompt, kind, prompt}
    {kind, prompt}
  end

  defp stated(id, me, person, terms \\ @terms) do
    TalkStub.put(:lines, [terms])
    say(id, me, "What do you offer for the work?", person)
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

  defp replaced_events(id) do
    Repo.all(
      from e in SessionEvent,
        where: e.game_session_id == ^id and e.kind == "turn.narration_replaced"
    )
  end

  defp assert_accepted(id, me, listener, prompt) do
    mechanical = last_turn(id).mechanical_resolution
    assert mechanical["notes"] == "No skill check required."
    assert mechanical["roll"] in [nil, 0]
    assert mechanical["skill"] in [nil, "none"]

    assert [%{"who" => ^me, "with" => ^listener}] = agreed(id)
    assert prompt =~ "accepted your stated terms or swore to them"
    assert prompt =~ "Confirm it in one line and move on"
  end

  describe "a plain yes or an oath" do
    test "1. 'I agree' to terms with a price books one agreed fact, with no roll", %{
      id: id,
      me: me,
      listener: listener
    } do
      stated(id, me, @listener["name"])
      before = {goods(id, me), goods(id, listener)}
      prompt = say(id, me, "I agree", @listener["name"])
      assert_accepted(id, me, listener, prompt)
      assert {goods(id, me), goods(id, listener)} == before
    end

    test "2a. 'I swear' books one agreed fact", %{id: id, me: me, listener: listener} do
      stated(id, me, @listener["name"])
      prompt = say(id, me, "I swear", @listener["name"])
      assert_accepted(id, me, listener, prompt)
    end

    test "2b. repeating the oath words the character asked for books one agreed fact", %{
      id: id,
      me: me,
      listener: listener
    } do
      stated(id, me, @listener["name"])
      prompt = say(id, me, "On your blade and the widows", @listener["name"])
      assert_accepted(id, me, listener, prompt)
    end

    test "3. a replaced last reply still lets the acceptance book agreed", %{
      id: id,
      me: me,
      listener: listener
    } do
      stated(id, me, @listener["name"])
      TalkStub.put(:lines, [@replaced_source])
      say(id, me, "Tell me again", @listener["name"])
      TalkStub.put(:lines, [])

      refute last_turn(id).narrative == @replaced_source
      assert length(replaced_events(id)) == 1

      prompt = say(id, me, "I agree", @listener["name"])
      assert_accepted(id, me, listener, prompt)
      assert [%{"terms" => terms}] = agreed(id)
      assert terms =~ "Three silver a week"
    end

    test "4. 'I do not agree' and a counter-offer book no agreed fact", %{id: id, me: me} do
      stated(id, me, @listener["name"])
      say(id, me, "I do not agree", @listener["name"])
      assert agreed(id) == []
      say(id, me, "how about two silver instead", @listener["name"])
      assert agreed(id) == []
    end

    test "4b. echoing the terms as a question or a complaint books no agreed fact", %{
      id: id,
      me: me
    } do
      stated(id, me, @listener["name"])
      say(id, me, "Three silver a week? Is that all?", @listener["name"])
      assert agreed(id) == []
      say(id, me, "A share after the sale? That's robbery.", @listener["name"])
      assert agreed(id) == []
    end

    test "5. the next turn with the same character still carries the agreement line", %{
      id: id,
      me: me
    } do
      stated(id, me, @listener["name"])
      say(id, me, "I swear", @listener["name"])
      prompt = say(id, me, "When do we start?", @listener["name"])
      assert prompt =~ "accepted your stated terms or swore to them"
      assert prompt =~ "do not ask for the oath again"
      assert length(agreed(id)) == 1
    end
  end

  describe "Tin Valley content" do
    test "6. Marit's sheet and prompt keep a player who speaks to another character here" do
      id = start_game("Marit stands up", "tin_valley")
      me = Chronicle.Cast.player(id)
      marit = Session.id(id, "marit_harrow")
      other = Session.id(id, "ness_corrow")

      say(id, me, "Marit, what are your terms?", "Marit Harrow")
      {kind, prompt} = say_call(id, me, "I stand up and ask Ness how the road is", "Ness Corrow")
      assert kind == :character_voice
      assert prompt =~ "not leaving and not sneaking away"

      said = id |> Chronicle.load() |> Facts.facts("said") |> List.last()
      assert said["listener"] == other
      refute said["listener"] == marit

      sheet =
        File.read!(
          Path.join(:code.priv_dir(:ex_tales_forge), "adventures/tin_valley/npcs/marit_harrow.md")
        )

      refute sheet =~ "does not trust outsiders"
      assert sheet =~ "careful with outsiders"

      system =
        File.read!(
          Path.join(:code.priv_dir(:ex_tales_forge), "prompts/character_voice_system.txt")
        )

      assert system =~ "stands up or walks to another person in the same place"
      assert system =~ "not leaving and not sneaking away"

      # The prompt of the turn where the player speaks to the other character,
      # and Marit's own prompt, carry the same rule.
      marit_prompt = say(id, me, "Marit, I am still here", "Marit Harrow")
      assert marit_prompt =~ "careful with outsiders"
      refute marit_prompt =~ "does not trust outsiders"
      assert marit_prompt =~ "not leaving and not sneaking away"
    end
  end
end
