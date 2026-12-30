defmodule TalesForge.Game.AuthoredStartTurnTest do
  # async: false - uses stub_llm
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game
  alias TalesForge.Game.CharacterTalk
  alias TalesForge.Game.Chronicle.Errand
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Locations.Entrance
  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions

  @request "Could you stoke the fire?"

  setup do
    stub_llm(fn kind, _user, _system ->
      if kind in [:gm, :character_voice],
        do: %{"narrative" => "Welcome to the inn."},
        else: :default
    end)

    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    TalesForge.Game.Chronicle.TalkStub.put(:requests, %{@request => "tend_hearth"})

    {:ok, session} = Sessions.create_session(%{name: "Starts", adventure_id: Ids.adventure_id()})
    world = Sessions.get_session!(session.id).world_state
    place = world["location_id"]
    keeper = world["locations"][place]["keeper"]
    grids = Pack.grids(world["adventure_id"])

    :ok = CharacterTalk.setup(session.id, keeper, %{trust: 0.2})

    character = Repo.get_by!(GameCharacter, game_session_id: session.id, slug: keeper)
    definition = character.definition
    motivations = definition["motivations"] || %{}
    traits = Map.put(motivations["personality_traits"] || %{}, "agreeableness", 8)

    definition =
      Map.put(
        definition,
        "motivations",
        motivations |> Map.put("personality_traits", traits) |> Map.put("mood", "calm")
      )

    character
    |> Ecto.Changeset.change(mood: "calm", definition: definition)
    |> Repo.update!()

    %{
      session: session,
      place: place,
      keeper: keeper,
      player: world["character"]["id"],
      grids: grids,
      grid: Pack.grid(grids, place, 0),
      door: Entrance.start(world, grids, place)
    }
  end

  test "on the first turn the keeper starts next to the bar and agrees to stoke the fire", ctx do
    assert Positions.get(world(ctx), ctx.keeper) == nil

    {step, input, decision} = ask(ctx)

    pos = Positions.get(world(ctx), ctx.keeper)
    assert %Position{grid_id: place} = pos
    assert place == ctx.place
    assert Errand.next_to_bar?(ctx.grid, pos.cell)
    refute pos.cell == ctx.door.cell
    assert %{blocks: false} = Grid.at(ctx.grid, Position.neighbour(pos.cell, pos.facing))

    assert %{mood: "calm", at_bar?: true} = input
    assert input.trust >= 0
    assert decision == {:agree, :willing}
    assert step.errand.outcome == :agree
  end

  test "a keeper moved away from the bar refuses to stoke the fire", ctx do
    away =
      ctx.grid.cells
      |> Enum.sort()
      |> Enum.find_value(fn {coord, cell} ->
        if "hearth" in cell.aliases, do: away_from_bar(ctx.grid, coord)
      end)

    assert away
    moved = %Position{ctx.door | cell: away}
    save(ctx, Positions.put(world(ctx), ctx.keeper, moved))

    {step, input, decision} = ask(ctx)

    refute input.at_bar?
    assert decision == {:refuse, :not_at_bar}
    assert %{outcome: :refuse, reason: :not_at_bar} = step.errand
    assert Positions.get(world(ctx), ctx.keeper) == moved
  end

  test "the player and other characters without an authored start settle at the entrance", ctx do
    assert ctx.player == Ids.player_id()
    assert ctx.place == Ids.start_place_id()

    ask(ctx)
    world = world(ctx)

    assert Positions.get(world, ctx.player) == ctx.door

    others =
      for id <- Map.keys(world["positions"]),
          id != ctx.keeper,
          do: id

    for id <- others do
      %Position{grid_id: place} = pos = Positions.get(world, id)
      assert pos == Entrance.start(world, ctx.grids, place)
    end
  end

  test "an authored start is stored on the first turn and kept on the next turn", ctx do
    world = world(ctx)

    cell =
      ctx.grid.cells
      |> Enum.sort()
      |> Enum.find_value(fn {coord, c} ->
        if "hearth" in c.aliases, do: away_from_bar(ctx.grid, coord)
      end)

    {x, y, z} = cell

    save(ctx, put_in(world, ["locations", ctx.place, "starts"], %{ctx.keeper => [x, y, z]}))
    ask(ctx)
    assert %Position{cell: ^cell} = Positions.get(world(ctx), ctx.keeper)

    ask(ctx)
    assert %Position{cell: ^cell} = Positions.get(world(ctx), ctx.keeper)
  end

  defp away_from_bar(grid, coord) do
    Enum.find_value(Position.compass(), fn dir ->
      next = Position.neighbour(coord, dir)

      if match?(%{blocks: false}, Grid.at(grid, next)) and
           not Errand.next_to_bar?(grid, next),
         do: next
    end)
  end

  defp ask(ctx) do
    me = self()

    decider = fn input ->
      decision = Errand.decide(input)
      send(me, {:decision, input, decision})
      decision
    end

    {:ok, %{mind_step: step}} =
      Game.say_to_character(
        %{game_id: ctx.session.id, slug: ctx.keeper, words: @request},
        errand_decider: decider
      )

    receive do
      {:decision, input, decision} -> {step || %{}, input, decision}
    after
      0 -> {step || %{}, %{}, nil}
    end
  end

  defp world(ctx), do: Repo.get!(GameSession, ctx.session.id).world_state

  defp save(ctx, world) do
    GameSession
    |> Repo.get!(ctx.session.id)
    |> GameSession.changeset(%{world_state: world})
    |> Repo.update!()
  end
end
