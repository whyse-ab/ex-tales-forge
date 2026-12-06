defmodule TalesForge.GameDebug do
  @moduledoc """
  Read-only view of played games for the bots' diagnosis
  (`GET /internal/debug/sessions`, `TalesForgeWeb.GameDebugController`).

  Every function reads with `Repo` and the schemas. Nothing here writes, calls
  an LLM or records an `ai_calls` row. Each map holds only the fields named
  below, so an email, token, owner key, founder, prompt or raw response cannot
  reach the output.

  - `find/2`: games whose player character name contains a text.
  - `show/2`: one game's newest turns, the intent result of each turn (the
    `turn.intent` row's `meta`: `action`, `top2`, `band`), `world_state`
    `open_offer` and `npc_memory`, and the characters' coins and inventory now.

  The app stores no coins or inventory per turn, so `show/2` gives the state
  now and says so in `inventory_snapshots`.
  """

  import Ecto.Query

  alias TalesForge.Repo
  alias TalesForge.Schemas.{AICall, GameCharacter, GameSession, Turn}

  @find_default 20
  @find_max 50
  @turns_default 25
  @turns_max 100
  @world_keys ~w(open_offer npc_memory)
  @snapshot_note "Coins and inventory are not stored per turn. The characters show the state now."

  @doc """
  The bearer token of `GET /internal/debug/*` (the secret
  `TALES_FORGE_DEBUG_TOKEN`, config `:debug_api`), or nil when unset or blank
  (then the routes answer 404).
  """
  @spec token() :: String.t() | nil
  def token do
    case Application.get_env(:ex_tales_forge, :debug_api, [])[:token] do
      token when is_binary(token) ->
        if String.trim(token) == "", do: nil, else: String.trim(token)

      _ ->
        nil
    end
  end

  @doc """
  Games whose player character name contains `text` (case-insensitive), newest
  activity first. `limit` is clamped to 1..#{@find_max} (default #{@find_default}).
  """
  @spec find(String.t(), term()) :: map()
  def find(text, limit) when is_binary(text) do
    limit = clamp(limit, @find_default, @find_max)
    pattern = "%" <> escape_like(String.trim(text)) <> "%"

    sessions =
      summaries()
      |> where([_s, c], ilike(c.name, ^pattern))
      |> order_by([s, _c, t], desc: fragment("GREATEST(?, MAX(?))", s.updated_at, t.inserted_at))
      |> limit(^limit)
      |> Repo.all()
      |> Enum.map(&session_json/1)

    %{"limit" => limit, "sessions" => sessions}
  end

  @doc """
  One game: its summary, `inventory_snapshots`, the open offer and NPC memory,
  the characters and the newest `limit` turns (clamped to 1..#{@turns_max},
  default #{@turns_default}), oldest first. `:error` for an unknown or malformed id.
  """
  @spec show(String.t(), term()) :: {:ok, map()} | :error
  def show(id, limit) when is_binary(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %{} = summary <- Repo.one(where(summaries(), [s], s.id == ^uuid)),
         %GameSession{world_state: world} <- Repo.get(GameSession, uuid) do
      limit = clamp(limit, @turns_default, @turns_max)

      {:ok,
       summary
       |> session_json()
       |> Map.merge(%{
         "inventory_snapshots" => %{"present" => false, "note" => @snapshot_note},
         "world_state" => Map.new(@world_keys, &{&1, Map.get(world, &1)}),
         "characters" => characters(uuid),
         "turns_limit" => limit,
         "turns" => turns(uuid, limit)
       })}
    else
      _ -> :error
    end
  end

  # One row per game with a player character: the character's name, the
  # adventure, the turn count and the last activity (the later of the session's
  # update and its last turn).
  defp summaries do
    from s in GameSession,
      join: c in GameCharacter,
      on: c.game_session_id == s.id and c.controller == "player",
      left_join: t in Turn,
      on: t.game_session_id == s.id,
      group_by: [s.id, c.id],
      select: %{
        id: s.id,
        character_name: c.name,
        adventure_id: fragment("?->>'adventure_id'", s.world_state),
        turn_count: count(t.id),
        last_activity_at:
          type(fragment("GREATEST(?, MAX(?))", s.updated_at, t.inserted_at), :utc_datetime)
      }
  end

  defp session_json(row) do
    %{
      "id" => row.id,
      "character_name" => row.character_name,
      "adventure_id" => row.adventure_id,
      "turn_count" => row.turn_count,
      "last_activity_at" => row.last_activity_at
    }
  end

  defp characters(session_id) do
    GameCharacter
    |> where([c], c.game_session_id == ^session_id)
    |> order_by([c], asc: c.controller, asc: c.slug)
    |> Repo.all()
    |> Enum.map(fn c ->
      %{
        "slug" => c.slug,
        "name" => c.name,
        "controller" => c.controller,
        "coins" => c.coins,
        "inventory" => Enum.map(c.inventory, &item/1)
      }
    end)
  end

  defp item(i) do
    %{
      "id" => i.id,
      "name" => i.name,
      "quantity" => i.quantity,
      "copper_value" => i.copper_value,
      "price_copper" => i.price_copper,
      "equipped" => i.equipped
    }
  end

  defp turns(session_id, limit) do
    rows =
      Turn
      |> where([t], t.game_session_id == ^session_id)
      |> order_by([t], desc: t.turn_number)
      |> limit(^limit)
      |> select([t], map(t, [:turn_number, :player_action, :narrative, :inserted_at]))
      |> Repo.all()

    intents = intents(session_id, Enum.map(rows, & &1.turn_number))

    rows
    |> Enum.reverse()
    |> Enum.map(fn row ->
      %{
        "turn_number" => row.turn_number,
        "player_action" => row.player_action,
        "narrative" => row.narrative,
        "inserted_at" => row.inserted_at,
        "intent" => Map.get(intents, row.turn_number)
      }
    end)
  end

  # The newest `turn.intent` row of each turn, cut to action, top2 and band.
  defp intents(session_id, turn_numbers) do
    AICall
    |> where(
      [c],
      c.game_session_id == ^session_id and c.purpose == "turn.intent" and
        c.turn_number in ^turn_numbers
    )
    |> order_by([c], asc: c.inserted_at, asc: c.started_at)
    |> select([c], {c.turn_number, c.meta})
    |> Repo.all()
    |> Map.new(fn {number, meta} -> {number, intent(meta || %{})} end)
  end

  defp intent(meta), do: Map.new(~w(action top2 band), &{&1, Map.get(meta, &1)})

  defp clamp(value, default, max) do
    case parse_int(value) do
      n when is_integer(n) and n >= 1 -> min(n, max)
      _ -> default
    end
  end

  defp parse_int(n) when is_integer(n), do: n

  defp parse_int(text) when is_binary(text) do
    case Integer.parse(text) do
      {n, ""} -> n
      _ -> nil
    end
  end

  defp parse_int(_), do: nil

  defp escape_like(text), do: String.replace(text, ~r/[\\%_]/, "\\\\\\0")
end
