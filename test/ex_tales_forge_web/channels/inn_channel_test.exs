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
end
