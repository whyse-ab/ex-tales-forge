defmodule TalesForge.Ops.Eval.Scene do
  @moduledoc """
  The chronicle of one `mud_speak` eval row (#974): the real Tin Valley
  start (`TalesForge.World.pack_world/2`, `TalesForge.Game.chronicle_scene/3`)
  with the scene of the row's `context` on top.

    * The player (`actor/0`) is at `location_id`, with the row's
      `inventory`, `coins`, `skills` (optional, #980) and `character_name`.
    * Each NPC of `present_npcs` is at `location_id`. Each other NPC of the
      pack is at its own start place, or nowhere when that is `location_id`:
      the row lists all the people at its place (#1001).
    * An `open_offer` (`giver`, `price`, `items`) is an open `:proposed` `offer` fact
      from the giver to the player.

  Jev's menu for the row is `commands/1`: the menu of the live game
  (`TalesForge.Game.chronicle_commands/2`), not a second builder.
  """

  alias TalesForge.Game
  alias TalesForge.World

  @actor "player"

  @doc "The chronicle id of the player of an eval row."
  @spec actor() :: String.t()
  def actor, do: @actor

  @doc "The chronicle rows of the scene of `context`."
  @spec rows(map()) :: [map()]
  def rows(context) do
    features = World.new_session_features()
    world = World.pack_world("tin_valley", features)
    npcs = World.pack("tin_valley", features).npcs
    place = context["location_id"]
    present = Enum.map(context["present_npcs"] || [], & &1["id"])

    Game.chronicle_scene(
      world,
      [player(context, place) | Enum.map(npcs, &npc(&1, place, present))],
      offer(context["open_offer"])
    )
  end

  @doc "Jev's menu for the player in the scene of `context`."
  @spec commands(map()) :: TalesForge.Game.Chronicle.Allowed.menu()
  def commands(context), do: context |> rows() |> Game.chronicle_commands(@actor)

  defp player(context, place) do
    %{
      id: @actor,
      name: context["character_name"] || "the traveller",
      location_id: place,
      definition: %{
        "inventory" => context["inventory"] || [],
        "coins" => context["coins"] || %{},
        "skills" => context["skills"] || %{}
      }
    }
  end

  defp npc(definition, place, present) do
    id = definition["id"]
    start = definition["default_location_id"]
    here = if id in present, do: place, else: if(start != place, do: start)
    %{id: id, name: definition["name"], location_id: here, definition: definition}
  end

  defp offer(nil), do: []

  defp offer(%{"giver" => giver, "price" => copper, "items" => [%{"item" => item} | _]}) do
    [
      %{
        "fact" => "offer",
        "status" => "proposed",
        "proposed_by" => giver,
        "to" => @actor,
        "exchange" => %{
          "holder_a" => giver,
          "holder_b" => @actor,
          "out_a" => %{"items" => %{item["id"] => item["quantity"] || 1}},
          "out_b" => %{"coins" => copper}
        }
      }
    ]
  end
end
