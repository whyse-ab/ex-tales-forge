defmodule TalesForge.AI.Jev.ExchangesTest do
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.AI.Jev.Exchanges
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.Turn
  alias TalesForge.World.Schemas.Scene

  defp turn(session, n) do
    %Turn{}
    |> Turn.changeset(%{
      game_session_id: session.id,
      turn_number: n,
      player_action: "line #{n}",
      narrative: "reply #{n}"
    })
    |> Repo.insert!()
  end

  defp opening(session),
    do: Repo.one!(from s in Scene, where: s.game_session_id == ^session.id, select: s.narrative)

  setup do
    {:ok, session} = GameSessions.create_session(%{name: "Gorim", adventure_id: "tin_valley"})
    for n <- 1..3, do: turn(session, n)
    {:ok, session: session}
  end

  test "the last exchange is the last turn; more reach back to the opening scene", %{session: s} do
    assert Exchanges.load(s.id, 0) == []
    assert Exchanges.load(s.id, 1) == [%{"player" => "line 3", "reply" => "reply 3"}]

    assert Exchanges.load(s.id, 5) == [
             %{"player" => nil, "reply" => opening(s)},
             %{"player" => "line 1", "reply" => "reply 1"},
             %{"player" => "line 2", "reply" => "reply 2"},
             %{"player" => "line 3", "reply" => "reply 3"}
           ]
  end

  test "a session with no turns has its opening scene as the exchange" do
    {:ok, s} = GameSessions.create_session(%{name: "New", adventure_id: "tin_valley"})
    assert Exchanges.load(s.id, 1) == [%{"player" => nil, "reply" => opening(s)}]
  end
end
