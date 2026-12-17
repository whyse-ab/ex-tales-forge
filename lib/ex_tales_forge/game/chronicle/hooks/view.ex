defmodule TalesForge.Game.Chronicle.Hooks.View do
  @moduledoc """
  The hooks part of the GM prompt (#899): for each person, by slug, the
  hook texts the NPC can tell the player character now and the NPC's
  allowed moves from the merged layers (`Hooks.Moves`), plus this turn's
  `/ask` or `/say`. In the moves, a person that the player character does
  not know by name has a handle, not the name (`Names.mask/2`, #1023).
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Layers
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Turn.State

  @doc "The `:npc_hooks` context of the turn: `%{views: views, ask: ask}`."
  @spec for_turn(State.t(), map() | nil) :: map()
  def for_turn(%State{session: session}, ask) do
    rows = Chronicle.load(session.id)
    player = Cast.player(session.id)

    views =
      Map.new(Facts.people(rows), fn id ->
        slug = Session.slug(session.id, id)
        asked = if ask && ask.hook && ask.npc == slug, do: ask.hook
        {slug, view(rows, id, {player, asked})}
      end)

    %{views: views, ask: ask}
  end

  # The allowed commands of the NPC are the merged layers (`Allowed.allowed/3`).
  # The hook texts it can tell are its `offer_lead` targets (the remove layer
  # holds the "already offered" rule), plus `asked`, the hook the player asked
  # about this turn.
  defp view(rows, npc, {character, asked}) do
    allowed = Allowed.allowed(rows, npc, character)

    open =
      for id <- Layers.Hooks.offerable(allowed), hook = Hooks.hook(rows, id), do: hook.text

    %{
      hooks: Enum.uniq(open ++ List.wrap(asked)),
      moves: Names.mask(Hooks.Moves.lines(rows, npc, allowed), Names.strangers(rows, character))
    }
  end
end
