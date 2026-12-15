defmodule TalesForge.Game.Chronicle.Hooks.View do
  @moduledoc """
  The hooks part of the GM prompt (#899): for each person, by slug, the
  hook texts the NPC can tell the player character now and the NPC's
  allowed moves from the merged layers, plus this turn's `/ask`. The GM sees
  `/go` only to the exits of the NPC's place (#950), never the map.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Layers
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Rules.Movement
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

    %{hooks: Enum.uniq(open ++ List.wrap(asked)), moves: moves(exits_only(allowed, rows, npc))}
  end

  # The GM sees only what the NPC sees from its place (#950): `/go` keeps the
  # exits of that place (`Movement.exits/2`), the same set as "Available
  # exits". The slash chips and Jev's catalogue keep their own lists.
  defp exits_only(allowed, rows, npc) do
    world = Facts.world(rows)
    go = Commands.Go.grammar().verb

    exits =
      for id <- Movement.exits(world, Facts.place(rows, npc)),
          do: String.downcase(Movement.name(world, id))

    Enum.flat_map(allowed, fn
      %{verb: ^go, targets: targets} ->
        Layers.verb(Commands.Go, Enum.filter(targets, &(&1 in exits)))

      command ->
        [command]
    end)
  end

  defp moves(allowed) do
    for %{verb: verb, targets: targets} <- allowed,
        target <- if(targets == [], do: [nil], else: targets),
        do: String.trim("#{verb} #{target}")
  end
end
