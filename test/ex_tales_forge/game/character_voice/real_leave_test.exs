defmodule TalesForge.Game.CharacterVoice.RealLeaveTest do
  @moduledoc """
  #1250: a character whose mind picks `leave` moves to an adjacent place.
  The turns are real turns, as `mix character.talk` plays them.
  """
  # async: false - the character talk harness runs real turns
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.CharacterTalk.Capture
  alias TalesForge.Game.CharacterVoice.MindStep.Leave
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Turn
  alias TalesForge.Ops.CharacterTalk.Trace

  @aldo "aldo_of_brennick"
  @pins ["wagon_pin", "water_gate_pin"]

  defp open(scene \\ %{}) do
    {:ok, game_id} = GameTalk.open("tin_valley")
    on_exit(fn -> GameTalk.close(game_id) end)

    :ok =
      GameTalk.setup(
        game_id,
        @aldo,
        Map.merge(
          %{place: "valley_inn", trust: 0.0, items: @pins, witnesses: [], known: true},
          scene
        )
      )

    game_id
  end

  defp say(game_id, words, opts \\ [dry_run: true]) do
    GameTalk.say(%{game_id: game_id, slug: @aldo, words: words}, opts)
  end

  # Presses Aldo until his mind picks leave. Returns the turns.
  defp press_until_leave(game_id, opts \\ [dry_run: true]) do
    Enum.reduce_while(1..8, [], fn n, turns ->
      {:ok, turn} =
        say(game_id, "Aldo, turn #{n}: these pins came from the tunnel. Tell me the truth.", opts)

      turns = turns ++ [turn]
      if turn.mind_step.strategy == "leave", do: {:halt, turns}, else: {:cont, turns}
    end)
  end

  defp id(game_id, slug), do: Session.id(game_id, slug) || slug

  defp moves(game_id, who) do
    game_id
    |> Chronicle.load()
    |> Enum.filter(&match?(%{payload: %{"fact" => "move", "who" => ^who}}, &1))
  end

  defp character(game_id, slug) do
    Repo.one(from c in GameCharacter, where: c.game_session_id == ^game_id and c.slug == ^slug)
  end

  # How far the world clock moved on turn `number`, from the turn rows' events.
  defp clock_step(game_id, number) do
    ticks =
      Repo.all(
        from e in TalesForge.Game.Schemas.SessionEvent,
          where: e.game_session_id == ^game_id and e.turn_number in ^[number - 1, number],
          order_by: [asc: e.turn_number],
          select: {e.turn_number, e.tick}
      )

    before =
      ticks |> Enum.filter(&(elem(&1, 0) == number - 1)) |> Enum.map(&elem(&1, 1)) |> Enum.max()

    now = ticks |> Enum.filter(&(elem(&1, 0) == number)) |> Enum.map(&elem(&1, 1)) |> Enum.max()
    now - before
  end

  defp world(game_id), do: Repo.get!(GameSession, game_id).world_state

  defp prefix(user) do
    [prefix_part, _] = String.split(user, "\n\n## Your mind right now\n", parts: 2)
    prefix_part |> String.split("\\n\\n") |> hd()
  end

  defp tail(user) do
    [_, tail_and_turn] = String.split(user, "\n\n## Your mind right now\n", parts: 2)
    [tail, _] = String.split(tail_and_turn, "\n\n## This turn\n", parts: 2)
    tail
  end

  describe "pick the destination" do
    @world %{
      "locations" => %{
        "region" => %{},
        "village" => %{"parent" => "region"},
        "inn" => %{"parent" => "village", "exits" => ["yard", "square"]},
        "yard" => %{"parent" => "village", "exits" => ["inn"]},
        "square" => %{"parent" => "village"},
        "cellar" => %{"parent" => "inn"},
        "alone" => %{}
      }
    }

    test "the home or workplace wins when it is adjacent" do
      assert Leave.pick(@world, "inn", "square") == "square"
    end

    test "the home does not win when it is the current place or not adjacent" do
      assert Leave.pick(@world, "inn", "inn") == "village"
      assert Leave.pick(@world, "inn", "region") == "village"
    end

    test "otherwise the way out: the only route, then the enclosing place" do
      # yard has one route, inn, and its enclosing place, village: the enclosing place wins.
      assert Leave.pick(@world, "yard", nil) == "village"
      # cellar has no route: its only way on is its enclosing place, inn.
      assert Leave.pick(@world, "cellar", nil) == "inn"
      # no parent and one route: the only route.
      world = put_in(@world, ["locations", "yard", "parent"], nil)
      assert Leave.pick(world, "yard", nil) == "inn"
    end

    test "otherwise the first adjacent place" do
      # A place with no door, no enclosing place and two routes: the first adjacent place.
      world = %{
        "locations" => %{
          "hall" => %{"exits" => ["east", "west"]},
          "east" => %{},
          "west" => %{}
        }
      }

      assert Leave.pick(world, "hall", nil) == "east"
      assert Leave.pick(world, "hall", "west") == "west"
    end

    test "no adjacent place means stay" do
      assert Leave.pick(@world, "alone", "inn") == :stays
      assert Leave.pick(@world, nil, "inn") == :stays
    end
  end

  describe "the real turn" do
    test "pressing Aldo until leave moves him to the way out, and the clock stays" do
      game_id = open()
      aldo = id(game_id, @aldo)
      turns = press_until_leave(game_id)
      last = List.last(turns)
      assert last.mind_step.strategy == "leave"
      assert %{place: "tin_valley_village", from: "valley_inn"} = last.mind_step.leave

      assert [%{payload: %{"from" => "valley_inn", "to" => "tin_valley_village", "ticks" => 0}}] =
               moves(game_id, aldo)

      assert Facts.place(Chronicle.load(game_id), aldo) == "tin_valley_village"
      assert character(game_id, @aldo).location_id == "tin_valley_village"
      refute @aldo in (world(game_id)["present_npcs"] || [])

      # The leave adds no game time: the leaving turn moves the clock by the same
      # amount as the turn before it.
      assert clock_step(game_id, length(turns)) == clock_step(game_id, length(turns) - 1)

      assert [_one_at] =
               game_id
               |> Chronicle.load()
               |> Enum.filter(
                 &match?(
                   %{
                     payload: %{"fact" => "at", "thing" => ^aldo, "place" => "tin_valley_village"}
                   },
                   &1
                 )
               )
               |> Enum.filter(&(&1.tick == List.last(Chronicle.load(game_id)).tick))
    end

    test "the character voice prompt names the destination inside the mind tail, and the prefix stays" do
      game_id = open()
      turns = press_until_leave(game_id)
      last = List.last(turns)
      before = Enum.at(turns, -2)
      assert before.mind_step.strategy != "leave"

      user = List.last(last.messages).content
      assert tail(user) =~ "You leave now and go to Tin Valley village."
      assert tail(user) =~ "Name Tin Valley village in your reply as you walk out."
      refute tail(List.last(before.messages).content) =~ "You leave now"
      assert prefix(user) == prefix(List.last(before.messages).content)

      [_, after_tail] =
        String.split(user, "You leave now and go to Tin Valley village.", parts: 2)

      assert after_tail =~ "## This turn"
    end

    test "the trace shows the leave line" do
      game_id = open()
      last = List.last(press_until_leave(game_id))
      assert Trace.format(last.mind_step) =~ "leave: Valley Inn -> Tin Valley village"
      assert Trace.markdown(last.mind_step) =~ "leave: Valley Inn -> Tin Valley village"
    end

    test "after the leave, the player goes to the destination and Aldo is present there" do
      game_id = open()
      _turns = press_until_leave(game_id)
      player = Cast.player(game_id)
      assert %{outcome: {:ok, _}} = Talk.player(game_id, player, "/go tin valley village")

      aldo = id(game_id, @aldo)
      rows = Chronicle.load(game_id)
      assert Facts.place(rows, player) == "tin_valley_village"
      assert Facts.place(rows, aldo) == "tin_valley_village"
      assert aldo in Facts.perceived(rows, player).people
      assert @aldo in (world(game_id)["present_npcs"] || [])
    end

    test "the leave turn result already excludes the departed character from present_npcs (#1259)" do
      game_id = open()

      for n <- 1..3 do
        {:ok, _} =
          say(game_id, "Aldo, turn #{n}: these pins came from the tunnel. Tell me the truth.")
      end

      line =
        "/say Aldo, turn 4: these pins came from the tunnel. Tell me the truth. to Aldo of Brennick"

      assert %{outcome: {:said, _}} = Talk.player(game_id, Cast.player(game_id), line)

      action =
        PlayerAction.encode(%PlayerAction{
          overall_intent: line,
          action: %SingleAction{action_type: :talk}
        })

      {:ok, payload} =
        Turn.run(game_id, {line, action}, said: true, adapters: Capture.adapters(true, nil))

      {_messages, step} = Capture.drain()
      assert step.strategy == "leave"
      refute @aldo in (payload.world_state["present_npcs"] || [])
      assert is_map(payload.world_state["character"])
    end

    test "a failed reply books no move" do
      game_id = open()
      aldo = id(game_id, @aldo)

      for n <- 1..3 do
        {:ok, _} =
          say(game_id, "Aldo, turn #{n}: these pins came from the tunnel. Tell me the truth.")
      end

      caller = fn _messages -> {:error, :boom} end

      assert {:error, _} =
               say(game_id, "Aldo, last chance: tell me the truth about the pins.",
                 caller: caller
               )

      assert moves(game_id, aldo) == []
      assert Facts.place(Chronicle.load(game_id), aldo) == "valley_inn"
    end
  end

  describe "social roll, stay and idempotency" do
    defp social(game_id) do
      line = "I intimidate Aldo"

      action =
        PlayerAction.encode(%PlayerAction{
          overall_intent: line,
          action: %SingleAction{
            action_type: :other,
            target: nil,
            parameters: %{"skill" => "intimidation"}
          }
        })

      {:ok, payload} = Turn.run(game_id, {line, action}, adapters: Capture.adapters(true, nil))
      {messages, step} = Capture.drain()
      {messages, step, payload}
    end

    test "a social roll turn gives the GM the same destination fact" do
      game_id = open()

      for n <- 1..3 do
        {:ok, _} =
          say(game_id, "Aldo, turn #{n}: these pins came from the tunnel. Tell me the truth.")
      end

      {messages, step, payload} = social(game_id)
      assert step.strategy == "leave"
      assert %{place: "tin_valley_village"} = step.leave
      text = Enum.map_join(messages, "\n", & &1.content)
      assert text =~ "Aldo of Brennick leaves now and goes to Tin Valley village."
      assert text =~ "Name Tin Valley village in the narration as Aldo of Brennick walks out."
      refute @aldo in (payload.world_state["present_npcs"] || [])
      assert length(moves(game_id, id(game_id, @aldo))) == 1
    end

    test "a social roll turn with no leave has no leave section" do
      game_id = open()
      {messages, step, _payload} = social(game_id)
      refute step.strategy == "leave"
      text = Enum.map_join(messages, "\n", & &1.content)
      refute text =~ "A character leaves now"
    end

    test "with no adjacent place, no move is booked and the character stays present" do
      {:ok, game_id} = GameTalk.open("tin_valley")
      on_exit(fn -> GameTalk.close(game_id) end)

      Chronicle.ask(
        game_id,
        Chronicle.load(game_id),
        {:seed, [%{"fact" => "place", "id" => "sealed_room", "name" => "Sealed Room"}]}
      )

      :ok =
        GameTalk.setup(game_id, @aldo, %{
          place: "sealed_room",
          trust: 0.0,
          items: @pins,
          witnesses: [],
          known: true
        })

      turns = press_until_leave(game_id)
      last = List.last(turns)
      assert last.mind_step.leave == :stays
      assert moves(game_id, id(game_id, @aldo)) == []
      assert Facts.place(Chronicle.load(game_id), id(game_id, @aldo)) == "sealed_room"
      # The character is still here for the player: the player can still speak to him.
      assert {:ok, _} = say(game_id, "Aldo, are you still here?")
      assert Trace.format(last.mind_step) =~ "leave: stays, no route"
    end

    test "applying the same turn number twice books one move" do
      game_id = open()

      for n <- 1..3 do
        {:ok, _} =
          say(game_id, "Aldo, turn #{n}: these pins came from the tunnel. Tell me the truth.")
      end

      me = self()
      base = Capture.adapters(true, nil)

      adapters = %{
        base
        | store: fn p ->
            send(me, {:store, p})
            base.store.(p)
          end
      }

      line =
        "/say Aldo, turn 4: these pins came from the tunnel. Tell me the truth. to Aldo of Brennick"

      Talk.player(game_id, Cast.player(game_id), line)

      action =
        PlayerAction.encode(%PlayerAction{
          overall_intent: line,
          action: %SingleAction{action_type: :talk}
        })

      {:ok, _} = Turn.run(game_id, {line, action}, said: true, adapters: adapters)
      {_messages, step} = Capture.drain()
      assert step.strategy == "leave"
      assert_received {:store, store}
      assert {:error, _reason} = Persist.persist(store)

      aldo = id(game_id, @aldo)
      assert length(moves(game_id, aldo)) == 1
      assert character(game_id, @aldo).location_id == "tin_valley_village"
    end
  end
end
