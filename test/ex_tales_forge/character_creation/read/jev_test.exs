defmodule TalesForge.CharacterCreation.Read.JevTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.CharacterCreation.Read.Jev, as: ReadJev
  alias TalesForge.Game.WorldCanon
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  doctest ReadJev
  doctest TalesForge.AICalls.JevError

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    on_exit(fn -> Application.put_env(:jev, :endpoints, endpoints) end)
    %{canon: WorldCanon.load("tin_valley")}
  end

  defp with_key do
    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )
  end

  defp label(canon, id), do: :"c#{Enum.find_index(canon.origins, &(&1.id == id))}"

  test "an off-canon past (ex-smith) maps to the nearest origin and keeps the phrase, not the line",
       %{canon: canon} do
    with_key()
    laborer = label(canon, "laborer")

    Req.Test.stub(Jev.HTTP, fn conn ->
      {request, conn} = Jev.Test.request(conn)
      send(self(), {:questions, Map.keys(request["questions"])})
      Jev.Test.respond(conn, origin: laborer, confidence: %{origin: 0.9})
    end)

    line = "surly dwarven ex-smith, warhammer warrior"

    assert ReadJev.read(%{line: line, canon: canon, missing: ["origin"]}, []) == [
             {"origin", "laborer", "ex-smith"}
           ]

    assert_received {:questions, ["origin"]}
    assert Repo.get_by!(AICall, purpose: "creation_read").call_type == "jev"
  end

  test "an unsure answer or none writes nothing", %{canon: canon} do
    with_key()
    miner = label(canon, "miner")
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, origin: miner, confidence: %{origin: 0.4}))
    assert ReadJev.read(%{line: "hm", canon: canon, missing: ["origin"]}, []) == []

    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, origin: :none, confidence: %{origin: 0.99}))
    assert ReadJev.read(%{line: "hm", canon: canon, missing: ["origin"]}, []) == []
  end

  test "no key, nothing missing, or an error: no read, and the turn goes on", %{canon: canon} do
    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: nil]
    )

    Req.Test.stub(Jev.HTTP, fn _conn -> flunk("no Jev call without a key") end)
    assert ReadJev.read(%{line: "a miner", canon: canon, missing: ["origin"]}, []) == []

    with_key()
    assert ReadJev.read(%{line: "a miner", canon: canon, missing: []}, []) == []

    Req.Test.stub(Jev.HTTP, &Plug.Conn.send_resp(&1, 500, "boom"))
    assert ReadJev.read(%{line: "a miner", canon: canon, missing: ["origin"]}, []) == []
  end

  test "a failed read stores its status and the start of the body, never the key or a header",
       %{canon: canon} do
    key = "ts-live-SECRET-0123456789abcdef"

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: key, model: "jev-1.13.0"]
    )

    # A server that echoes the request's credentials back in its error body.
    Req.Test.stub(Jev.HTTP, fn conn ->
      [auth] = Plug.Conn.get_req_header(conn, "authorization")

      body =
        JSON.encode!(%{
          "detail" => "Cannot authenticate. Got Authorization: #{auth}",
          "key" => key,
          "pad" => String.duplicate("x", 400)
        })

      Plug.Conn.send_resp(conn, 401, body)
    end)

    assert ReadJev.read(%{line: "a miner", canon: canon, missing: ["origin"]}, []) == []

    row = Repo.get_by!(AICall, purpose: "creation_read")
    assert row.status == "error"
    assert %{"error" => "status 401: " <> _ = error} = row.meta
    assert String.length(error) <= 200

    stored = JSON.encode!(row.meta)
    refute stored =~ key
    refute stored =~ "SECRET"
    refute stored =~ ~r/bearer/i
    refute stored =~ ~r/authorization/i
  end

  test "a raise in the client reads nothing instead of crashing the turn", %{canon: canon} do
    with_key()
    Req.Test.stub(Jev.HTTP, fn _conn -> raise "jev client blew up" end)

    assert ReadJev.read(%{line: "an ex-smith", canon: canon, missing: ["origin"]}, []) == []
    assert Repo.get_by!(AICall, purpose: "creation_read").status == "error"
  end

  describe "words/2: the phrase kept beside the canon entry" do
    test "the past phrase for the origin, in its common forms" do
      for {line, phrase} <- [
            {"A surly dwarven ex-smith, warhammer warrior", "ex-smith"},
            {"she used to be a cooper in the hills", "used to be a cooper"},
            {"Former tanner, now a sellsword.", "Former tanner"},
            {"he worked as a ferryman", "worked as a ferryman"},
            {"once a shepherd", "once a shepherd"}
          ] do
        assert ReadJev.words("origin", line) == phrase, line
      end
    end

    test "no past phrase, or another kind: no words (the canon label shows alone)" do
      assert ReadJev.words("origin", "a big strong lad from the hills") == nil
      assert ReadJev.words("people", "a surly dwarven ex-smith") == nil
      assert ReadJev.words("class", "a surly dwarven ex-smith") == nil
    end
  end
end
