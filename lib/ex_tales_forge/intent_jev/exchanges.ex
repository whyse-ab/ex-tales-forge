defmodule TalesForge.IntentJev.Exchanges do
  @moduledoc """
  The exchanges of a live session for `TalesForge.Game.JevWindow`: its last
  turns (the player's line and the GM narration) and its latest scene (an
  opening or arrival, with no player line), oldest first.
  """

  import Ecto.Query

  alias TalesForge.Repo
  alias TalesForge.Schemas.{Scene, Turn}

  @doc "The last `n` exchanges of the session, oldest first; none for n = 0 or no session."
  @spec load(String.t() | nil, non_neg_integer()) :: [TalesForge.Game.JevWindow.exchange()]
  def load(nil, _n), do: []
  def load(_session_id, 0), do: []

  def load(session_id, n) do
    turns =
      Repo.all(
        from t in Turn,
          where: t.game_session_id == ^session_id,
          order_by: [desc: t.turn_number],
          limit: ^n,
          select: {t.inserted_at, %{"player" => t.player_action, "reply" => t.narrative}}
      )

    scenes =
      Repo.all(
        from s in Scene,
          where: s.game_session_id == ^session_id,
          order_by: [desc: s.inserted_at],
          limit: 1,
          select: {s.inserted_at, %{"player" => nil, "reply" => s.narrative}}
      )

    # Times have a one-second grain: the sort is stable, so a scene comes
    # before the turns of its second, and turns keep their order.
    (scenes ++ Enum.reverse(turns))
    |> Enum.sort_by(&elem(&1, 0), DateTime)
    |> Enum.map(&elem(&1, 1))
    |> Enum.take(-n)
  end
end
