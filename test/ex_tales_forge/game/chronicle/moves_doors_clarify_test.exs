defmodule TalesForge.Game.Chronicle.MovesDoorsClarifyTest do
  @moduledoc """
  Issue #1312: moves, doors and clarify questions follow what the player said.
  Boundary tests through `Talk.player/3` and `Sessions.submit_message/2`,
  with stubbed LLM and Jev. The generic tests read ids from the adventure.
  """
  # async: false - uses stub_llm and the intent_jev switch (mutates app env)
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Chronicle.TalkStub
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Pack

  @features Ids.game_features()
  @pack Ids.adventure(@features)
  @start_place Ids.start_place_id()
  @present Enum.filter(@pack.npcs, &(&1["default_location_id"] == @start_place))
  @away Enum.find(@pack.npcs, &(&1["default_location_id"] not in [nil, @start_place]))

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    mode = Application.get_env(:ex_tales_forge, :intent_jev)

    id = start_game("Moves doors clarify", @pack.adventure_id)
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

    test_pid = self()

    stub_llm(fn
      kind, user, system when kind in [:gm, :character_voice] ->
        send(test_pid, {:prompt, kind, system <> "\n" <> user})
        %{"narrative" => "The stub narrates."}

      _kind, _user, _system ->
        :default
    end)

    me = Chronicle.Cast.player(id)
    [here | _] = @present

    %{
      id: id,
      me: me,
      here: %{id: Session.id(id, here["id"]), name: here["name"], first: first_name(here["name"])},
      away:
        @away &&
          %{
            id: Session.id(id, @away["id"]),
            name: @away["name"],
            first: first_name(@away["name"]),
            place: @away["default_location_id"]
          }
    }
  end

  defp first_name(name), do: name |> String.split() |> List.first()

  defp start_game(name, adventure_id) do
    {:ok, session} = Sessions.create_session(%{name: name, adventure_id: adventure_id})
    id = session.id
    _ = Chronicle.run(id, :start)

    on_exit(fn ->
      if pid = Instance.whereis(id), do: GenServer.stop(pid)
    end)

    id
  end

  defp rows(id), do: Chronicle.load(id)
  defp place(id, who), do: Facts.place(rows(id), who)
  defp moves(id), do: Facts.facts(rows(id), "move")

  defp prompts do
    receive do
      {:prompt, _kind, prompt} -> [prompt | prompts()]
    after
      0 -> []
    end
  end

  describe "clarify candidates" do
    test "1. a clarify turn offers no place the words do not mention", %{
      id: id,
      here: here
    } do
      text = "Maybe #{here.first}, or something"
      TalkStub.put(:reads, %{text => %{verb: "/say", person: String.downcase(here.name)}})

      Req.Test.stub(Jev.HTTP, fn conn ->
        {request, conn} = Jev.Test.request(conn)
        questions = request["questions"] || %{}

        if Map.has_key?(questions, "gut") do
          Jev.Test.respond(conn, gut: :o7)
        else
          {label, _name} = place_option(questions)

          Jev.Test.respond(conn,
            action: :speak,
            target: String.to_existing_atom(label),
            safety: :benign,
            confidence: %{action: 0.02, safety: 0.97},
            probabilities: %{
              action: %{speak: 0.4, move: 0.38, observe: 0.22},
              target: %{label => 0.7, "none" => 0.3}
            }
          )
        end
      end)

      assert {:ok, _} = Sessions.submit_message(id, text)
      all = prompts() |> Enum.join("\n")
      place_name = :persistent_term.get({__MODULE__, :place})
      assert all =~ "Player's intent: unclear"
      refute all =~ "go to #{place_name}"
    end
  end

  # A place candidate of the target question: its label and its plain name.
  # The stub stores the plain name for the assertion.
  defp place_option(questions) do
    {label, text} =
      questions
      |> get_in(["target", "criteria"])
      |> Enum.filter(fn {_label, text} -> text =~ ~r/\((?:exit|place beyond)/ end)
      |> Enum.sort()
      |> hd()

    name = text |> String.split(" (") |> hd()
    :persistent_term.put({__MODULE__, :place}, name)
    {label, name}
  end

  describe "moves to a character" do
    test "2. walk up to or locate a character here is not a move to another place", %{
      id: id,
      me: me,
      here: here
    } do
      other = Ids.sibling_place_id()

      for text <- ["Walk up to #{here.first}", "Locate #{here.first}"] do
        TalkStub.put(:reads, %{text => %{verb: "/go", place: other}})
        said = Talk.player(id, me, text)
        assert place(id, me) == @start_place, text
        assert moves(id) == [], text
        refute inspect(said.narration) =~ other, text
      end
    end

    test "3. locate a character elsewhere says where the character is and moves nobody", %{
      id: id,
      me: me,
      away: away
    } do
      assert away, "the fixture has a character elsewhere"
      text = "Locate #{away.first}"
      TalkStub.put(:reads, %{text => %{verb: "/go", place: Ids.sibling_place_id()}})
      said = Talk.player(id, me, text)
      where = place(id, away.id)
      world = Facts.world(rows(id))
      assert said.outcome |> elem(1) =~ TalesForge.Game.Rules.Movement.name(world, where)
      assert place(id, me) == @start_place
      assert moves(id) == []
    end
  end

  describe "plain names" do
    test "4. a GM prompt with a place target has the plain name and not the id", %{id: id} do
      target = Ids.sibling_place_id()
      name = Ids.place_name(target, @features)
      text = "I go to #{name}"
      TalkStub.put(:reads, %{text => %{verb: "/say"}})

      Req.Test.stub(Jev.HTTP, fn conn ->
        {request, conn} = Jev.Test.request(conn)
        questions = request["questions"] || request[:questions] || %{}

        if Map.has_key?(questions, "gut") or Map.has_key?(questions, :gut),
          do: Jev.Test.respond(conn, gut: :o7),
          else:
            Jev.Test.respond(conn,
              action: :move,
              target: target,
              safety: :benign,
              confidence: %{action: 0.95, safety: 0.97}
            )
      end)

      assert {:ok, _} = Sessions.submit_message(id, text)
      all = prompts() |> Enum.join("\n")
      assert all =~ name
      refute all =~ target
    end
  end

  describe "clarify" do
    test "5. the clarify prompt has no meal example" do
      section =
        TalesForge.Game.Context.player_request_section(%{
          clarify: %{
            "words" => "Open door and enter",
            "candidates" => ["go to a place"],
            "style" => "helpful"
          }
        })

      refute section =~ "A meal? You hungry?"
    end
  end

  describe "refusal narration" do
    test "8. a speech refusal with nobody present names the current place", %{id: id, me: me} do
      # Move every other person away, so nobody here hears the player.
      for person <- Facts.perceived(rows(id), me).people do
        _ =
          Chronicle.run(
            id,
            {:seed, [%{"fact" => "at", "thing" => person, "place" => Ids.sibling_place_id()}]}
          )
      end

      said = Talk.player(id, me, "'Anyone there?")
      assert {:refused, "nobody here hears you"} = said.outcome
      text = TalesForge.Game.Chronicle.Talk.Narration.text(said.narration)
      assert text =~ "The current place: #{Ids.place_name(place(id, me), @features)}"
    end
  end

  describe "Tin Valley content" do
    test "6. open door and enter from the village goes into the Valley Inn" do
      id = start_game("Tin Valley door", "tin_valley")
      me = Chronicle.Cast.player(id)
      assert %{outcome: {:ok, _}} = Talk.player(id, me, "/go out")
      assert place(id, me) == "tin_valley_village"

      TalkStub.put(:reads, %{
        "Open door and enter" => %{verb: "/say"},
        "Open door" => %{verb: "/say"}
      })

      said = Talk.player(id, me, "Open door and enter")
      assert place(id, me) == "valley_inn", inspect(said.outcome)

      assert %{outcome: {:ok, _}} = Talk.player(id, me, "/go out")
      said = Talk.player(id, me, "Open door")
      assert place(id, me) == "valley_inn", inspect(said.outcome)
      refute (said.prose || "") =~ ~r/step(ped)? out/i
    end

    test "7. every Tin Valley character has a sex that matches its appearance" do
      pack = Pack.load("tin_valley", ["inn_world"])

      for npc <- pack.npcs do
        look = String.downcase(npc["appearance"] || "")

        expected =
          cond do
            look =~ ~r/\b(woman|girl)\b/ -> "female"
            look =~ ~r/\b(man|boy)\b/ -> "male"
            true -> nil
          end

        assert npc["sex"] in ["male", "female"], npc["id"]
        if expected, do: assert(npc["sex"] == expected, npc["id"])
      end

      ness = Enum.find(pack.npcs, &(&1["id"] == "ness_corrow"))
      assert ness["sex"] == "female"
    end
  end
end
