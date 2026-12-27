defmodule TalesForge.Game.Chronicle.KeepListenerTest do
  @moduledoc """
  Issue #1309: keep the character the player is talking with as the one who
  answers. Boundary tests through `Sessions.submit_message/2` and
  `Talk.player/3` with stubbed LLM and Jev.
  """
  # async: false - uses stub_llm (mutates LLM_PROVIDER/XAI_API_KEY env)
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Chronicle.TalkStub
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions

  @features Ids.game_features()
  @pack Ids.adventure(@features)
  @start_place Ids.start_place_id()

  @present_npcs Enum.filter(@pack.npcs, &(&1["default_location_id"] == @start_place))
  @trader Enum.find(@present_npcs, &(List.wrap(&1["stock"]) != []))
  @non_traders Enum.filter(@present_npcs, &(List.wrap(&1["stock"]) == []))
  @away_npc Enum.find(@pack.npcs, &(&1["default_location_id"] != @start_place))

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "Keep listener", adventure_id: @pack.adventure_id})

    id = session.id
    _ = Chronicle.run(id, :start)
    TalkStub.put(:pid, self())

    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")

      if pid = Instance.whereis(id), do: GenServer.stop(pid)
    end)

    stub_llm(fn
      kind, _user, _system when kind in [:gm, :character_voice] ->
        %{"narrative" => next_line()}

      _kind, _user, _system ->
        :default
    end)

    me = Chronicle.Cast.player(id)
    trader = Session.id(id, @trader["id"])
    [npc_a, npc_b, npc_c | _] = @non_traders
    char_a = Session.id(id, npc_a["id"])
    char_b = Session.id(id, npc_b["id"])
    char_c = Session.id(id, npc_c["id"])
    away = Session.id(id, @away_npc["id"])

    %{
      id: id,
      me: me,
      trader: %{id: trader, name: @trader["name"]},
      char_a: %{id: char_a, name: npc_a["name"], first: first_name(npc_a["name"])},
      char_b: %{id: char_b, name: npc_b["name"], first: first_name(npc_b["name"])},
      char_c: %{id: char_c, name: npc_c["name"], first: first_name(npc_c["name"])},
      away: %{id: away, name: @away_npc["name"], first: first_name(@away_npc["name"])}
    }
  end

  defp first_name(name), do: name |> String.split() |> List.first()

  defp next_line do
    case TalkStub.get(:lines, []) do
      [line | _rest] -> line
      [] -> "The stub narrates."
    end
  end

  defp rows(id), do: Chronicle.load(id)

  defp last_said(id, me),
    do: rows(id) |> Facts.facts("said") |> Enum.filter(&(&1["speaker"] == me)) |> List.last()

  defp last_turn(id) do
    Sessions.get_session!(id) |> Repo.preload(:turns) |> Map.get(:turns) |> List.last()
  end

  defp replaced_events(id) do
    Repo.all(
      from e in SessionEvent,
        where: e.game_session_id == ^id and e.kind == "turn.narration_replaced"
    )
  end

  defp refusals(id) do
    for %{kind: "chronicle.refusal", payload: payload} <- rows(id), do: payload
  end

  defp append_fact(id, payload) do
    Repo.insert!(%SessionEvent{
      game_session_id: id,
      tick: Facts.tick(rows(id)),
      kind: "chronicle.fact",
      actor: "server",
      player_aware: false,
      payload: payload
    })
  end

  describe "narration guard coin check and replacement speaker" do
    test "1. non-trader reply mentioning 'your blade' and a coin amount is not replaced", %{
      id: id,
      char_a: char_a
    } do
      reply = "On your blade: three silver a week, my terms kept."

      TalkStub.put(
        lines: [reply],
        reads: %{"I agree" => %{verb: "/say", person: String.downcase(char_a.name)}}
      )

      assert {:ok, %{status: :processing}} = Sessions.submit_message(id, "I agree")
      assert last_turn(id).narrative == reply
      assert replaced_events(id) == []
    end

    test "2. guarded reply replaced on a turn with said listener A speaks as A, not the trader",
         %{
           id: id,
           char_a: char_a,
           trader: trader
         } do
      TalkStub.put(
        lines: ["You still have eight silver left in your pouch."],
        reads: %{"Tell me again" => %{verb: "/say", person: String.downcase(char_a.name)}}
      )

      assert {:ok, %{status: :processing}} = Sessions.submit_message(id, "Tell me again")
      stored = last_turn(id).narrative
      assert String.starts_with?(stored, char_a.name)
      refute String.starts_with?(stored, trader.name)
      assert length(replaced_events(id)) == 1
    end

    test "3. reply that tells a wrong player balance ('your eight silver') is still replaced", %{
      id: id,
      char_a: char_a
    } do
      reply = "I see your eight silver sitting on the table."

      TalkStub.put(
        lines: [reply],
        reads: %{"How much?" => %{verb: "/say", person: String.downcase(char_a.name)}}
      )

      assert {:ok, %{status: :processing}} = Sessions.submit_message(id, "How much?")
      refute last_turn(id).narrative == reply
      assert length(replaced_events(id)) == 1
    end
  end

  describe "free-text /say listener order" do
    test "4. role alias 'mother' in words wins over the person Jev read", %{
      id: id,
      me: me,
      char_a: char_a,
      char_b: char_b,
      char_c: char_c
    } do
      # Ensure char_c is the one character with the "mother" alias in this scene.
      for other <- [char_a.id, char_b.id] do
        traits = Chronicle.Traits.of(rows(id), other)
        aliases = List.wrap(traits["aliases"]) -- ["mother"]

        append_fact(
          id,
          Map.merge(traits, %{"fact" => "traits", "who" => other, "aliases" => aliases})
        )
      end

      existing = Chronicle.Traits.of(rows(id), char_c.id)

      append_fact(
        id,
        Map.merge(existing, %{"fact" => "traits", "who" => char_c.id, "aliases" => ["mother"]})
      )

      assert %{outcome: {:said, _}} = Talk.player(id, me, "/say Hello to #{char_a.name}")

      line = "I walk up to #{char_b.first}'s mother and repeat my words"
      TalkStub.put(:reads, %{line => %{verb: "/say", person: String.downcase(char_a.name)}})
      assert %{outcome: {:said, _}} = Talk.player(id, me, line)
      assert last_said(id, me)["listener"] == char_c.id
    end

    test "5. character named in words wins over the person Jev read", %{
      id: id,
      me: me,
      char_a: char_a,
      char_b: char_b
    } do
      assert %{outcome: {:said, _}} = Talk.player(id, me, "/say Hello to #{char_a.name}")

      line = "I whisper to #{char_b.first}"
      TalkStub.put(:reads, %{line => %{verb: "/say", person: String.downcase(char_a.name)}})
      assert %{outcome: {:said, _}} = Talk.player(id, me, line)
      assert last_said(id, me)["listener"] == char_b.id
    end

    test "6. with no name and no person read, listener stays the recent partner, not the keeper",
         %{
           id: id,
           me: me,
           char_a: char_a,
           trader: trader
         } do
      assert %{outcome: {:said, _}} = Talk.player(id, me, "/say Hello to #{char_a.name}")

      line = "And what do you need?"
      TalkStub.put(:reads, %{line => %{verb: "/say"}})
      assert %{outcome: {:said, _}} = Talk.player(id, me, line)
      assert last_said(id, me)["listener"] == char_a.id
      refute last_said(id, me)["listener"] == trader.id
    end
  end

  describe "Tin Valley content" do
    test "7. 'Walk up to head woman' as speech reaches Marit Harrow, not the innkeeper" do
      {:ok, session} =
        Sessions.create_session(%{name: "Tin Valley head woman", adventure_id: "tin_valley"})

      id = session.id
      _ = Chronicle.run(id, :start)

      on_exit(fn ->
        if pid = Instance.whereis(id), do: GenServer.stop(pid)
      end)

      me = Chronicle.Cast.player(id)
      marit = Session.id(id, "marit_harrow")
      innkeep = Session.id(id, "innkeep")

      line = "Walk up to head woman"
      TalkStub.put(:reads, %{line => %{verb: "/say", person: "brenna holt"}})
      assert %{outcome: {:said, _}} = Talk.player(id, me, line)
      assert last_said(id, me)["listener"] == marit
      refute last_said(id, me)["listener"] == innkeep
    end
  end

  describe "/go and /walk naming a character" do
    test "8. /go to and /go socialize with a character here turn to them and set next listener",
         %{
           id: id,
           me: me,
           char_a: char_a,
           char_b: char_b
         } do
      assert %{outcome: {:ok, reply}} = Talk.player(id, me, "/go to #{char_a.name}")
      assert reply =~ char_a.name
      assert refusals(id) == []
      assert Facts.facts(rows(id), "move") == []

      line = "What is the plan?"
      TalkStub.put(:reads, %{line => %{verb: "/say"}})
      assert %{outcome: {:said, _}} = Talk.player(id, me, line)
      assert last_said(id, me)["listener"] == char_a.id

      assert %{outcome: {:ok, reply2}} = Talk.player(id, me, "/go socialize with #{char_b.first}")
      assert reply2 =~ char_b.name
      assert refusals(id) == []
      assert Facts.facts(rows(id), "move") == []

      line2 = "How are you holding up?"
      TalkStub.put(:reads, %{line2 => %{verb: "/say"}})
      assert %{outcome: {:said, _}} = Talk.player(id, me, line2)
      assert last_said(id, me)["listener"] == char_b.id
    end

    test "9. /go to a known character not here refuses without claiming they are unknown", %{
      id: id,
      me: me,
      char_a: char_a,
      away: away
    } do
      _ = Chronicle.run(id, {:know, me, away.id})

      assert %{outcome: {:refused, reason}} = Talk.player(id, me, "/go to #{away.name}")
      assert reason =~ away.name
      assert reason =~ "not here"
      refute reason =~ "you know of"

      # When the player leaves a place where they saw a character, refusal names that place.
      other_place = Ids.place_name(Ids.sibling_place_id(), @features)
      assert %{outcome: {:ok, _}} = Talk.player(id, me, "/go #{other_place}")

      assert %{outcome: {:refused, seen_reason}} = Talk.player(id, me, "/go to #{char_a.first}")
      assert seen_reason =~ char_a.name
      assert seen_reason =~ Ids.place_name(@start_place, @features)
      refute seen_reason =~ "you know of"
    end
  end
end
