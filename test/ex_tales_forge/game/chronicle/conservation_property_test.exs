defmodule TalesForge.Game.Chronicle.ConservationPropertyTest do
  # Issue #1286: random sequences of Chronicle commands on a small synthetic
  # world keep coins and items, keep open offers sound, and replay the same.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers

  @player "rowan"
  @characters ~w(rowan sable wren)
  @others ~w(sable wren)
  @places ~w(mill yard)
  @items ~w(loaf rope)

  @world [
    %{"fact" => "place", "id" => "mill", "name" => "Mill", "exits" => ["yard"]},
    %{"fact" => "place", "id" => "yard", "name" => "Yard", "exits" => ["mill"]},
    %{"fact" => "thing", "id" => "rowan", "name" => "Rowan", "kind" => "person"},
    %{"fact" => "thing", "id" => "sable", "name" => "Sable", "kind" => "person"},
    %{"fact" => "thing", "id" => "wren", "name" => "Wren", "kind" => "person"},
    %{"fact" => "thing", "id" => "loaf", "name" => "loaf", "kind" => "item", "copper_value" => 2},
    %{"fact" => "thing", "id" => "rope", "name" => "rope", "kind" => "item", "copper_value" => 4},
    %{"fact" => "at", "thing" => "rowan", "place" => "mill"},
    %{"fact" => "at", "thing" => "sable", "place" => "mill"},
    %{"fact" => "at", "thing" => "wren", "place" => "yard"},
    %{"fact" => "at", "thing" => "loaf", "place" => "sable", "quantity" => 4},
    %{"fact" => "at", "thing" => "loaf", "place" => "wren", "quantity" => 2},
    %{"fact" => "at", "thing" => "loaf", "place" => "yard", "quantity" => 1},
    %{"fact" => "at", "thing" => "rope", "place" => "rowan", "quantity" => 2},
    %{"fact" => "at", "thing" => "rope", "place" => "mill", "quantity" => 1},
    %{"fact" => "purse", "who" => "rowan", "copper" => 40},
    %{"fact" => "purse", "who" => "sable", "copper" => 30},
    %{"fact" => "purse", "who" => "wren", "copper" => 15},
    %{"fact" => "price", "seller" => "sable", "item" => "loaf", "copper" => 3},
    %{"fact" => "price", "seller" => "sable", "item" => "rope", "copper" => 5},
    %{"fact" => "price", "seller" => "wren", "item" => "loaf", "copper" => 4}
  ]

  defp start_rows,
    do: Enum.map(@world, &%{kind: "chronicle.fact", tick: 0, actor: nil, payload: &1})

  # One generated step: {kind, character, words}. The words are a slash line.
  defp step do
    item = member_of(@items)
    other = member_of(@others)
    count = member_of([1, 2, :all])

    one_of([
      tuple({constant(:buy), constant(@player), bind(item, &constant("/buy #{&1}"))}),
      tuple(
        {constant(:buy), constant(@player),
         bind({item, other}, fn {i, o} -> constant("/buy #{i} from #{o}") end)}
      ),
      tuple(
        {constant(:sell), constant(@player),
         bind({item, other, count}, fn {i, o, n} ->
           constant("/sell #{amount(n)} #{i} to #{o}")
         end)}
      ),
      tuple(
        {constant(:give), constant(@player),
         bind({item, other, count}, fn {i, o, n} ->
           constant("/give #{amount(n)} #{i} to #{o}")
         end)}
      ),
      tuple(
        {constant(:give_coins), constant(@player),
         bind({other, integer(1..12)}, fn {o, c} -> constant("/give #{c} copper to #{o}") end)}
      ),
      tuple(
        {constant(:drop), constant(@player),
         bind({item, count}, fn {i, n} -> constant("/drop #{amount(n)} #{i}") end)}
      ),
      tuple(
        {constant(:pick_up), constant(@player),
         bind({item, count}, fn {i, n} -> constant("/pick up #{amount(n)} #{i}") end)}
      ),
      tuple({constant(:accept), constant(@player), constant("/accept")}),
      tuple({constant(:decline), constant(@player), constant("/decline")}),
      tuple({constant(:go), constant(@player), bind(member_of(@places), &constant("/go #{&1}"))}),
      tuple(
        {constant(:offer), other,
         bind({item, integer(1..2)}, fn {i, n} -> constant("/offer #{n} #{i}") end)}
      ),
      tuple({constant(:leave), other, bind(member_of(@places), &constant("/go #{&1}"))})
    ])
  end

  defp amount(:all), do: ""
  defp amount(n), do: Integer.to_string(n)

  defp sequence, do: list_of(step(), min_length: 5, max_length: 25)

  # Runs one step on rows and appends the booked rows. Returns the reply and the rows.
  defp run(rows, {_kind, character, input}) do
    case Commands.parse({rows, character}, input) do
      {:ok, command} ->
        {reply, new} = Commands.run(rows, command)
        {reply, rows ++ new}

      _clarify_or_error ->
        {nil, rows}
    end
  end

  defp play(rows, steps),
    do: Enum.reduce(steps, rows, fn step, acc -> elem(run(acc, step), 1) end)

  defp coins(rows), do: Map.new(@characters, &{&1, Facts.purse(rows, &1)})

  defp stacks(rows) do
    holders = @characters ++ @places

    for item <- @items, holder <- holders, into: %{} do
      {{item, holder}, Facts.quantity(rows, item, holder)}
    end
  end

  defp totals(rows), do: {coins(rows), stacks(rows)}

  defp check_coins(rows, start) do
    now = coins(rows)

    assert Enum.sum(Map.values(now)) == Enum.sum(Map.values(start)),
           "coin total changed: #{inspect(now)}"

    for {who, copper} <- now, do: assert(copper >= 0, "#{who} has #{copper} copper")
  end

  defp item_total(stacks, item) do
    stacks
    |> Enum.filter(fn {{i, _holder}, _q} -> i == item end)
    |> Enum.map(&elem(&1, 1))
    |> Enum.sum()
  end

  defp check_items(rows, start) do
    now = stacks(rows)

    for item <- @items do
      assert item_total(now, item) == item_total(start, item),
             "#{item} total changed: #{inspect(now)}"
    end

    for {{item, holder}, q} <- now, do: assert(q >= 0, "#{holder} holds #{q} #{item}")
  end

  defp check_offer(rows) do
    case Offers.open(rows, @player) do
      nil ->
        :ok

      offer ->
        assert Facts.place(rows, offer.seller) == Facts.place(rows, @player),
               "open offer from #{offer.seller} who is not with the player"

        held = Facts.quantity(rows, offer.item, Facts.stock_holder(rows, offer.seller))

        assert held >= offer.quantity,
               "open offer of #{offer.quantity} #{offer.item}, seller holds #{held}"
    end
  end

  # Settling, declining, or either party moving or leaving clears the offer.
  defp check_cleared(before, {step, reply}, after_rows) do
    {kind, character, _input} = step

    moved? =
      kind in [:go, :leave] and
        Facts.place(before, character) != Facts.place(after_rows, character)

    party? = character == @player or match?(%{seller: ^character}, Offers.open(before, @player))
    settled? = kind in [:accept, :decline] or (kind == :buy and settled_buy?(before, reply))

    if Offers.open(before, @player) != nil and ok?(reply) and (settled? or (moved? and party?)) do
      assert Offers.open(after_rows, @player) == nil,
             "#{inspect(step)} left the offer open"
    end
  end

  # A buy settles the offer only when it buys the offered item from its seller (decision 0081).
  defp settled_buy?(before, {:ok, line}) do
    case Offers.open(before, @player) do
      nil -> false
      offer -> settled_line?(before, offer, line)
    end
  end

  defp settled_buy?(_before, _reply), do: false

  defp settled_line?(before, offer, line) do
    String.contains?(line, "from #{Facts.name(before, offer.seller)}") and
      String.contains?(line, Facts.name(before, offer.item))
  end

  defp ok?({kind, _reply}), do: kind == :ok
  defp ok?(_reply), do: false

  property "coins and items are conserved, offers stay sound, and replay is deterministic" do
    start = start_rows()
    start_coins = coins(start)
    start_stacks = stacks(start)

    check all(steps <- sequence(), max_runs: 200) do
      Enum.reduce(steps, start, fn step, rows ->
        {reply, next} = run(rows, step)
        check_coins(next, start_coins)
        check_items(next, start_stacks)
        check_offer(next)
        check_cleared(rows, {step, reply}, next)
        next
      end)

      assert totals(play(start, steps)) == totals(play(start, steps))
    end
  end
end
