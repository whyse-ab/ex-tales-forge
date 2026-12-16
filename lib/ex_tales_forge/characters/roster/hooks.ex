defmodule TalesForge.Characters.Roster.Hooks do
  @moduledoc """
  The hooks of an NPC in the GM prompt (#899). The chronicle view
  (`TalesForge.Game.Chronicle.Hooks.View`) gives, by slug, the hook texts the
  NPC can tell the player character now and its allowed moves, and what the
  player said to the NPC this turn (`heard`, `/say`, #964). A price
  question to a seller adds `trade` (#989, decision 0053): the offer that the
  engine opened, or the seller's wares and prices. Without a view (the notice
  profiles), the prompt shows the text of each pack hook.
  """

  @doc "The NPC `context` with its hooks and allowed moves from the chronicle `hooks` view."
  @spec put(map(), list() | nil, map() | nil) :: map()
  def put(context, definition_hooks, hooks) do
    context
    |> put_hooks(definition_hooks, hooks && hooks.views[context["id"]])
    |> put_asked(hooks && hooks.ask)
  end

  # The player asked this NPC about a hook it does not know, or about no
  # known lead: the NPC turns the question down in character.
  defp put_asked(%{"id" => id} = context, %{refused: reason, npc: id}) when is_binary(reason),
    do:
      Map.put(
        context,
        "asked",
        "The character asked you about a lead you do not know (#{reason}). Say so in character, briefly."
      )

  # The player said the words to this NPC this turn (`/say`, #964).
  defp put_asked(%{"id" => id} = context, %{words: words, npc: id} = said) do
    context
    |> Map.put("heard", "The character said to you: \"#{words}\"")
    |> put_trade(Map.get(said, :trade))
  end

  defp put_asked(context, _ask), do: context

  # The facts of a price question: the GM tells them, and only them.
  defp put_trade(context, %{offer: %{item: item, copper: copper}}),
    do:
      Map.put(
        context,
        "trade",
        "You offered the character #{item} for #{money(copper)}. The offer is open. " <>
          "Say this price and no other. The character pays and gets the goods only when " <>
          "the character accepts."
      )

  defp put_trade(context, %{offer: nil, wares: wares}),
    do:
      Map.put(
        context,
        "trade",
        "You sell these goods at these prices: #{list(wares)}. Tell them in character, " <>
          "with these prices only. No offer is open yet: the character names an item first."
      )

  defp put_trade(context, _no_trade), do: context

  defp list(wares), do: Enum.map_join(wares, ", ", &"#{&1.item} for #{money(&1.copper)}")

  defp money(copper), do: TalesForge.World.money(copper)

  # With a view, the view decides: it sets the key or deletes it, so no pack
  # hook text stays once every hook was offered.
  defp put_hooks(context, _definition_hooks, %{hooks: hooks, moves: moves}) do
    context
    |> put_or_delete("hooks", hooks)
    |> put_or_delete("allowed_moves", moves)
  end

  defp put_hooks(context, [_ | _] = hooks, nil),
    do: Map.put(context, "hooks", Enum.map(hooks, &hook_text/1))

  defp put_hooks(context, _hooks, nil), do: context

  defp put_or_delete(context, key, []), do: Map.delete(context, key)
  defp put_or_delete(context, key, value), do: Map.put(context, key, value)

  defp hook_text(%{"text" => text}), do: text
  defp hook_text(text), do: text
end
