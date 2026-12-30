defmodule TalesForge.Game.Inn do
  @moduledoc """
  Finds or creates the owner's game in the configured inn adventure at the start place, and counts recent turns.
  """
  import Ecto.Query

  alias TalesForge.Game.Inn.Command
  alias TalesForge.Game.Schemas.{GameSession, Turn}
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.World

  @spec open(String.t()) :: {:ok, map()} | {:error, term()}
  def open(owner) when is_binary(owner) do
    id = Application.get_env(:ex_tales_forge, __MODULE__, [])[:adventure_id]

    case Enum.find(World.adventures(), &(&1.id == id)) do
      nil -> {:error, :unavailable}
      entry -> open_adventure(owner, entry.id)
    end
  end

  defp open_adventure(owner, id) do
    adventure = World.pack(id, World.new_session_features())
    adventure_id = adventure.adventure_id
    start = adventure.starting_location_id

    query =
      from s in GameSession,
        where: s.owner == ^owner and s.status == "active",
        where: fragment("?->>'adventure_id'", s.world_state) == ^adventure_id,
        where: fragment("?->>'location_id'", s.world_state) == ^start,
        order_by: [desc: s.updated_at, desc: s.inserted_at, desc: s.id],
        limit: 1

    session =
      case Repo.one(query) do
        nil -> Sessions.create_session(%{adventure_id: adventure_id, owner: owner})
        found -> {:ok, found}
      end

    with {:ok, game} <- session do
      {:ok, %{game_id: game.id, slug: adventure.locations[start]["keeper"]}}
    end
  end

  @spec recent_turns(String.t()) :: non_neg_integer()
  def recent_turns(owner) do
    since = DateTime.add(DateTime.utc_now(), -3600, :second)

    Repo.aggregate(
      from(t in Turn,
        join: s in GameSession,
        on: s.id == t.game_session_id,
        where: s.owner == ^owner and t.inserted_at >= ^since
      ),
      :count
    )
  end

  @spec command(Command.input()) :: {:ok, Command.result()} | {:error, String.t()}
  defdelegate command(input), to: Command, as: :run
end
