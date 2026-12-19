defmodule TalesForge.Game.Chronicle.GridPositions do
  @moduledoc """
  The stored grid positions of a session's characters for grid walks and
  landings (#1059), in the session's `world_state["positions"]`.
  """

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.World

  @doc """
  The session's world_state (with `actor`'s position settled on `here` when
  `here` has a grid) and the key `actor` uses in `world_state["positions"]`.
  """
  @spec world_for(Ecto.UUID.t(), String.t(), String.t() | nil) :: {map(), String.t()} | nil
  def world_for(session_id, actor, here) do
    case Repo.get(GameSession, session_id) do
      nil ->
        nil

      session ->
        session = Characters.put_sheets(session)
        world = session.world_state || %{}
        key = position_key(session_id, world, actor)
        {settle_one(world, key, here), key}
    end
  end

  @doc "Persists `pos` for `actor` in the session's `world_state[\"positions\"]`."
  @spec save_position(Ecto.UUID.t(), String.t(), struct()) :: :ok
  def save_position(session_id, actor, pos), do: save_walk(session_id, actor, {pos, 0})

  @doc "Persists `pos` for `actor` and advances the clock by `ticks`."
  @spec save_walk(Ecto.UUID.t(), String.t(), {struct(), non_neg_integer()}) :: :ok
  def save_walk(session_id, actor, {pos, ticks}) do
    session = Repo.get!(GameSession, session_id) |> Characters.put_sheets()
    world = session.world_state || %{}
    key = position_key(session_id, world, actor)
    updated = world |> World.put_position(key, pos) |> advance_if_positive(ticks)
    session |> GameSession.changeset(%{world_state: updated}) |> Repo.update!()
    :ok
  end

  defp advance_if_positive(world, ticks) when ticks > 0, do: World.advance_clock(world, ticks)
  defp advance_if_positive(world, _ticks), do: world

  @doc """
  The world with each placed character settled on its place's grid. The
  character `move["who"]` lands on the child door when it left a child for
  its parent (`TalesForge.World.land_position/3`).
  """
  @spec land_all(map(), {map(), Ecto.UUID.t(), String.t() | nil}, map()) :: map()
  def land_all(world, {grids, session_id, player}, move) do
    pc = get_in(world, ["character", "id"])

    placed =
      for c <- Repo.all(from c in GameCharacter, where: c.game_session_id == ^session_id),
          is_binary(c.location_id) do
        {c.id, if(c.id == player, do: pc || c.id, else: c.slug || c.id), c.location_id}
      end

    Enum.reduce(placed, world, &land_one(&2, {grids, move}, &1))
  end

  defp settle_one(world, key, here) when is_binary(here) do
    case Map.get(world, "adventure_id") do
      adv when is_binary(adv) -> World.settle_position(world, World.grids(adv), {key, here})
      _none -> world
    end
  end

  defp settle_one(world, _key, _here), do: world

  defp position_key(session_id, world, actor) do
    if actor == player(session_id) do
      get_in(world, ["character", "id"]) || actor
    else
      case Ecto.UUID.cast(actor) do
        {:ok, _uuid} ->
          Repo.one(
            from c in GameCharacter,
              where: c.game_session_id == ^session_id and c.id == ^actor,
              select: c.slug
          ) || actor

        :error ->
          actor
      end
    end
  end

  defp player(session_id) do
    Repo.one(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id and c.controller in ~w(player bot),
        order_by: [asc: c.slug],
        limit: 1,
        select: c.id
    )
  end

  defp land_one(world, {grids, move}, {cid, key, loc}) do
    if cid == move["who"] do
      World.land_position(world, grids, {key, move["from"], loc})
    else
      World.settle_position(world, grids, {key, loc})
    end
  end
end
