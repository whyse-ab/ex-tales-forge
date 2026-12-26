defmodule TalesForge.Game.Chronicle.Allowed.Menu do
  @moduledoc """
  Jev's menu for free text (#977, decision 0050): the grammars of the verbs
  offered now, the options of each slot question that an offered verb uses,
  and the person a verb falls back to when the text names nobody. Built by
  `TalesForge.Game.Chronicle.Allowed.commands/3`. Pure.
  """

  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Commands.PickUp.Many
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Objects
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Places
  alias TalesForge.Game.Rules.Movement

  @typedoc "The verbs, the options of each slot question, and the fallback person."
  @type t :: %{
          verbs: [Grammar.t()],
          slots: %{Grammar.slot() => [String.t()]},
          person: String.t() | nil
        }

  @doc """
  The menu of `actor` on `rows`. `offerable` are the hooks of the allowed
  `offer_lead` moves (the merged layers).
  """
  @spec of([Facts.row()], String.t(), [String.t()]) :: t()
  def of(rows, actor, offerable) do
    open = Offers.open(rows, actor)
    seen = Facts.perceived(rows, actor)

    values = %{
      items: Many.menu_items(rows, actor, seen.containers),
      people: Enum.map(seen.people, &Facts.word(rows, &1)),
      hooks: Enum.map(Hooks.hooks(rows), & &1.id),
      offerable: offerable,
      objects: Objects.verbs(rows, actor),
      places:
        Places.names(rows) ++
          if(Movement.way_out(Facts.world(rows), Facts.place(rows, actor)), do: ["out"], else: [])
    }

    verbs =
      for command <- Commands.all(),
          grammar = command.grammar(),
          offered?(grammar, open, values),
          do: grammar

    %{verbs: verbs, slots: slots(verbs, values), person: person(rows, open, seen.people)}
  end

  defp offered?(%{needs: :open_offer}, open, _values), do: open != nil
  defp offered?(%{needs: :layers}, _open, values), do: values.offerable != []
  defp offered?(%{needs: :object, verb: verb}, _open, values), do: verb in values.objects
  defp offered?(_grammar, _open, _values), do: true

  # The options of each slot question that an offered verb uses. The lists
  # add up instead of multiplying.
  defp slots(verbs, values) do
    for grammar <- verbs,
        arg <- grammar.args,
        slot = Grammar.slot(arg.type),
        slot != nil,
        opts = slot(grammar, arg, values),
        reduce: %{} do
      slots -> Map.update(slots, slot, opts, &Enum.uniq(&1 ++ opts))
    end
  end

  defp slot(_grammar, %{type: :person}, values), do: values.people
  defp slot(_grammar, %{type: :place}, values), do: values.places
  defp slot(%{needs: :layers}, %{type: :hook}, values), do: values.offerable
  defp slot(_grammar, %{type: :hook}, values), do: values.hooks
  defp slot(_grammar, %{type: :item_or_coins}, values), do: values.items ++ ["1 copper"]
  defp slot(_grammar, %{type: _item}, values), do: values.items

  # The person a verb falls back to when the text names nobody, from
  # structured state only (the call-type rule): the seller of the open
  # offer, else the one other person here.
  defp person(rows, %{seller: seller}, _here), do: Facts.word(rows, seller)
  defp person(rows, nil, [one]), do: Facts.word(rows, one)
  defp person(_rows, nil, _here), do: nil
end
