defmodule TalesForge.Characters.Creation.Read.JevTest do
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import ExUnit.CaptureLog

  alias TalesForge.AI.Jev.Breaker
  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.{Parts, Turn}
  alias TalesForge.Characters.Creation.Read.Jev, as: ReadJev
  alias TalesForge.Characters.Creation.Read.Jev.Writes
  alias TalesForge.Characters.Creation.Read.PastCue
  alias TalesForge.CreationGmStub
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall
  alias TalesForge.World.Adventures.Canon

  doctest ReadJev
  doctest Writes
  doctest PastCue
  doctest TalesForge.AI.Jev.Failure

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    on_exit(fn -> Application.put_env(:jev, :endpoints, endpoints) end)
    %{canon: Canon.load("tin_valley")}
  end

  defp with_key do
    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )
  end

  defp label(canon, id), do: :"c#{Enum.find_index(canon.origins, &(&1.id == id))}"

  defp people_label(canon, id), do: :"c#{Enum.find_index(canon.peoples, &(&1.id == id))}"

  test "a past that names no origin (ex-smith) is not mapped to the nearest one", %{canon: canon} do
    with_key()
    laborer = label(canon, "laborer")

    Req.Test.stub(Jev.HTTP, fn conn ->
      {request, conn} = Jev.Test.request(conn)
      send(self(), {:questions, Map.keys(request["questions"])})
      Jev.Test.respond(conn, origin: laborer, confidence: %{origin: 0.9})
    end)

    line = "surly dwarven ex-smith, warhammer warrior"

    assert ReadJev.read(%{line: line, canon: canon, missing: ["origin"]}, []) == []

    assert_received {:questions, ["origin"]}
    assert Repo.get_by!(AICall, purpose: "creation_read").call_type == "jev"
  end

  test "a past phrase that names the origin keeps the phrase, not the line", %{canon: canon} do
    with_key()
    miner = label(canon, "miner")
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, origin: miner, confidence: %{origin: 0.9}))

    line = "surly dwarven warrior, she used to be a miner in the hills"

    assert ReadJev.read(%{line: line, canon: canon, missing: ["origin"]}, []) == [
             {"origin", "miner", "used to be a miner"}
           ]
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

  test "a failed 422 that echoes the player's line stores and logs only status and type",
       %{canon: canon} do
    key = "ts-live-SECRET-0123456789abcdef"
    line = "I was a miner in the north camp, and I kept a secret note about the heirloom"

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: key, model: "jev-1.13.0"]
    )

    # A 422 can echo the player's line, and a bad server may echo the key too.
    Req.Test.stub(Jev.HTTP, fn conn ->
      [auth] = Plug.Conn.get_req_header(conn, "authorization")

      body =
        JSON.encode!(%{
          "detail" => "could not parse action: #{line}",
          "input" => line,
          "authorization" => auth,
          "key" => key
        })

      Plug.Conn.send_resp(conn, 422, body)
    end)

    log =
      capture_log(fn ->
        assert ReadJev.read(%{line: line, canon: canon, missing: ["origin"]}, []) == []
      end)

    row = Repo.get_by!(AICall, purpose: "creation_read")
    assert row.status == "error"
    assert row.meta == %{"error_type" => "http_error", "error" => "status 422"}

    stored = JSON.encode!(row.meta)
    refute stored =~ line
    refute stored =~ "heirloom"
    refute stored =~ "could not parse"
    refute stored =~ key
    refute stored =~ "SECRET"
    refute stored =~ ~r/bearer/i
    refute stored =~ ~r/authorization/i

    assert log =~ "error_type=http_error status=422"
    refute log =~ line
    refute log =~ "heirloom"
    refute log =~ "could not parse"
    refute log =~ key
    refute log =~ ~r/authorization|bearer/i
  end

  describe "a rejected key (401), a missing key, an open breaker" do
    setup do
      Application.put_env(:ex_tales_forge, :jev_breaker, true)
      Breaker.reset()

      on_exit(fn ->
        Application.put_env(:ex_tales_forge, :jev_breaker, false)
        Application.delete_env(:ex_tales_forge, :jev_breaker_cooldown_ms)
        Breaker.reset()
      end)
    end

    test "401 is a setup fault: error log with type and status only, status-only meta, breaker opens",
         %{canon: canon} do
      key = "ts-live-SECRET-0123456789abcdef"

      Application.put_env(:jev, :endpoints,
        intent: [base_url: "https://api.typesafe.ai", api_key: key, model: "jev-1.13.0"]
      )

      test_pid = self()

      Req.Test.stub(Jev.HTTP, fn conn ->
        send(test_pid, :jev_called)
        Plug.Conn.send_resp(conn, 401, ~s({"detail":"bad key #{key}"}))
      end)

      ask = %{line: "a miner", canon: canon, missing: ["origin"]}

      log = capture_log(fn -> assert ReadJev.read(ask, []) == [] end)

      assert log =~ "[error]"
      assert log =~ "error_type=auth status=401"
      refute log =~ key
      refute log =~ "bad key"

      row = Repo.get_by!(AICall, purpose: "creation_read")
      assert row.meta == %{"error_type" => "auth", "error" => "status 401"}
      refute JSON.encode!(row.meta) =~ key
      assert Breaker.open?()

      # The circuit is open: no second call, no second row, the turn goes on.
      assert_received :jev_called
      Req.Test.stub(Jev.HTTP, fn _conn -> flunk("Jev called with the circuit open") end)
      assert ReadJev.read(ask, []) == []
      assert Repo.aggregate(from(c in AICall, where: c.purpose == "creation_read"), :count) == 1

      # After the cooldown the next call goes through again.
      Application.put_env(:ex_tales_forge, :jev_breaker_cooldown_ms, 10)
      Process.sleep(30)
      refute Breaker.open?()
    end

    test "a missing key is an error once, then the breaker keeps it down to info", %{canon: canon} do
      Application.put_env(:jev, :endpoints,
        intent: [base_url: "https://api.typesafe.ai", api_key: nil]
      )

      Req.Test.stub(Jev.HTTP, fn _conn -> flunk("no Jev call without a key") end)
      ask = %{line: "a miner", canon: canon, missing: ["origin"]}

      first = capture_log(fn -> assert ReadJev.read(ask, []) == [] end)
      assert first =~ "[error]"
      assert first =~ "error_type=no_key"

      second = capture_log(fn -> assert ReadJev.read(ask, []) == [] end)
      refute second =~ "[error]"
    end
  end

  test "a raise in the client reads nothing instead of crashing the turn", %{canon: canon} do
    with_key()
    Req.Test.stub(Jev.HTTP, fn _conn -> raise "jev client blew up" end)

    assert ReadJev.read(%{line: "an ex-smith", canon: canon, missing: ["origin"]}, []) == []
    assert Repo.get_by!(AICall, purpose: "creation_read").status == "error"
  end

  describe "the phrase kept beside the canon entry" do
    test "the past phrase for the origin, in each of the shared cues", %{canon: canon} do
      with_key()
      miner = label(canon, "miner")
      Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, origin: miner, confidence: %{origin: 0.9}))

      for {line, phrase} <- [
            {"A surly dwarven ex-miner, warhammer warrior", "ex-miner"},
            {"she used to be a miner in the hills", "used to be a miner"},
            {"Former miner, now a sellsword.", "Former miner"},
            {"he worked as a miner", "worked as a miner"},
            {"once a miner", "once a miner"}
          ] do
        assert ReadJev.read(%{line: line, canon: canon, missing: ["origin"]}, []) ==
                 [{"origin", "miner", phrase}],
               line
      end
    end

    test "Aliases and Jev read the same cues: one list" do
      for cue <- [
            "ex-",
            "former ",
            "retired ",
            "once a ",
            "used to be a ",
            "past as a ",
            "worked as a "
          ] do
        assert {:ok, 0} == PastCue.start_in(cue), cue
        assert PastCue.starts?(cue <> "miner"), cue
      end
    end
  end

  @fredrik "i want a play a young thief a fast talking young man from a large city on the run from the Grey Consortium"

  test "an inferred people or origin the line did not name is not written as the player's words",
       %{canon: canon} do
    with_key()
    human = people_label(canon, "human")
    thief = label(canon, "thief")

    Req.Test.stub(Jev.HTTP, fn conn ->
      Jev.Test.respond(conn,
        people: human,
        origin: thief,
        confidence: %{people: 0.9, origin: 0.9}
      )
    end)

    assert ReadJev.read(%{line: @fredrik, canon: canon, missing: ["people", "origin"]}, []) == []

    CreationGmStub.install([CreationGmStub.say("Anything else?")])
    {:ok, draft} = Turn.said(CC.new("tin_valley"), @fredrik)
    draft = Turn.answer(draft, adapter: CreationGmStub)

    assert Parts.value(draft.parts, "class") == "thief"
    assert draft.parts["class"].set_by == :player
    assert Parts.value(draft.parts, "people") == nil
    assert Parts.value(draft.parts, "origin") == nil
  end

  test "a line that names the people writes them as the player's own words" do
    {:ok, draft} = Turn.said(CC.new("tin_valley"), "I'm an elf")
    assert %{value: "elf", set_by: :player, words: "elf"} = draft.parts["people"]
  end

  test "a past cue that names no origin stays blank and is never mapped to Thief", %{canon: canon} do
    with_key()
    thief = label(canon, "thief")
    laborer = label(canon, "laborer")
    cue = "from a large city, on the run from the Grey Consortium"

    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, origin: thief, confidence: %{origin: 0.9}))
    assert ReadJev.read(%{line: cue, canon: canon, missing: ["origin"]}, []) == []

    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, origin: laborer, confidence: %{origin: 0.9}))
    assert ReadJev.read(%{line: cue, canon: canon, missing: ["origin"]}, []) == []

    {:ok, draft} = Turn.said(CC.new("tin_valley"), @fredrik)
    assert Parts.value(draft.parts, "origin") == nil
    assert Parts.value(draft.parts, "class") == "thief"
  end
end
