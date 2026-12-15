defmodule TalesForge.Game.Ledger.Allowed do
  @moduledoc """
  Issue #922 (decision 0025): the commands a character can use now
  (for the slash chips of #916) and every command it can name
  (for Jev, #915), read from the fact ledger. Pure.

  `allowed/3` gives the commands with their valid targets, as merged layers (#899). `commands/2`
  gives every command that the actor can name.
  """

  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Layers
  alias TalesForge.Game.Ledger.Offers

  @doc """
  The commands `actor` can use now, each with its valid targets: only things
  the actor perceives and can act on. #916 offers them as autocomplete.

  The commands are the merge of layers by priority (#899,
  `TalesForge.Game.Ledger.Layers`): base, place, visible things and NPCs,
  then state layers from facts. `character` is the player character the
  commands are for: `actor` itself for a player, the player character the
  NPC speaks to for an NPC. Moves that depend on what the character was
  offered read it: `offer_lead <hook>` is removed once `character` was
  offered the hook.
  """
  @spec allowed([Facts.row()], String.t(), String.t() | nil) :: [Facts.allowed()]
  def allowed(rows, actor, character \\ nil),
    do: rows |> Layers.Stack.of(actor, character) |> Layers.merge()

  @doc """
  Every command that `actor` can name, for Jev to pick from (#915). The list
  also holds commands that the engine refuses, so the engine decides and
  Jev only reads the words. `/accept` and `/decline` are in it only while
  an offer to `actor` is open (the two-step rule).
  An NPC move `offer_lead <hook>` is in the list only while it is an
  allowed move for `actor` and `character` (the merged layers).
  """
  @spec commands([Facts.row()], String.t(), String.t() | nil) :: [String.t()]
  def commands(rows, actor, character \\ nil) do
    items = Enum.map(Facts.items(rows), &Facts.name(rows, &1))
    people = for id <- Facts.people(rows), id != actor, do: Facts.word(rows, id)
    answer = if Offers.open(rows, actor), do: ["/accept", "/decline"], else: []

    hooks =
      rows
      |> allowed(actor, character)
      |> Layers.Hooks.offerable()
      |> then(&Layers.Hooks.named(rows, actor, &1))

    [["/look", "/leads"], named(items, people), trade_named(items, people), answer, hooks]
    |> Enum.concat()
  end

  defp named(items, people) do
    Enum.map(items, &"/pick up #{&1}") ++
      Enum.map(items, &"/drop #{&1}") ++
      Enum.map(items, &"/offer #{&1}") ++
      for(item <- items, person <- people, do: "/give #{item} to #{person}") ++
      Enum.map(people, &"/give 1 copper to #{&1}")
  end

  defp trade_named(items, people) do
    for(item <- items, npc <- people, do: "/buy #{item} from #{npc}") ++
      for(item <- items, npc <- people, do: "/sell #{item} to #{npc}")
  end
end
