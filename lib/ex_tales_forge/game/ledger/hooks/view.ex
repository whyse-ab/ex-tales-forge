defmodule TalesForge.Game.Ledger.Hooks.View do
  @moduledoc """
  The hooks part of the GM prompt (#899): for each person, by slug, the
  hook texts the NPC can tell the player character now and the NPC's
  allowed moves from the merged layers, plus this turn's `/ask`.
  """

  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Ledger.Allowed
  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Hooks
  alias TalesForge.Game.Ledger.Session
  alias TalesForge.Game.Turn.State

  @doc "The `:npc_hooks` context of the turn: `%{views: views, ask: ask}`."
  @spec for_turn(State.t(), map() | nil) :: map()
  def for_turn(%State{session: session}, ask) do
    rows = Ledger.load(session.id)
    player = Session.player(session.id)

    views =
      Map.new(Facts.people(rows), fn id ->
        slug = Session.slug(session.id, id)
        asked = if ask && ask.hook && ask.npc == slug, do: ask.hook
        {slug, view(rows, id, {player, asked})}
      end)

    %{views: views, ask: ask}
  end

  # The text of each hook the NPC knows that `character` was not offered
  # yet, plus `asked`, the hook the player asked about this turn.
  defp view(rows, npc, {character, asked}) do
    open =
      for id <- Hooks.known(rows, npc),
          not Hooks.offered?(rows, character, id),
          hook = Hooks.hook(rows, id) do
        hook.text
      end

    %{hooks: Enum.uniq(open ++ List.wrap(asked)), moves: moves(rows, npc, character)}
  end

  defp moves(rows, npc, character) do
    for %{verb: verb, targets: targets} <- Allowed.allowed(rows, npc, character),
        target <- if(targets == [], do: [nil], else: targets),
        do: String.trim("#{verb} #{target}")
  end
end
