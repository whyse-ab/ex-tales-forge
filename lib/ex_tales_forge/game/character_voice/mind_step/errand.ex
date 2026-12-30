defmodule TalesForge.Game.CharacterVoice.MindStep.Errand do
  @moduledoc """
  Connects a keeper's stoke-the-fire decision to MindStep, Prompt and CharacterVoice (#1356).
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Errand
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.World

  @spec put(map() | nil, map(), map() | nil) :: map() | nil
  def put(%{character_id: slug} = step, %{session: _} = turn, %{words: words})
      when is_binary(slug) and is_binary(words) do
    case request_context(step, turn, words) do
      {:ok, ctx} -> Map.put(step, :errand, evaluate(ctx))
      :none -> step
    end
  end

  def put(step, _turn, _ask), do: step

  defp request_context(%{character_id: slug} = step, %{session: game} = turn, words) do
    rows = turn.chronicle ++ turn.facts
    who = Session.id(game.id, slug) || slug
    world = Facts.world(rows)
    place = Facts.place(rows, who)

    with true <- keeper_of?(world, place, slug),
         fixture when is_binary(fixture) <- Errand.hearth_fixture(world, place),
         :tend_hearth <- Talk.Request.read(game.id, words) do
      {:ok, build_ctx(step, turn, {rows, who, place, fixture})}
    else
      _other -> :none
    end
  end

  defp build_ctx(
         %{character_id: slug, deltas: deltas},
         %{session: game} = turn,
         {rows, who, place, fixture}
       ) do
    %{
      game_id: game.id,
      world_state: game.world_state || %{},
      rows: rows,
      slug: slug,
      who: who,
      place: place,
      fixture: fixture,
      deltas: deltas,
      decider: turn.opts[:errand_decider] || (&Errand.decide/1)
    }
  end

  defp evaluate(%{rows: rows, who: who, slug: slug, fixture: fixture} = ctx) do
    case Errand.open_errand(rows, who) do
      %{"fixture" => ^fixture} -> %{outcome: :already_going, character: slug, fixture: fixture}
      _none -> run_decision(ctx)
    end
  end

  defp run_decision(ctx) do
    input = %{
      trust: ctx.deltas.trust,
      mood: ctx.deltas.mood,
      definition: definition(ctx.game_id, ctx.slug),
      in_inn?: true,
      at_bar?: at_bar?(ctx.world_state, ctx.slug, ctx.place)
    }

    case ctx.decider.(input) do
      {:agree, reason} ->
        agree_result(ctx, reason)

      {:refuse, reason} ->
        %{outcome: :refuse, character: ctx.slug, fixture: ctx.fixture, reason: reason}
    end
  end

  defp agree_result(ctx, reason) do
    %{
      outcome: :agree,
      character: ctx.slug,
      who: ctx.who,
      place: ctx.place,
      fixture: ctx.fixture,
      requested_by: Cast.player(ctx.game_id),
      command: "/go #{ctx.fixture}",
      reason: reason
    }
  end

  defp keeper_of?(world, place, slug) when is_binary(place),
    do: get_in(world, ["locations", place, "keeper"]) == slug

  defp keeper_of?(_world, _place, _slug), do: false

  defp definition(game_id, slug) do
    case Characters.get(game_id, slug) do
      %{personality: %{} = personality} -> personality
      _none -> %{}
    end
  end

  defp at_bar?(world_state, slug, place) do
    case World.grid_position(world_state, slug) do
      nil -> true
      {grid, %{grid_id: ^place, cell: coord}} -> adjacent_bar?(grid, coord)
      _other -> false
    end
  end

  defp adjacent_bar?(grid, {x, y, z}) do
    [{x, y - 1, z}, {x, y + 1, z}, {x - 1, y, z}, {x + 1, y, z}]
    |> Enum.any?(&bar_cell?(grid, &1))
  end

  defp bar_cell?(grid, coord) do
    case World.cell_at(grid, coord) do
      %{item: item, aliases: aliases} ->
        [item | List.wrap(aliases)]
        |> Enum.any?(&String.contains?(String.downcase(&1), "bar"))

      _none ->
        false
    end
  end

  @spec book(map()) :: map()
  def book(%{prompt: %{context: %{mind_step: %{errand: %{outcome: :agree} = errand}}}} = turn) do
    if booked?(turn.facts, errand) do
      turn
    else
      tick = Facts.tick(turn.chronicle ++ turn.facts)

      payload =
        Errand.sent_fact(%{
          character: errand.who,
          place: errand.place,
          fixture: errand.fixture,
          requested_by: errand.requested_by
        })

      row = %{kind: "chronicle.fact", tick: tick, actor: errand.who, payload: payload}
      %{turn | facts: turn.facts ++ [row]}
    end
  end

  def book(%{} = turn), do: turn

  defp booked?(facts, %{who: who, fixture: fixture}) do
    Enum.any?(
      facts,
      &match?(
        %{
          payload: %{
            "fact" => "errand",
            "status" => "sent",
            "character" => ^who,
            "fixture" => ^fixture
          }
        },
        &1
      )
    )
  end

  @spec line(map(), [Facts.row()], String.t()) :: String.t()
  def line(%{errand: %{outcome: :agree, fixture: fixture}}, _rows, _me),
    do: "\nYou agree to stoke the #{fixture}. Say so and head over to the #{fixture}."

  def line(%{errand: %{outcome: :refuse, fixture: fixture}}, _rows, _me),
    do: "\nYou refuse to stoke the #{fixture} right now. Say no in character."

  def line(%{errand: %{outcome: :already_going, fixture: fixture}}, _rows, _me),
    do: "\nYou are already on your way to stoke the #{fixture}. Say so in character."

  def line(_step, rows, me) do
    case Errand.recent_arrival(rows, me) do
      %{"fixture" => fixture, "player_present" => true} ->
        "\nYou just reached the #{fixture} and stoked the fire. Speak as someone who has just tended the #{fixture}."

      %{"fixture" => fixture, "player_present" => false} ->
        "\nYou just reached the #{fixture} and stoked the fire while the guest was gone. Note that they were gone when you tended the #{fixture}."

      _none ->
        ""
    end
  end
end
