defmodule TalesForge.Game.PlayPanel do
  @moduledoc """
  Pure read models of the play screen panels: the people present, the
  character quick stats and the coin line. TalesForgeWeb.PlayComponents
  delegates here (and keeps the doctests), and the persona bot's view of the
  play screen (the playtest runner) calls `TalesForge.Game`, which delegates
  here, so the domain layer does not reference the web layer.
  """

  alias TalesForge.Characters.Cast
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.World.Coins

  @doc """
  The people of the Present panel, from the world and the session's cast
  (`TalesForge.Characters.Cast`). A person in `strangers` (by slug,
  `TalesForge.Game.Chronicle.Strangers.of/1`) shows the appearance, not
  the name (#1023), has `role: nil` and `known?: false` (#1029). See TalesForgeWeb.PlayComponents.present_npcs/3.
  """
  @spec present_npcs(map(), map(), map()) :: [map()]
  def present_npcs(world_state, cast, strangers)
      when is_map(world_state) and is_map(cast) and is_map(strangers) do
    listed = world_state |> Map.get("present_npcs", []) |> List.wrap()
    living = Enum.reject(listed, &Cast.dead?(cast, &1))
    others = Cast.others_here(cast, world_state["location_id"], listed)
    Enum.map(living ++ others, &person(&1, cast[&1], strangers[&1]))
  end

  defp person(npc_id, nil, stranger),
    do: person(npc_id, %TalesForge.Characters.GameCharacter{slug: npc_id}, stranger)

  defp person(npc_id, member, stranger) do
    detail = Cast.details(member)

    Map.merge(seen(detail, stranger), %{
      id: npc_id,
      concern_priority: detail["concern_priority"],
      portrait_url: detail["portrait_url"],
      wounds_label: wounds_label(member)
    })
  end

  # A stranger shows the cue of the appearance, the full appearance as the
  # title, and no name or occupation (#1029, #1104).
  defp seen(detail, nil),
    do: %{name: detail["name"], title: nil, role: detail["role"], known?: true}

  defp seen(_detail, %{"appearance" => full}),
    do: %{name: Names.cue(full), title: full, role: nil, known?: false}

  defp wounds_label(%{vitality: "dead"}), do: "dead"

  defp wounds_label(%{wounds: wounds} = member) when is_integer(wounds) do
    max = member.wound_max || 3

    case {member.vitality, wounds} do
      {"down", _} -> "down · #{wounds}/#{max} wounds"
      {_, 0} -> nil
      _ -> "#{wounds}/#{max} wounds"
    end
  end

  defp wounds_label(_detail), do: nil

  @doc "The wounds, vitality and coins line of the character."
  def quick_stats(character) when is_map(character) do
    wounds = Map.get(character, "wounds", 0)
    wound_max = Map.get(character, "wound_max", 3)
    coins = format_coins(Map.get(character, "coins", %{}))
    wounds_part = "#{wounds}/#{wound_max} wounds · #{coins}"

    case Map.get(character, "vitality", "ok") do
      "ok" -> wounds_part
      vitality -> "#{vitality} · #{wounds_part}"
    end
  end

  @doc "The coins as gold, silver and copper. See TalesForgeWeb.PlayComponents.format_coins/1."
  def format_coins(coins) when is_map(coins) do
    normal = Coins.normalize_coins(coins)

    "#{Map.get(normal, "gold", 0)}g #{Map.get(normal, "silver", 0)}s #{Map.get(normal, "copper", 0)}c"
  end

  def format_coins(_), do: "—"
end
