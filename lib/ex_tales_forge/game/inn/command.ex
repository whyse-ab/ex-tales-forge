defmodule TalesForge.Game.Inn.Command do
  @moduledoc """
  Validates and runs MudSpeak /go commands sent over TalesForgeWeb.InnChannel (#1356).
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Append
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Errand
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

  @type input :: %{
          required(:game_id) => Ecto.UUID.t(),
          required(:command) => String.t(),
          optional(:character) => String.t() | nil
        }

  @type result :: %{
          command: String.t(),
          character: String.t(),
          reply: String.t(),
          facts: [map()]
        }

  @spec run(input()) :: {:ok, result()} | {:error, String.t()}
  def run(%{game_id: game_id, command: line} = input) when is_binary(line) do
    line = String.trim(line)

    if line == "" or String.length(line) > 500 do
      {:error, "invalid_command"}
    else
      execute(game_id, line, Map.get(input, :character))
    end
  end

  def run(_input), do: {:error, "invalid_command"}

  defp execute(game_id, line, character_ref) do
    rows = Chronicle.load(game_id)
    player_id = Cast.player(game_id)

    case resolve_character(game_id, player_id, character_ref) do
      {:player, key} ->
        run_player(%{game_id: game_id, rows: rows, player_id: player_id, key: key, line: line})

      {:other, who, slug} ->
        run_errand_arrival(%{
          game_id: game_id,
          rows: rows,
          player_id: player_id,
          who: who,
          slug: slug,
          line: line,
          inn_place: start_place(game_id)
        })

      :error ->
        {:error, "unknown_character"}
    end
  end

  defp run_player(%{game_id: game_id, rows: rows, player_id: player_id, key: key, line: line}) do
    with {:ok, %Command{verb: :go} = cmd} <- parse_go(rows, player_id, line),
         {{:ok, reply}, new_rows} <- Chronicle.run(game_id, {:resolve, cmd}) do
      {:ok, %{command: line, character: key, reply: reply, facts: payloads(new_rows)}}
    else
      {{:refused, reason}, _rows} -> {:error, reason}
      {:error, reason} -> {:error, reason}
    end
  end

  defp run_errand_arrival(ctx) do
    with {:ok, cmd, errand} <- validate_errand(ctx),
         {{:ok, reply}, new_rows} <- Chronicle.run(ctx.game_id, {:resolve, cmd}) do
      finish_arrival(ctx, errand, {reply, new_rows})
    else
      {{:refused, reason}, _rows} -> {:error, reason}
      {:error, reason} -> {:error, reason}
    end
  end

  defp validate_errand(%{rows: rows, who: who, line: line} = ctx) do
    with {:ok, %Command{verb: :go} = cmd} <- parse_go(rows, who, line),
         :ok <- require_in_inn(ctx),
         {:ok, errand} <- require_open_errand(ctx, cmd.where) do
      {:ok, cmd, errand}
    end
  end

  defp finish_arrival(ctx, errand, {reply, new_rows}) do
    reached = book_reached(ctx, new_rows, errand["fixture"])

    {:ok,
     %{
       command: ctx.line,
       character: ctx.slug,
       reply: reply,
       facts: payloads(new_rows) ++ [reached]
     }}
  end

  defp payloads(rows), do: Enum.map(rows, & &1.payload)

  defp parse_go(rows, actor, line) do
    case Commands.parse({rows, actor}, line) do
      {:ok, %Command{verb: :go} = cmd} -> {:ok, cmd}
      {:ok, %Command{}} -> {:error, "unsupported_command"}
      {:clarify, _reason} -> {:error, "invalid_command"}
      :error -> {:error, "unsupported_command"}
    end
  end

  defp require_in_inn(%{rows: rows, who: who, inn_place: inn_place}) do
    if is_binary(inn_place) and Facts.place(rows, who) == inn_place do
      :ok
    else
      {:error, "character_not_in_inn"}
    end
  end

  defp require_open_errand(%{rows: rows, who: who, inn_place: inn_place}, target) do
    case Errand.open_errand(rows, who) do
      %{"place" => ^inn_place, "fixture" => fixture} = errand ->
        if Errand.fixture_match?(target, fixture),
          do: {:ok, errand},
          else: {:error, "unexpected_fixture"}

      _none ->
        {:error, "no_open_errand"}
    end
  end

  defp book_reached(ctx, new_rows, fixture) do
    rows = ctx.rows ++ new_rows
    here? = Facts.place(ctx.rows, ctx.player_id) == ctx.inn_place

    payload =
      Errand.reached_fact(%{
        character: ctx.who,
        place: ctx.inn_place,
        fixture: fixture,
        player_present?: here?
      })

    row = %{kind: "chronicle.fact", tick: Facts.tick(rows) + 1, actor: ctx.who, payload: payload}
    Append.insert(ctx.game_id, rows, [row])
    payload
  end

  defp resolve_character(game_id, player_id, nil) when is_binary(player_id),
    do: {:player, player_key(game_id, player_id)}

  defp resolve_character(game_id, player_id, ref) when is_binary(ref) and is_binary(player_id) do
    pc_key = player_key(game_id, player_id)

    if ref in [player_id, pc_key, "player"] do
      {:player, pc_key}
    else
      lookup_character(game_id, player_id, ref)
    end
  end

  defp resolve_character(_game_id, _player_id, _ref), do: :error

  defp lookup_character(game_id, player_id, ref) do
    case find_character(game_id, ref) do
      %{id: ^player_id, slug: slug} -> {:player, slug || player_id}
      %{id: id, slug: slug} -> {:other, id, slug || id}
      nil -> :error
    end
  end

  defp find_character(game_id, ref) do
    case Ecto.UUID.cast(ref) do
      {:ok, uuid} ->
        case Session.slug(game_id, uuid) do
          slug when is_binary(slug) -> %{id: uuid, slug: slug}
          nil -> nil
        end

      :error ->
        case Session.id(game_id, ref) do
          id when is_binary(id) -> %{id: id, slug: ref}
          nil -> nil
        end
    end
  end

  defp player_key(game_id, player_id) do
    case Repo.get(GameSession, game_id) do
      %GameSession{world_state: %{"character" => %{"id" => id}}} when is_binary(id) -> id
      _other -> player_id
    end
  end

  defp start_place(game_id) do
    case Repo.get(GameSession, game_id) do
      %GameSession{world_state: %{"starting_location_id" => place}} when is_binary(place) -> place
      _other -> nil
    end
  end
end
