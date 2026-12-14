defmodule TalesForgeWeb.GameDebugControllerTest do
  use TalesForgeWeb.ConnCase, async: false

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @token "right-debug-token"
  @secrets ["fredrik@whyse.se", "reviewer:secret-owner", "x-player-480345779", "sk-secret-token"]
  @tables [GameSession, Turn, AICall, GameCharacter, SessionEvent, Oban.Job]
  # Modules that spend money or record an AI call. None may run in a read.
  @forbidden [
    TalesForge.AI.Calls,
    TalesForge.AI.Calls.Steps,
    TalesForge.AI.LLM,
    TalesForge.AI.Jev.Intent,
    TalesForge.Game.Sessions
  ]

  setup do
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :debug_api) end)
    :ok
  end

  defp put_token(token), do: Application.put_env(:ex_tales_forge, :debug_api, token: token)

  defp api(path, header \\ "Bearer " <> @token) do
    build_conn()
    |> then(&if(header, do: put_req_header(&1, "authorization", header), else: &1))
    |> get(path)
  end

  # A session whose player character is "Gorim Stonehand", with five turns and
  # private fields set, so the tests can prove they never come out.
  defp game(turns \\ 5) do
    {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})

    session
    |> GameSession.changeset(%{owner: "reviewer:secret-owner"})
    |> Repo.update!()

    Repo.get_by!(GameCharacter, game_session_id: session.id, controller: "player")
    |> Ecto.Changeset.change(name: "Gorim Stonehand", owner_player_id: "x-player-480345779")
    |> Repo.update!()

    for n <- 1..turns//1 do
      %Turn{}
      |> Turn.changeset(%{
        game_session_id: session.id,
        turn_number: n,
        player_action: "I order stew #{n}",
        narrative: "Brenna serves stew #{n}.",
        founder: "fredrik@whyse.se"
      })
      |> Repo.insert!()
    end

    session
  end

  defp intent_call(session, turn_number, meta, started_at) do
    %AICall{}
    |> AICall.changeset(%{
      game_session_id: session.id,
      turn_number: turn_number,
      purpose: "turn.intent",
      model: "elixir",
      status: "ok",
      latency_ms: 3,
      call_type: "function",
      started_at: started_at,
      meta: meta
    })
    |> Repo.insert!()
  end

  describe "token" do
    test "404 while TALES_FORGE_DEBUG_TOKEN is unset or blank, even with a bearer token" do
      session = game()

      paths = [
        ~p"/internal/debug/sessions?character=gorim",
        ~p"/internal/debug/sessions/#{session.id}"
      ]

      for path <- paths do
        assert api(path, nil).status == 404
        assert api(path, "Bearer anything").status == 404
      end

      put_token("  ")
      for path <- paths, do: assert(api(path, "Bearer  ").status == 404)
    end

    test "401 without a token or with a wrong or malformed one" do
      put_token(@token)
      session = game()

      for path <- [
            ~p"/internal/debug/sessions?character=gorim",
            ~p"/internal/debug/sessions/#{session.id}"
          ],
          header <- [nil, "Bearer wrong", "Bearer #{@token}-and-more", @token, "Basic #{@token}"] do
        conn = api(path, header)
        assert conn.status == 401
        assert get_resp_header(conn, "www-authenticate") == ["Bearer"]
        refute conn.resp_body =~ "Gorim"
      end
    end

    test "the debug token is its own secret: the shared peer and product tokens are refused" do
      put_token(@token)
      Application.put_env(:ex_tales_forge, :costs_peer, token: "peer-token")
      Application.put_env(:ex_tales_forge, :product_api, token: "product-token")

      on_exit(fn ->
        Application.delete_env(:ex_tales_forge, :costs_peer)
        Application.delete_env(:ex_tales_forge, :product_api)
      end)

      for token <- ["peer-token", "product-token"] do
        assert api(~p"/internal/debug/sessions?character=gorim", "Bearer #{token}").status == 401
      end
    end
  end

  describe "GET /internal/debug/sessions" do
    setup do
      put_token(@token)
      %{session: game()}
    end

    test "finds a game by a case-insensitive part of the character name", %{session: session} do
      for text <- ["gorim", "STONEhand", " rim Stone "] do
        body = json_response(api(~p"/internal/debug/sessions?character=#{text}"), 200)

        assert %{
                 "id" => id,
                 "character_name" => "Gorim Stonehand",
                 "adventure_id" => "tin_valley",
                 "turn_count" => 5,
                 "last_activity_at" => at
               } = Enum.find(body["sessions"], &(&1["id"] == session.id))

        assert id == session.id
        assert {:ok, _, _} = DateTime.from_iso8601(at)
      end
    end

    test "the name is a plain text: % and _ are not wildcards" do
      for text <- ["%", "g_rim", "go%e", "\\"] do
        assert json_response(api(~p"/internal/debug/sessions?character=#{text}"), 200)["sessions"] ==
                 []
      end
    end

    test "400 without a character" do
      for path <- [~p"/internal/debug/sessions", ~p"/internal/debug/sessions?character=%20"] do
        assert %{"error" => _} = json_response(api(path), 400)
      end
    end

    test "the limit is enforced: default 20, max 50, minimum 1" do
      for _ <- 1..55, do: game(0)

      count = fn query ->
        body = json_response(api("/internal/debug/sessions?character=gorim" <> query), 200)
        {body["limit"], length(body["sessions"])}
      end

      assert count.("") == {20, 20}
      assert count.("&limit=3") == {3, 3}
      assert count.("&limit=500") == {50, 50}
      assert count.("&limit=0") == {20, 20}
      assert count.("&limit=abc") == {20, 20}
    end
  end

  describe "GET /internal/debug/sessions/:id" do
    setup do
      put_token(@token)
      session = game()
      now = DateTime.utc_now()

      intent_call(
        session,
        3,
        %{
          "action" => "speak",
          "top2" => [["speak", 0.6], ["buy", 0.3]],
          "band" => "act",
          "secret" => "sk-secret-token"
        },
        DateTime.add(now, -10)
      )

      # The newest row of a turn wins.
      intent_call(
        session,
        3,
        %{"action" => "buy", "top2" => [["buy", 0.8], ["speak", 0.1]], "band" => "act"},
        now
      )

      %{session: session}
    end

    test "gives the summary, the turns with their intent, and the allow-listed state", %{
      session: session
    } do
      body = json_response(api(~p"/internal/debug/sessions/#{session.id}"), 200)

      assert %{"id" => id, "character_name" => "Gorim Stonehand", "turn_count" => 5} = body
      assert id == session.id
      assert body["turns_limit"] == 25
      assert body["inventory_snapshots"]["present"] == false
      assert body["inventory_snapshots"]["note"] =~ "not stored per turn"
      assert Map.keys(body["world_state"]) |> Enum.sort() == ["npc_memory", "open_offer"]

      assert Enum.map(body["turns"], & &1["turn_number"]) == [1, 2, 3, 4, 5]

      assert %{
               "player_action" => "I order stew 3",
               "narrative" => "Brenna serves stew 3.",
               "inserted_at" => _,
               "intent" => %{
                 "action" => "buy",
                 "top2" => [["buy", 0.8], ["speak", 0.1]],
                 "band" => "act"
               }
             } = Enum.at(body["turns"], 2)

      assert Enum.at(body["turns"], 0)["intent"] == nil

      player = Enum.find(body["characters"], &(&1["controller"] == "player"))
      assert Map.keys(player) |> Enum.sort() == ~w(coins controller inventory name slug)
      assert player["name"] == "Gorim Stonehand"
      assert Enum.any?(body["characters"], &(&1["controller"] == "gm"))

      # The goods come from the fact ledger (#920).
      for c <- body["characters"], item <- c["inventory"] do
        assert Map.keys(item) -- ~w(copper_value id name quantity) == []
      end
    end

    test "the output has no email, token, owner or founder", %{session: session} do
      body = api(~p"/internal/debug/sessions/#{session.id}").resp_body
      listing = api(~p"/internal/debug/sessions?character=gorim").resp_body

      for text <- [body, listing], secret <- @secrets, do: refute(text =~ secret)
      for text <- [body, listing], key <- ~w(founder owner email token), do: refute(text =~ key)
    end

    test "the limit is enforced: the newest N turns, default 25, max 100", %{session: session} do
      turns = fn query ->
        path = ~p"/internal/debug/sessions/#{session.id}" <> query
        body = json_response(api(path), 200)
        {body["turns_limit"], Enum.map(body["turns"], & &1["turn_number"])}
      end

      assert turns.("?limit=2") == {2, [4, 5]}
      assert turns.("?limit=1") == {1, [5]}
      assert turns.("?limit=0") == {25, [1, 2, 3, 4, 5]}
      assert turns.("?limit=100000") == {100, [1, 2, 3, 4, 5]}
      assert turns.("") == {25, [1, 2, 3, 4, 5]}
    end

    test "404 for an unknown or malformed id" do
      for id <- [Ecto.UUID.generate(), "not-a-uuid"] do
        assert %{"error" => _} = json_response(api(~p"/internal/debug/sessions/#{id}"), 404)
      end
    end
  end

  describe "read only" do
    setup do
      put_token(@token)
      %{session: game()}
    end

    test "no table changes, only SELECT queries, and no LLM or AI call code runs", %{
      session: session
    } do
      counts = fn -> Enum.map(@tables, &Repo.aggregate(&1, :count)) end
      before = counts.()

      handler = "game-debug-#{System.unique_integer()}"
      test_pid = self()

      :telemetry.attach(
        handler,
        [:tales_forge, :repo, :query],
        fn _event, _measure, meta, _config -> send(test_pid, {:query, meta.query}) end,
        nil
      )

      on_exit(fn -> :telemetry.detach(handler) end)
      Enum.each(@forbidden, &Code.ensure_loaded!/1)
      for mod <- @forbidden, do: :erlang.trace_pattern({mod, :_, :_}, true, [:local])
      :erlang.trace(self(), true, [:call])

      assert api(~p"/internal/debug/sessions?character=gorim").status == 200
      assert api(~p"/internal/debug/sessions/#{session.id}").status == 200
      assert api(~p"/internal/debug/sessions/#{session.id}", "Bearer wrong").status == 401

      :erlang.trace(self(), false, [:call])
      for mod <- @forbidden, do: :erlang.trace_pattern({mod, :_, :_}, false, [:local])

      assert counts.() == before

      sqls = queries()
      assert sqls != []

      for sql <- sqls do
        assert sql =~ ~r/^\s*SELECT\b/i, "not a SELECT: #{sql}"
      end

      assert [] = traces()
    end
  end

  defp queries(acc \\ []) do
    receive do
      {:query, sql} -> queries([sql | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp traces(acc \\ []) do
    receive do
      {:trace, _pid, :call, mfa} -> traces([mfa | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end
end
