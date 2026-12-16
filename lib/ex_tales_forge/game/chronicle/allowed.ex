defmodule TalesForge.Game.Chronicle.Allowed do
  @moduledoc """
  Issue #922 (decision 0025): the commands a character can use now
  (for the slash chips of #916) and every command it can name
  (for Jev, #915, #977), read from the chronicle. Pure.

  `allowed/3` gives the commands with their valid targets, as merged layers (#899). `commands/3`
  gives every command that the actor can name, as the menu of Jev's slot
  questions, from the grammars of the command modules (#937, #977).
  """

  alias TalesForge.Game.Chronicle.Allowed.Menu
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Layers

  @doc """
  The commands `actor` can use now, each with its valid targets: only things
  the actor perceives and can act on. #916 offers them as autocomplete.

  The commands are the merge of layers by priority (#899,
  `TalesForge.Game.Chronicle.Layers`): base, place, visible things and NPCs,
  then state layers from facts. `character` is the player character the
  commands are for: `actor` itself for a player, the player character the
  NPC speaks to for an NPC. Moves that depend on what the character was
  offered read it: `offer_lead <hook>` is removed once `character` was
  offered the hook.
  """
  @spec allowed([Facts.row()], String.t(), String.t() | nil) :: [Facts.allowed()]
  def allowed(rows, actor, character \\ nil),
    do: rows |> Layers.Stack.of(actor, character) |> Layers.merge()

  @typedoc "Jev's menu for free text (`TalesForge.Game.Chronicle.Allowed.Menu`)."
  @type menu :: Menu.t()

  @doc """
  Every command that `actor` can name, as a menu for Jev's slot questions
  (#915, #977). The verbs are the grammars of the command modules of
  `Commands.all/0`. Each slot type gets one list of options: the items of the
  chronicle (and "1 copper" when a verb takes coins), the people here, the
  hooks and the places. The lists add up instead of multiplying, so a busy
  scene stays far under the 254 options of one Jev question. The menu also
  holds commands that the engine refuses, so the engine decides and Jev only
  reads the words. `/accept` and `/decline` are in it only while an offer to
  `actor` is open (the two-step rule). An NPC move `offer_lead <hook>` is in
  it only while it is an allowed move for `actor` and `character` (the merged
  layers). The fallback `person` is the seller of the open offer, else the
  one other person here, else nil.
  """
  @spec commands([Facts.row()], String.t(), String.t() | nil) :: menu()
  def commands(rows, actor, character \\ nil),
    do: Menu.of(rows, actor, offerable(rows, actor, character))

  @doc """
  The hooks of the `offer_lead` commands of `actor` for the player
  `character`: the merge of the layers (`allowed/3`), the one place of the
  "already offered" rule.
  """
  @spec offerable([Facts.row()], String.t(), String.t() | nil) :: [String.t()]
  def offerable(rows, actor, character),
    do: rows |> allowed(actor, character) |> Layers.Hooks.offerable()
end
