defmodule TalesForge.CharacterCreation.Read.JevTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.CharacterCreation.Read.Jev, as: ReadJev
  alias TalesForge.Game.WorldCanon
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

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

  test "an off-canon past (ex-smith) maps to the nearest origin and keeps the player's line",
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
             {"origin", "laborer", line}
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
end
