defmodule TalesForge.Game.CharacterVoice.MindStep.Leave do
  @moduledoc """
  Real leave (#1250): when the mind of the addressed character picks
  `leave`, the character moves along one route to an adjacent place.

  `put/2` picks the destination in `TalesForge.Game.Prompt.build/1` and
  carries it on the mind step as `:leave`, so the reply can name it. It
  writes nothing. `book/1` books the move on the turn, and the turn
  transaction writes it. `follow/1` brings the stored places in step with
  the booked move after the turn commits, through the same path as a `/go`
  move (`TalesForge.Game.Chronicle.Move.follow/3`).

  The destination is zero-authoring and deterministic:
  the character's `default_location_id` when it is adjacent, else the way
  out, else the first adjacent place. With no adjacent place, the character
  stays.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Move
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

  @typedoc "The destination of a leave, or `:stays` when no adjacent place exists."
  @type leave ::
          %{
            who: String.t(),
            who_name: String.t(),
            from: String.t(),
            from_name: String.t(),
            place: String.t(),
            name: String.t()
          }
          | :stays

  @doc "The mind step with its `:leave` destination when its strategy is `leave`."
  @spec put(map() | nil, map()) :: map() | nil
  def put(%{strategy: "leave", character_id: slug} = step, %{session: game} = turn) do
    rows = turn.chronicle ++ turn.facts
    who = Session.id(game.id, slug) || slug
    Map.put(step, :leave, destination(rows, who, home(game.id, slug)))
  end

  def put(step, _turn), do: step

  @doc "The leave of the character `who` on the chronicle `rows`."
  @spec destination([map()], String.t(), String.t() | nil) :: leave()
  def destination(rows, who, home) do
    world = Facts.world(rows)
    from = Facts.place(rows, who)

    case pick(world, from, home) do
      :stays ->
        :stays

      to ->
        %{
          who: who,
          who_name: Facts.name(rows, who),
          from: from,
          from_name: Movement.name(world, from),
          place: to,
          name: Movement.name(world, to)
        }
    end
  end

  @doc """
  The adjacent place that the character at `from` leaves to, or `:stays`.
  `home` is the character's `default_location_id`. Pure.
  """
  @spec pick(map(), String.t() | nil, String.t() | nil) :: String.t() | :stays
  def pick(world, from, home) when is_binary(from) do
    case Movement.exits(world, from) do
      [] -> :stays
      exits -> home_or_way_out(world, {from, home}, exits)
    end
  end

  def pick(_world, _from, _home), do: :stays

  defp home_or_way_out(world, {from, home}, exits) do
    way_out = Movement.way_out(world, from)
    Enum.find([home, way_out], &(&1 != from and &1 in exits)) || hd(exits)
  end

  defp home(game_id, slug) do
    case Characters.get(game_id, slug) do
      %{personality: %{"default_location_id" => home}} -> home
      _none -> nil
    end
  end

  @doc "The destination line for the mind tail, or an empty string."
  @spec line(map()) :: String.t()
  def line(%{leave: %{name: name}}),
    do: "\nYou leave now and go to #{name}. Name #{name} in your reply as you walk out."

  def line(_step), do: ""

  @doc """
  `turn` with the leave move booked on the conn: the same `move` and `at`
  facts that `/go` books, with the leaving character as `who`. The move
  costs 0 ticks, because the turn already costs its own time, so the rows
  keep the current chronicle tick. A turn with no destination books nothing.
  """
  @spec book(map()) :: map()
  def book(%{prompt: %{context: %{mind_step: %{leave: %{} = leave}}}} = turn) do
    if booked?(turn.facts, leave) do
      turn
    else
      tick = Facts.tick(turn.chronicle ++ turn.facts)

      facts =
        Enum.map(
          [
            %{
              "fact" => "move",
              "who" => leave.who,
              "from" => leave.from,
              "to" => leave.place,
              "ticks" => 0
            },
            %{"fact" => "at", "thing" => leave.who, "place" => leave.place}
          ],
          &%{kind: "chronicle.fact", tick: tick, actor: leave.who, payload: &1}
        )

      %{turn | facts: turn.facts ++ facts}
    end
  end

  def book(%{} = turn), do: turn

  defp booked?(facts, leave) do
    Enum.any?(
      facts,
      &match?(%{payload: %{"fact" => "move", "who" => who}} when who == leave.who, &1)
    )
  end

  @doc """
  After the turn commits: the stored places follow a leave move that the
  turn booked (`facts`), returning the refreshed world state (or `world`).
  """
  @spec follow(Ecto.UUID.t(), map(), [map()]) :: map()
  def follow(session_id, world, facts) do
    if Enum.any?(facts, &leave_move?/1) do
      rows = Chronicle.load(session_id)
      :ok = Move.follow(session_id, rows, facts)
      refreshed_world(session_id, rows)
    else
      world
    end
  end

  defp refreshed_world(session_id, rows) do
    GameSession
    |> Repo.get!(session_id)
    |> Characters.put_sheets()
    |> Map.fetch!(:world_state)
    |> Cast.put_goods(rows, Cast.player(session_id))
  end

  defp leave_move?(%{payload: %{"fact" => "move", "ticks" => 0}}), do: true
  defp leave_move?(_row), do: false
end
