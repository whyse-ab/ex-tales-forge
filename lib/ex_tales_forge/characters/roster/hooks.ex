defmodule TalesForge.Characters.Roster.Hooks do
  @moduledoc """
  The hooks of an NPC in its NPC Actor prompt (#899, decision 0068). The
  chronicle view (`TalesForge.Game.Chronicle.Hooks.View`) gives, by slug,
  the hook texts the NPC can tell the player character now and its allowed
  moves. Without a view, the prompt shows the text of each pack hook. The
  GM prompt has no hooks (#1029).
  """

  @doc "The NPC `context` with its hooks and allowed moves from the chronicle `hooks` view."
  @spec put(map(), list() | nil, map() | nil) :: map()
  def put(context, definition_hooks, hooks) do
    put_hooks(context, definition_hooks, hooks && hooks.views[context["id"]])
  end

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
