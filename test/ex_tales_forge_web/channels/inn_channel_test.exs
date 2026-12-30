defmodule TalesForgeWeb.InnChannelTest do
  # async: false - uses stub_llm and changes the global :reviewer_access and adventure application env
  use TalesForge.DataCase, async: false

  import Phoenix.ChannelTest
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Accounts.Players
  alias TalesForge.Accounts.Players.Profile
  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Schemas.{GameSession, Turn}
  alias TalesForgeWeb.{Endpoint, InnChannel, InnSocket}

  @endpoint Endpoint
  @code "interview-reviewer-code-test"

  setup do
    saved = Application.get_env(:ex_tales_forge, :reviewer_access)

    on_exit(fn ->
      Application.put_env(:ex_tales_forge, :reviewer_access, saved)
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    test_pid = self()

    stub_llm(fn kind, user, _system ->
      send(test_pid, {:llm, kind, user})

      if kind in [:gm, :character_voice],
        do: %{"narrative" => "Welcome to the inn."},
        else: :default
    end)

    {:ok, signed_in} = Players.sign_in(%Profile{x_user_id: "1349", x_username: "innplayer"})
    {:ok, player} = Players.approve(signed_in.id, "t")
    token = Phoenix.Token.sign(Endpoint, "inn_socket", %{owner: player.id, team?: false})
    {:ok, socket} = connect(InnSocket, %{"token" => token})

    %{player: player, socket: socket}
  end

  defp question do
    item = hd(Ids.character(Ids.keeper_id())["stock"])["name"]
    "  What is the price of #{item}?  "
  end

  defp join_inn(socket) do
    {:ok, _reply, joined} = subscribe_and_join(socket, InnChannel, "inn:valley", %{})
    joined
  end

  defp game(socket), do: Repo.get!(GameSession, socket.assigns.game_id)

  defp turns(game_id) do
    Repo.all(from t in Turn, where: t.game_session_id == ^game_id, order_by: t.turn_number)
  end

  defp record_turns(game_id, count, seconds_ago) do
    last = turns(game_id) |> List.last()
    start = if last, do: last.turn_number, else: 0
    at = DateTime.utc_now() |> DateTime.add(-seconds_ago, :second) |> DateTime.truncate(:second)

    for n <- 1..count do
      Repo.insert!(%Turn{
        game_session_id: game_id,
        turn_number: start + n,
        player_action: "Good evening.",
        narrative: "Good evening.",
        inserted_at: at
      })
    end
  end

  defp drain_llm do
    receive do
      {:llm, _, _} -> drain_llm()
    after
      0 -> :ok
    end
  end

  test "talks to the keeper, stores the turn and resumes the same game", %{
    socket: socket,
    player: player
  } do
    channel = join_inn(socket)
    first = game(channel)
    assert first.owner == player.id
    assert first.world_state["adventure_id"] == Ids.adventure_id()
    assert first.world_state["location_id"] == Ids.start_place_id()

    ref = push(channel, "say", %{"words" => question()})
    assert_reply ref, :ok, %{reply: reply, mood: _mood}, 5000
    assert reply =~ "Welcome to the inn."

    assert [%Turn{} | _] = stored = turns(first.id)
    last = List.last(stored)
    assert last.player_action =~ String.trim(question())
    assert last.narrative =~ "Welcome to the inn."

    assert_received {:llm, :character_voice, prompt}
    assert prompt =~ hd(Ids.character(Ids.keeper_id())["stock"])["name"]

    again = join_inn(socket)
    assert again.assigns.game_id == first.id
  end

  test "replies unavailable when the configured adventure is missing", %{
    socket: socket,
    player: player
  } do
    previous = Application.fetch_env!(:ex_tales_forge, TalesForge.Game.Inn)
    on_exit(fn -> Application.put_env(:ex_tales_forge, TalesForge.Game.Inn, previous) end)

    Application.put_env(:ex_tales_forge, TalesForge.Game.Inn, adventure_id: "missing_adventure")

    assert {:error, :unavailable} = TalesForge.Game.open_inn(player.id)

    assert {:error, %{reason: "unavailable"}} =
             subscribe_and_join(socket, InnChannel, "inn:valley", %{})

    assert Repo.all(from s in GameSession, where: s.owner == ^player.id) == []
    refute_received {:llm, _, _}
  end

  test "connects a named reviewer with a reviewer access code" do
    Application.put_env(:ex_tales_forge, :reviewer_access,
      codes: [{"interview1", @code}],
      until: Date.to_iso8601(Date.add(Date.utc_today(), 1))
    )

    assert {:ok, socket} = connect(InnSocket, %{"code" => @code})
    assert socket.assigns.owner == "reviewer:label:interview1"
    assert socket.assigns.team? == false
    assert game(join_inn(socket)).owner == "reviewer:label:interview1"
  end

  test "rejects missing credentials, invalid tokens and invalid reviewer codes", %{player: player} do
    Application.put_env(:ex_tales_forge, :reviewer_access,
      codes: [{"interview1", @code}],
      until: Date.to_iso8601(Date.add(Date.utc_today(), 1))
    )

    expired =
      Phoenix.Token.sign(
        Endpoint,
        "inn_socket",
        %{owner: player.id, team?: false},
        signed_at: System.system_time(:second) - 86_401
      )

    assert :error = connect(InnSocket, %{})
    assert :error = connect(InnSocket, %{"token" => "invalid"})
    assert :error = connect(InnSocket, %{"token" => expired})
    assert :error = connect(InnSocket, %{"code" => "invalid-reviewer-code-test"})
  end

  test "rejects blank words and words over 500 characters", %{socket: socket} do
    channel = join_inn(socket)
    before = length(turns(channel.assigns.game_id))
    drain_llm()

    for words <- ["", "   \n", String.duplicate("a", 501)] do
      ref = push(channel, "say", %{"words" => words})
      assert_reply ref, :error, %{reason: "invalid_words"}
    end

    assert length(turns(channel.assigns.game_id)) == before
    refute_received {:llm, _, _}
  end

  test "limits a non-team owner with 30 turns in the past hour", %{socket: socket} do
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    record_turns(game_id, 30 - length(turns(game_id)), 60)
    drain_llm()

    ref = push(channel, "say", %{"words" => question()})
    assert_reply ref, :error, %{reason: "rate_limited"}
    assert length(turns(game_id)) == 30
    refute_received {:llm, _, _}
  end

  test "a turn older than one hour leaves room for another turn", %{socket: socket} do
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    record_turns(game_id, 29 - length(turns(game_id)), 60)
    record_turns(game_id, 1, 3601)

    ref = push(channel, "say", %{"words" => question()})
    assert_reply ref, :ok, %{reply: reply}, 5000
    assert is_binary(reply)
    assert length(turns(game_id)) == 31
  end

  defp hearth_fixture do
    Ids.place(Ids.start_place_id())["fixtures"]
    |> Enum.find(&(String.downcase(&1) =~ ~r/hearth|fire/))
  end

  defp keeper_chronicle_id(game_id) do
    TalesForge.Game.Chronicle.Session.id(game_id, Ids.keeper_id())
  end

  defp chronicle_facts(game_id, kind) do
    game_id
    |> TalesForge.Game.Chronicle.load()
    |> Enum.filter(&match?(%{kind: "chronicle.fact", payload: %{"fact" => ^kind}}, &1))
    |> Enum.map(& &1.payload)
  end

  defp adjacent_to_fixture?(world_state, slug, fixture) do
    case TalesForge.World.grid_position(world_state, slug) do
      {grid, %{cell: {x, y, z}}} ->
        [{x, y - 1, z}, {x, y + 1, z}, {x - 1, y, z}, {x + 1, y, z}]
        |> Enum.any?(fn coord ->
          case TalesForge.World.cell_at(grid, coord) do
            %{item: item, aliases: aliases} ->
              terms = [item | List.wrap(aliases)] |> Enum.map(&String.downcase/1)
              Enum.any?(terms, &String.contains?(&1, String.downcase(fixture)))

            _none ->
              false
          end
        end)

      _none ->
        false
    end
  end

  defp stub_hearth_requests do
    TalesForge.Game.Chronicle.TalkStub.put(:requests, %{
      "Could you stoke the fire?" => "tend_hearth",
      "Please stoke the fire!" => "tend_hearth"
    })
  end

  test "keeper agrees to stoke the fire, walks to hearth on arrival, and grounds her next line",
       %{socket: socket} do
    stub_hearth_requests()
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    keeper = Ids.keeper_id()
    fixture = hearth_fixture()
    expected_cmd = "/go #{fixture}"

    ref = push(channel, "say", %{"words" => "Could you stoke the fire?"})
    assert_reply ref, :ok, %{reply: reply}, 5000
    assert is_binary(reply)
    assert_push "command", %{command: ^expected_cmd, character: ^keeper}

    assert [%{"fact" => "errand", "status" => "sent", "fixture" => ^fixture}] =
             chronicle_facts(game_id, "errand")

    drain_llm()

    arr_ref =
      push(channel, "command", %{"command" => expected_cmd, "character" => keeper})

    assert_reply arr_ref, :ok, %{command: ^expected_cmd, character: ^keeper, facts: facts}, 5000

    assert Enum.any?(
             facts,
             &match?(%{"fact" => "reached", "fixture" => ^fixture, "player_present" => true}, &1)
           )

    assert [%{"fact" => "reached", "fixture" => ^fixture, "player_present" => true}] =
             chronicle_facts(game_id, "reached")

    assert adjacent_to_fixture?(game(channel).world_state, keeper, fixture)

    # Second arrival is rejected and books nothing
    dup_ref =
      push(channel, "command", %{"command" => expected_cmd, "character" => keeper})

    assert_reply dup_ref, :error, %{reason: "no_open_errand"}
    assert length(chronicle_facts(game_id, "reached")) == 1

    # Next line is grounded in having just stoked the fire
    next_ref = push(channel, "say", %{"words" => "Thank you, that feels warmer."})
    assert_reply next_ref, :ok, %{reply: _}, 5000
    assert_received {:llm, :character_voice, prompt}
    assert prompt =~ "just reached the #{fixture} and stoked the fire"
  end

  test "keeper refuses on low trust, pushes no walk, and rejects arrival", %{socket: socket} do
    stub_hearth_requests()
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    keeper = Ids.keeper_id()
    fixture = hearth_fixture()

    :ok = TalesForge.Game.CharacterTalk.setup(game_id, keeper, %{trust: -0.6})
    drain_llm()

    ref = push(channel, "say", %{"words" => "Could you stoke the fire?"})
    assert_reply ref, :ok, %{reply: _}, 5000
    refute_push "command", _

    assert_received {:llm, :character_voice, prompt}
    assert prompt =~ "refuse to stoke the #{fixture}"
    assert chronicle_facts(game_id, "errand") == []

    arr_ref =
      push(channel, "command", %{"command" => "/go #{fixture}", "character" => keeper})

    assert_reply arr_ref, :error, %{reason: "no_open_errand"}
    assert chronicle_facts(game_id, "reached") == []
  end

  test "rejects unrequested arrival, unknown fixture, and unsupported command without booking", %{
    socket: socket
  } do
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    keeper = Ids.keeper_id()
    fixture = hearth_fixture()
    before_pos = TalesForge.World.grid_position(game(channel).world_state, keeper)
    before_rows = length(TalesForge.Game.Chronicle.load(game_id))

    ref1 = push(channel, "command", %{"command" => "/go #{fixture}", "character" => keeper})
    assert_reply ref1, :error, %{reason: "no_open_errand"}

    ref2 = push(channel, "command", %{"command" => "/go nonexistent", "character" => keeper})
    assert_reply ref2, :error, %{reason: "no_open_errand"}

    ref3 = push(channel, "command", %{"command" => "/look", "character" => keeper})
    assert_reply ref3, :error, %{reason: "unsupported_command"}

    assert TalesForge.World.grid_position(game(channel).world_state, keeper) == before_pos
    assert length(TalesForge.Game.Chronicle.load(game_id)) == before_rows
  end

  test "rejects an arrival at a fixture other than the errand's, then accepts the hearth",
       %{socket: socket} do
    stub_hearth_requests()
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    keeper = Ids.keeper_id()
    fixture = hearth_fixture()
    other = Enum.find(Ids.place(Ids.start_place_id())["fixtures"], &(&1 != fixture))
    expected_cmd = "/go #{fixture}"

    ref = push(channel, "say", %{"words" => "Could you stoke the fire?"})
    assert_reply ref, :ok, %{reply: _}, 5000
    assert_push "command", %{command: ^expected_cmd, character: ^keeper}

    before_pos = TalesForge.World.grid_position(game(channel).world_state, keeper)
    before_rows = TalesForge.Game.Chronicle.load(game_id)

    bad_ref = push(channel, "command", %{"command" => "/go #{other}", "character" => keeper})
    assert_reply bad_ref, :error, %{reason: "unexpected_fixture"}, 5000
    assert TalesForge.Game.Chronicle.load(game_id) == before_rows
    assert TalesForge.World.grid_position(game(channel).world_state, keeper) == before_pos

    arr_ref = push(channel, "command", %{"command" => expected_cmd, "character" => keeper})
    assert_reply arr_ref, :ok, %{facts: _}, 5000
    assert [%{"fixture" => ^fixture}] = chronicle_facts(game_id, "reached")
  end

  test "rejects a command for a character who is not in the inn, books no fact and keeps her position",
       %{socket: socket} do
    stub_hearth_requests()
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    keeper = Ids.keeper_id()
    fixture = hearth_fixture()
    expected_cmd = "/go #{fixture}"

    ref = push(channel, "say", %{"words" => "Could you stoke the fire?"})
    assert_reply ref, :ok, %{reply: _}, 5000
    assert_push "command", %{command: ^expected_cmd, character: ^keeper}

    who = keeper_chronicle_id(game_id)

    TalesForge.Game.Chronicle.run(
      game_id,
      {:seed, [%{"fact" => "at", "thing" => who, "place" => nil}]}
    )

    before_pos = TalesForge.World.grid_position(game(channel).world_state, keeper)
    before_rows = TalesForge.Game.Chronicle.load(game_id)

    arr_ref = push(channel, "command", %{"command" => expected_cmd, "character" => keeper})

    assert_reply arr_ref, :error, %{reason: "character_not_in_inn"}, 5000
    assert TalesForge.Game.Chronicle.load(game_id) == before_rows
    assert chronicle_facts(game_id, "reached") == []
    assert TalesForge.World.grid_position(game(channel).world_state, keeper) == before_pos
  end

  test "asking again while keeper is walking does not send a second walk", %{socket: socket} do
    stub_hearth_requests()
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    keeper = Ids.keeper_id()
    fixture = hearth_fixture()
    expected_cmd = "/go #{fixture}"

    ref1 = push(channel, "say", %{"words" => "Could you stoke the fire?"})
    assert_reply ref1, :ok, %{reply: _}, 5000
    assert_push "command", %{command: ^expected_cmd, character: ^keeper}

    ref2 = push(channel, "say", %{"words" => "Please stoke the fire!"})
    assert_reply ref2, :ok, %{reply: _}, 5000
    refute_push "command", _

    assert length(chronicle_facts(game_id, "errand")) == 1

    arr_ref = push(channel, "command", %{"command" => expected_cmd, "character" => keeper})
    assert_reply arr_ref, :ok, %{facts: _}, 5000
    assert length(chronicle_facts(game_id, "reached")) == 1
  end

  test "player leaving mid-errand lets keeper finish and her next line notes the player was gone",
       %{socket: socket} do
    stub_hearth_requests()
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    keeper = Ids.keeper_id()
    player_id = Ids.player_id()
    fixture = hearth_fixture()
    start_name = Ids.place_name(Ids.start_place_id())

    ref1 = push(channel, "say", %{"words" => "Could you stoke the fire?"})
    assert_reply ref1, :ok, %{reply: _}, 5000
    assert_push "command", %{command: "/go " <> ^fixture, character: ^keeper}

    # Player walks out of the inn using MudSpeak /go
    leave_ref = push(channel, "command", %{"command" => "/go out", "character" => player_id})
    assert_reply leave_ref, :ok, %{facts: move_facts}, 5000
    assert Enum.any?(move_facts, &match?(%{"fact" => "move"}, &1))

    # Keeper still finishes the errand while the player is gone
    arr_ref =
      push(channel, "command", %{"command" => "/go #{fixture}", "character" => keeper})

    assert_reply arr_ref, :ok, %{facts: arr_facts}, 5000
    assert Enum.any?(arr_facts, &match?(%{"fact" => "reached", "player_present" => false}, &1))

    # Player returns to the inn
    back_ref =
      push(channel, "command", %{"command" => "/go #{start_name}", "character" => player_id})

    assert_reply back_ref, :ok, %{facts: _}, 5000
    drain_llm()

    # Keeper's next line notes the player was gone
    talk_ref = push(channel, "say", %{"words" => "I am back."})
    assert_reply talk_ref, :ok, %{reply: _}, 5000
    assert_received {:llm, :character_voice, prompt}
    assert prompt =~ "guest was gone"
    assert keeper_chronicle_id(game_id) != nil
  end

  test "disabling the decision rule in test setup makes low-trust keeper always agree", %{
    socket: socket
  } do
    stub_hearth_requests()
    channel = join_inn(socket)
    game_id = channel.assigns.game_id
    keeper = Ids.keeper_id()
    :ok = TalesForge.Game.CharacterTalk.setup(game_id, keeper, %{trust: -0.6})

    # With the real rule enabled, low trust refuses
    {:ok, %{mind_step: real_step}} =
      TalesForge.Game.say_to_character(%{
        game_id: game_id,
        slug: keeper,
        words: "Could you stoke the fire?"
      })

    assert real_step.errand.outcome == :refuse

    # With the rule disabled in test setup only (no feature flag), she always agrees
    {:ok, %{mind_step: disabled_step}} =
      TalesForge.Game.say_to_character(
        %{game_id: game_id, slug: keeper, words: "Could you stoke the fire?"},
        errand_decider: fn _input -> {:agree, :willing} end
      )

    assert disabled_step.errand.outcome == :agree
  end

  describe "slash commands in say (#1365)" do
    test "valid slash command /drop 5 copper books coin drop, reduces purse, and replies with mood nil",
         %{socket: socket} do
      TalesForge.Game.Chronicle.TalkStub.put(lines: ["Five copper clatter to the floorboards."])
      channel = join_inn(socket)
      game_id = channel.assigns.game_id
      player_id = TalesForge.Game.Chronicle.Cast.player(game_id)
      before_rows = TalesForge.Game.Chronicle.load(game_id)
      before_copper = TalesForge.Game.Chronicle.Facts.purse(before_rows, player_id)
      place_id = TalesForge.Game.Chronicle.Facts.place(before_rows, player_id)

      ref = push(channel, "say", %{"words" => "/drop 5 copper"})

      assert_reply ref,
                   :ok,
                   %{reply: "Five copper clatter to the floorboards.", mood: nil},
                   5000

      after_rows = TalesForge.Game.Chronicle.load(game_id)
      assert TalesForge.Game.Chronicle.Facts.purse(after_rows, player_id) == before_copper - 5
      assert TalesForge.Game.Chronicle.Facts.purse(after_rows, place_id) == 5
      assert chronicle_facts(game_id, "said") == []
      refute_received {:llm, :character_voice, _}
    end

    test "unknown slash command /eat stew books no said or item change and matches Talk.player/3",
         %{socket: socket} do
      TalesForge.Game.Chronicle.TalkStub.put(lines: ["You have no way to do that here."])
      channel = join_inn(socket)
      game_id = channel.assigns.game_id
      player_id = TalesForge.Game.Chronicle.Cast.player(game_id)
      before_rows = TalesForge.Game.Chronicle.load(game_id)
      before_copper = TalesForge.Game.Chronicle.Facts.purse(before_rows, player_id)
      before_inventory = TalesForge.Game.Chronicle.Facts.inventory(before_rows, player_id)

      ref = push(channel, "say", %{"words" => "/eat stew"})
      assert_reply ref, :ok, %{reply: channel_reply, mood: nil}, 5000

      after_rows = TalesForge.Game.Chronicle.load(game_id)
      assert TalesForge.Game.Chronicle.Facts.purse(after_rows, player_id) == before_copper
      assert TalesForge.Game.Chronicle.Facts.inventory(after_rows, player_id) == before_inventory
      assert chronicle_facts(game_id, "said") == []
      refute_received {:llm, :character_voice, _}

      web_said = TalesForge.Game.Chronicle.Talk.player(game_id, player_id, "/eat stew")
      assert channel_reply == web_said.prose
    end

    test "leading spaces run /look cleanly and explicit /say routes to the keeper turn with mood",
         %{socket: socket} do
      TalesForge.Game.Chronicle.TalkStub.put(lines: ["The inn common room is warm and quiet."])
      channel = join_inn(socket)
      game_id = channel.assigns.game_id

      look_ref = push(channel, "say", %{"words" => "  /look"})

      assert_reply look_ref,
                   :ok,
                   %{reply: "The inn common room is warm and quiet.", mood: nil},
                   5000

      assert chronicle_facts(game_id, "said") == []
      refute_received {:llm, :character_voice, _}

      say_ref = push(channel, "say", %{"words" => "/say hello"})
      assert_reply say_ref, :ok, %{reply: reply, mood: _mood} = payload, 5000
      assert Map.has_key?(payload, :mood)
      assert reply =~ "Welcome to the inn."
      assert_received {:llm, :character_voice, _}
      assert [%{"words" => "hello"}] = chronicle_facts(game_id, "said")
    end

    test "/ask sends the keeper's topic to the keeper's character-voice turn with mood",
         %{socket: socket} do
      channel = join_inn(socket)
      game_id = channel.assigns.game_id
      keeper = keeper_chronicle_id(game_id)
      rows = TalesForge.Game.Chronicle.load(game_id)
      player_id = TalesForge.Game.Chronicle.Cast.player(game_id)
      keeper_name = TalesForge.Game.Chronicle.Names.shown(rows, player_id, keeper)
      [hook_id | _] = TalesForge.Game.Chronicle.Hooks.known(rows, keeper)
      hook = TalesForge.Game.Chronicle.Hooks.hook(rows, hook_id)
      topic = List.first(hook.names, hook.id)
      line = "/ask #{keeper_name} about #{topic}"
      drain_llm()

      ref = push(channel, "say", %{"words" => line})

      assert_reply ref, :ok, %{reply: reply, mood: _mood} = payload, 5000
      assert reply =~ "Welcome to the inn."
      assert Map.has_key?(payload, :mood)
      assert_received {:llm, :character_voice, prompt}
      assert prompt =~ topic
      assert prompt =~ hook.text
      assert chronicle_facts(game_id, "said") == []
      assert List.last(turns(game_id)).player_action =~ line
    end
  end
end
