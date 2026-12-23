defmodule TalesForge.Game.PlayPanel do
  @moduledoc """
  Pure read models of the play screen panels: the people present, the
  character quick stats and the coin line. TalesForgeWeb.PlayComponents
  delegates here (and keeps the doctests), and the persona bot's view of the
  play screen (the playtest runner) calls `TalesForge.Game`, which delegates
  here, so the domain layer does not reference the web layer.
  """

  alias TalesForge.Characters.Cast
  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Game.Chronicle.Appearance
  alias TalesForge.Game.ShortLabel
  alias TalesForge.Visuals
  alias TalesForge.World.Coins

  @stats_defaults %{"wounds" => 0, "wound_max" => 3, "coins" => %{}, "vitality" => "ok"}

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
    adventure_id = world_state["adventure_id"]

    Enum.map(
      living ++ others,
      &person(adventure_id, Map.get(cast, &1, %GameCharacter{slug: &1}), strangers[&1])
    )
  end

  defp person(adventure_id, member, stranger) do
    detail = Cast.details(member)

    Map.merge(seen(detail, stranger), %{
      id: member.slug,
      concern_priority: detail["concern_priority"],
      portrait_url: Visuals.portrait_for(detail["portrait_url"], adventure_id, member.slug),
      wounds_label: wounds_label(member)
    })
  end

  # A stranger shows the explicit cue when authored, else the appearance cue,
  # the full appearance as the title, and no name or occupation (#1029, #1104, #1137).
  # The label has 6 words or fewer (#1184).
  defp seen(detail, nil), do: %{name: detail["name"], role: detail["role"], known?: true}

  defp seen(_detail, %{"cue" => cue, "appearance" => full}) when is_binary(cue) and cue != "",
    do: %{name: ShortLabel.of(cue), title: full, role: nil, known?: false}

  defp seen(_detail, %{"appearance" => full}),
    do: %{name: ShortLabel.of(Appearance.cue(full)), title: full, role: nil, known?: false}

  defp wounds_label(%{vitality: "dead"}), do: "dead"

  defp wounds_label(%{vitality: "down", wounds: wounds} = member) when is_integer(wounds),
    do: "down · #{wounds}/#{member.wound_max || 3} wounds"

  defp wounds_label(%{wounds: wounds} = member) when is_integer(wounds) and wounds > 0,
    do: "#{wounds}/#{member.wound_max || 3} wounds"

  defp wounds_label(_member), do: nil

  @doc "The wounds, vitality and coins line of the character."
  def quick_stats(character) when is_map(character) do
    %{"wounds" => wounds, "wound_max" => max, "coins" => coins, "vitality" => vitality} =
      Map.merge(@stats_defaults, character)

    line = "#{wounds}/#{max} wounds · #{format_coins(coins)}"
    if vitality == "ok", do: line, else: "#{vitality} · #{line}"
  end

  @doc "The coins as gold, silver and copper. See TalesForgeWeb.PlayComponents.format_coins/1."
  def format_coins(coins) when is_map(coins) do
    %{"gold" => g, "silver" => s, "copper" => c} = Coins.normalize_coins(coins)
    "#{g}g #{s}s #{c}c"
  end

  def format_coins(_), do: "—"
end
