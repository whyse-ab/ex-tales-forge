defmodule TalesForge.Game.Chronicle.Allowed do
  @moduledoc """
  Issue #922 (decision 0025): the commands a character can use now
  (for the slash chips of #916) and every command it can name
  (for Jev, #915), read from the chronicle. Pure.

  `allowed/3` gives the commands with their valid targets, as merged layers (#899). `commands/3`
  gives every command that the actor can name, generated from the grammars of
  the command modules (#937).
  """

  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Layers
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Places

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

  @doc """
  Every command that `actor` can name, for Jev to pick from (#915). The
  catalogue is generated: each command module of `Commands.all/0` gives its
  grammar, and the grammar is filled with the items and hooks of the
  chronicle and the people here (#964: with every person of the world the
  list grew past the 254 options that one Jev pick takes). The
  list also holds commands that the engine refuses, so the engine decides and
  Jev only reads the words. A free text argument (`:words`) gets no slot:
  `/say to <person>` is one line for each person here, and the code adds the
  words (`TalesForge.Game.Chronicle.Commands.Say.with_words/2`). `/accept` and `/decline` are
  in it only while an offer to `actor` is open (the two-step rule). An NPC
  move `offer_lead <hook>` is in the list only while it is an allowed move
  for `actor` and `character` (the merged layers).
  """
  @spec commands([Facts.row()], String.t(), String.t() | nil) :: [String.t()]
  def commands(rows, actor, character \\ nil) do
    values = values(rows, actor, character)

    for command <- Commands.all(),
        grammar = command.grammar(),
        offered?(grammar, values),
        line <- lines(grammar, values),
        do: line
  end

  @doc """
  The hooks of the `offer_lead` commands of `actor` for the player
  `character`: the merge of the layers (`allowed/3`), the one place of the
  "already offered" rule.
  """
  @spec offerable([Facts.row()], String.t(), String.t() | nil) :: [String.t()]
  def offerable(rows, actor, character),
    do: rows |> allowed(actor, character) |> Layers.Hooks.offerable()

  # What the arguments of a grammar can be filled with.
  defp values(rows, actor, character) do
    %{
      items: Enum.map(Facts.items(rows), &Facts.name(rows, &1)),
      people: Enum.map(Facts.perceived(rows, actor).people, &Facts.word(rows, &1)),
      hooks: Enum.map(Hooks.hooks(rows), & &1.id),
      open_offer: Offers.open(rows, actor) != nil,
      offerable: offerable(rows, actor, character),
      places: Places.names(rows)
    }
  end

  defp offered?(%{needs: :open_offer}, values), do: values.open_offer
  defp offered?(_grammar, _values), do: true

  # The grammar with every combination of the values of its arguments. A
  # free text argument has no values: the line leaves it out.
  defp lines(grammar, values) do
    grammar.args
    |> Enum.reject(&(&1.type == :words))
    |> Enum.reduce([grammar.verb], fn arg, lines ->
      for line <- lines, value <- slot(grammar, arg, values), do: line <> phrase(arg, value)
    end)
  end

  defp phrase(%{prep: nil}, value), do: " " <> value
  defp phrase(%{prep: prep}, value), do: " #{prep} #{value}"

  defp slot(_grammar, %{type: :person}, values), do: values.people
  defp slot(_grammar, %{type: :place}, values), do: values.places
  defp slot(%{needs: :layers}, %{type: :hook}, values), do: values.offerable
  defp slot(_grammar, %{type: :hook}, values), do: values.hooks
  defp slot(_grammar, %{type: :item_or_coins}, values), do: values.items ++ ["1 copper"]
  defp slot(_grammar, %{type: _item}, values), do: values.items
end
