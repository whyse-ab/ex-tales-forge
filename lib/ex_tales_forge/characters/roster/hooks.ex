defmodule TalesForge.Characters.Roster.Hooks do
  @moduledoc """
  The hooks of an NPC in the GM prompt (#899). The chronicle view
  (`TalesForge.Game.Chronicle.Hooks.View`) gives, by slug, the hook texts the
  NPC can tell the player character now and its allowed moves, and what the
  player said to the NPC this turn (`heard`, `/say`, #964), with the facts
  of a price question (#989). Without a
  view (the notice profiles), the prompt shows the text of each pack hook.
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
  defp put_asked(%{"id" => id} = context, %{words: words, npc: id} = said),
    do:
      Map.put(context, "heard", "The character said to you: \"#{words}\"#{said[:trade][:heard]}")

  defp put_asked(context, _ask), do: context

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
