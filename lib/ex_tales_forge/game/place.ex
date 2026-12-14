defmodule TalesForge.Game.Place do
  @moduledoc """
  The turn stage after the mechanics: every character in the turn's world
  gets its grid position (`TalesForge.World.settle_position/3`), so a new
  session starts on the main door, facing in, and the position persists across
  turns. Then the player character walks inside the room when the intent asks
  for it (`TalesForge.Game.Walk`), and the note for a move to no known
  place runs (`TalesForge.Game.NoPlace`). Runs after the NPC step, so a
  "no such spot" note joins the premise findings.
  """

  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Game.Context
  alias TalesForge.Game.NoPlace
  alias TalesForge.Game.Turn.State
  alias TalesForge.Game.Walk
  alias TalesForge.World

  @doc "Settles the positions on `outcome.board.world`."
  @spec settle(State.t()) :: State.t()
  def settle(%State{} = turn), do: turn |> on_grid() |> NoPlace.note()

  defp on_grid(%State{outcome: %{board: board} = outcome} = turn) do
    world = board.world
    grids = world |> Context.adventure_id() |> World.grids()
    settled = Enum.reduce(placed(world, board), world, &World.settle_position(&2, grids, &1))
    Walk.walk(%{turn | outcome: %{outcome | board: %{board | world: settled}}})
  end

  # Each character's id and place: the player character and the GM characters.
  defp placed(world, board) do
    pc = for %{"id" => id} <- [world["character"]], do: {id, world["location_id"]}

    npcs =
      for {_slug, %GameCharacter{slug: id, location_id: loc}} <- Map.get(board, :cast, %{}),
          do: {id, loc}

    pc ++ npcs
  end
end

defmodule TalesForge.Game.NoPlace do
  @moduledoc """
  The note for a move that gives no move (`parameters["no_place"]`,
  `TalesForge.World.no_move/2`): a character travels only
  to a place the world has and that has a route from where it is, so the GM
  is told "There's no X you know of." as a premise finding, as for a spot
  that is not in the room (`TalesForge.Game.Walk`).
  """

  alias TalesForge.Game.Turn.State

  @doc "Adds the note when the intent asked for a place it has none of."
  @spec note(State.t()) :: State.t()
  def note(
        %State{intent: %{action: %{parameters: %{"no_place" => what}}}, premise: premise} = turn
      ) do
    finding = %{kind: :place, claim: what, correction: "There's no #{what} you know of."}
    %{turn | premise: %{premise | findings: List.wrap(premise.findings) ++ [finding]}}
  end

  def note(%State{} = turn), do: turn
end

defmodule TalesForge.Game.Walk do
  @moduledoc """
  The walk inside the room (docs/design-locations.md, step 2). The intent step marks a move to something that is no place as a
  walk (`parameters["walk_to"]`, `TalesForge.Game.Intent`); here the player
  character walks next to that spot and faces it
  (`TalesForge.World.walk_to/3`), and the new position goes to the board's
  world. Words for nothing in the room move nothing: the GM is told "You
  can't see a X here." as a premise finding.
  """

  alias TalesForge.Game.Turn.State
  alias TalesForge.World

  @doc "Walks the player character, or notes that there is no such spot."
  @spec walk(State.t()) :: State.t()
  def walk(%State{outcome: %{board: %{world: world}}} = turn) do
    id = get_in(world, ["character", "id"])

    with %{"walk_to" => words} <- walk_to(turn),
         {grid, pos} <- World.grid_position(world, id) do
      grid |> World.walk_to(pos, words(words, turn.raw_action)) |> apply_to(turn, id)
    else
      _none -> turn
    end
  end

  def walk(%State{} = turn), do: turn

  defp apply_to({:moved, to}, %State{outcome: outcome} = turn, id),
    do: put_world(turn, World.put_position(outcome.board.world, id, to))

  defp apply_to({:no_move, what}, turn, _id), do: note(turn, what)

  defp walk_to(%State{intent: %{action: %{parameters: %{} = params}}}), do: params
  defp walk_to(_turn), do: nil

  # The intent's target, or the player's words when it has none.
  defp words(words, raw) when words in [nil, ""], do: raw || ""
  defp words(words, _raw), do: words

  defp put_world(%State{outcome: outcome} = turn, world),
    do: %{turn | outcome: %{outcome | board: %{outcome.board | world: world}}}

  defp note(%State{premise: premise} = turn, what) do
    finding = %{kind: :place, claim: what, correction: "You can't see a #{what} here."}
    %{turn | premise: %{premise | findings: List.wrap(premise.findings) ++ [finding]}}
  end
end
