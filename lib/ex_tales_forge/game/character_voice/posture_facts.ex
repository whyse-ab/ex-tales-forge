defmodule TalesForge.Game.CharacterVoice.PostureFacts do
  @moduledoc """
  The live Chronicle facts that pick a character's posture (#1224,
  `TalesForge.Characters.Postures`): the items the character sees or carries,
  the items the player carries (shown), and the other characters at the
  character's place, by slug. The trust is the character's relationship
  score, which the sheet reads itself.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session

  @doc """
  The character sheet of `character` (`TalesForge.Characters.sheet/3`) with its
  carried inventory and the posture facts of `{me, player}` on `rows`.
  """
  @spec sheet(map(), String.t(), {[Facts.row()], {String.t(), String.t() | nil}}) ::
          String.t() | nil
  def sheet(context, character, {rows, {me, _player} = ids}) do
    Characters.sheet(context.session_id, character,
      character: get_in(context, [:world_state, "character", "name"]),
      stock: Map.get(context.intent_context, "npc_stock", %{}),
      hooks: context.npc_hooks,
      inventory: Facts.inventory(rows, me),
      facts: of(context.session_id, rows, ids)
    )
  end

  @doc "The facts of the character `me` toward the player `player`, both chronicle ids."
  @spec of(Ecto.UUID.t(), [Facts.row()], {String.t(), String.t() | nil}) ::
          TalesForge.Characters.Postures.facts()
  def of(session_id, rows, {me, player}) do
    seen = Facts.perceived(rows, me)
    carried = ids(Facts.inventory(rows, me))
    shown = ids(Facts.inventory(rows, player))

    witnesses =
      seen.people
      |> Enum.reject(&(&1 == player))
      |> Enum.map(&(Session.slug(session_id, &1) || &1))

    %{
      items: Enum.uniq(seen.items ++ carried ++ shown),
      shown_items: shown,
      witnesses: witnesses
    }
  end

  defp ids(stacks), do: Enum.map(stacks, & &1.id)
end
