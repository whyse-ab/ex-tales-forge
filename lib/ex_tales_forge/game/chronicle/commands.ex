defmodule TalesForge.Game.Chronicle.Commands do
  @moduledoc """
  Issue #922 (decision 0025) and #937 (decision 0035): the slash commands of
  the chronicle (`TalesForge.Game.Chronicle`) and the engine-charged spend and
  earn.

  Each command is a module in this file: `Look`, `Leads`, `PickUp`, `Drop`,
  `Give`, `Buy`, `Sell`, `Offer`, `Accept`, `Decline`, `Ask`, `Say`,
  `OfferLead` and `Go`. `/go <place>` (alias `/walk`, #947) moves the actor
  to a place: it checks the route on the `place` facts, books a `move` fact
  and an `at` fact, and costs the travel ticks of the route. `/say <words>
  [to <person>]` (#964, decision 0046) books a `said` fact; the listener
  answers in a turn.
  A command module has three functions
  (`TalesForge.Game.Chronicle.Commands.Grammar`):

    * `grammar/0`: the verb, its arguments, the preposition before each
      argument, and one line of help.
    * `parse/1`: the words of the input, read with the grammar.
    * `run/3`: the check of the command against the facts. It returns the
      facts to book and the reply, or the refusal reason.

  `all/0` is the one registry. `parse/1` asks each module in turn. The
  parser, the slash chips and Jev's catalogue all read the grammars of the
  registry. A known verb with a missing or unclear argument gives a clarify
  reason (`{:clarify, %{verb, argument, problem, given}}`). It books nothing
  and uses no tick. Pure: nothing here writes.
  """

  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.World.Prices

  @commands [
    __MODULE__.Look,
    __MODULE__.Leads,
    __MODULE__.PickUp,
    __MODULE__.Drop,
    __MODULE__.Offer,
    __MODULE__.Give,
    __MODULE__.Buy,
    __MODULE__.Sell,
    __MODULE__.Accept,
    __MODULE__.Decline,
    __MODULE__.OfferLead,
    __MODULE__.Ask,
    __MODULE__.Say,
    __MODULE__.Go
  ]

  @doc """
  The command modules, in the order of Jev's catalogue. A test adds a
  module with `config :ex_tales_forge, :extra_chronicle_commands, [module]`.
  """
  @spec all() :: [module()]
  def all, do: @commands ++ Application.get_env(:ex_tales_forge, :extra_chronicle_commands, [])

  @doc """
  The reply and the new chronicle rows for `result`, the check of the input
  `input` of `actor` on `rows`: the facts at the next tick, or one
  `chronicle.refusal` row at this tick.
  """
  @spec booked([Facts.row()], {String.t() | nil, String.t()}, term()) :: {term(), [Facts.row()]}
  def booked(rows, who, {kind, facts, reply}), do: booked(rows, who, {kind, facts, reply, 1})

  # A command gives its tick cost (#947): a move costs the travel ticks of
  # its route. Every booked command uses at least 1 chronicle tick. A
  # `:said` outcome books its fact first, and the listener answers in a
  # turn (#964).
  def booked(rows, {actor, _input}, {kind, facts, reply, cost}) do
    tick = Facts.tick(rows) + max(cost, 1)

    {{kind, reply},
     Enum.map(facts, &%{kind: "chronicle.fact", tick: tick, actor: actor, payload: &1})}
  end

  def booked(rows, {actor, input}, {:refused, reason}) do
    refusal = %{
      kind: "chronicle.refusal",
      tick: Facts.tick(rows),
      actor: actor,
      payload: %{"actor" => actor, "input" => input, "reason" => reason}
    }

    {{:refused, "The engine refuses: #{reason}."}, [refusal]}
  end

  # The NPC answers an ask in a turn: nothing is booked here.
  def booked(_rows, _who, {:ask, _args} = ask), do: {ask, []}

  @doc """
  The command of a slash input: `{:ok, {module, args}}`, `{:clarify, reason}`
  for a known verb with a missing or unclear argument, or `:error`. A leading
  `'` is a shortcut for `/say` (#964): `'Hello` is `/say Hello`.
  """
  @spec parse(String.t()) :: {:ok, {module(), map()}} | {:clarify, map()} | :error
  def parse("'" <> words), do: parse("/say " <> words)

  def parse(input) do
    words = String.split(input)

    Enum.find_value(all(), :error, fn command ->
      case command.parse(words) do
        :error -> nil
        {:ok, args} -> {:ok, {command, args}}
        clarify -> clarify
      end
    end)
  end

  @doc "The engine pays `copper` to `actor` from outside the chronicle's purses, for example a wage."
  @spec earn([Facts.row()], {String.t(), integer(), String.t() | nil}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def earn(rows, {actor, copper, why}) when is_integer(copper) and copper > 0 do
    fact = %{"fact" => "earn", "who" => actor, "copper" => copper, "why" => why}

    {:ok, [fact, Checks.purse_fact(actor, Checks.change(Facts.purse(rows, actor), copper))],
     "You earn #{Prices.money(copper)}#{if why, do: " for #{why}", else: ""}."}
  end

  def earn(_rows, _earning), do: {:refused, "the pay is not a positive amount"}

  @doc "The engine charges `copper` to `actor`, paid to `payee` when there is one."
  @spec spend([Facts.row()], {String.t(), integer(), String.t() | nil, String.t() | nil}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def spend(rows, {actor, copper, payee, why}) do
    with true <- is_integer(copper) and copper > 0,
         :ok <- Checks.coin(rows, {actor, copper}, "you have too little coin") do
      paid =
        if payee,
          do: Checks.pay(rows, {actor, payee}, copper),
          else: [Checks.purse_fact(actor, Checks.change(Facts.purse(rows, actor), -copper))]

      fact = %{"fact" => "spend", "who" => actor, "to" => payee, "copper" => copper, "why" => why}

      {:ok, [fact | paid],
       "You pay #{Prices.money(copper)}#{if why, do: " for #{why}", else: ""}."}
    else
      false -> {:refused, "the cost is not a positive amount"}
      refused -> refused
    end
  end

  defmodule Leads do
    @moduledoc "`/leads`: the hooks the actor was offered, read from the `hook.offered` facts. Books nothing."

    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Hooks

    @behaviour Grammar

    @impl true
    def grammar, do: Grammar.new("/leads", "See the leads you were offered.", [])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(rows, actor, _args) do
      case Hooks.leads(rows, actor) do
        [] -> {:ok, [], "You have no leads yet."}
        leads -> {:ok, [], "Your leads: " <> Enum.map_join(leads, " ", &"- #{&1.text}")}
      end
    end
  end

  defmodule PickUp do
    @moduledoc "`/pick up <item>`: the actor takes items from the ground or from an open container here (#990)."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Containers
    alias TalesForge.Game.Chronicle.Containers.Take
    alias TalesForge.Game.Chronicle.Facts

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Grammar.new("/pick up", "Pick up an item from the ground or an open container here.", [
          Grammar.arg(:item, :count_and_item)
        ])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(rows, actor, %{item: {want, word}}) do
      seen = Facts.perceived(rows, actor).items

      case Facts.resolve(rows, seen, word) do
        nil -> not_seen(rows, actor, word)
        item -> take(rows, actor, {item, want})
      end
    end

    defp take(rows, actor, {item, want}) do
      holder = Take.takeable(rows, actor, item)

      with :ok <- unowned(rows, actor, holder),
           {:ok, n} <- Checks.amount(rows, {item, holder, want}) do
        {:ok, Checks.move(rows, {item, n}, {holder, actor}),
         "You pick up #{Checks.what(rows, {item, n}, want)}#{from(rows, holder)}."}
      end
    end

    # A seller's stock and what another person carries are refused (#997).
    defp unowned(rows, actor, holder) do
      case Take.owner(rows, actor, holder) do
        nil ->
          :ok

        owner ->
          {:refused,
           "that is #{Facts.name(rows, owner)}'s; ask #{Facts.name(rows, owner)} for it"}
      end
    end

    defp from(rows, holder) do
      if Containers.container?(rows, holder),
        do: " from the #{Facts.name(rows, holder)}",
        else: ""
    end

    # An item in a closed container here is refused with the reason.
    defp not_seen(rows, actor, word) do
      case Take.closed_holder(rows, actor, word) do
        nil -> {:refused, "you see no #{word} here"}
        container -> {:refused, "the #{Facts.name(rows, container)} is closed"}
      end
    end
  end

  defmodule Drop do
    @moduledoc "`/drop <item>`: the actor puts items on the ground here."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Grammar.new("/drop", "Drop an item you carry on the ground.", [
          Grammar.arg(:item, :count_and_item)
        ])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(rows, actor, %{item: {want, word}}) do
      with {:ok, item, n} <- Checks.carried(rows, actor, {word, want}) do
        ground = Facts.place(rows, actor)

        {:ok, Checks.move(rows, {item, n}, {actor, ground}),
         "You drop #{Checks.what(rows, {item, n}, want)}."}
      end
    end
  end

  defmodule Offer do
    @moduledoc "`/offer <item>`: the seller offers goods to the one person here, at the price."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Grammar.new("/offer", "Offer an item you sell at its price.", [
          Grammar.arg(:item, :count_and_item)
        ])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    # An offer with no number is for one (decision 0028).
    @impl true
    def run(rows, seller, %{item: {want, word}}) do
      with {:ok, item} <- Checks.stocked(rows, seller, word),
           {:ok, n} <- Checks.stock(rows, seller, {item, Checks.one(want)}),
           price = Facts.price(rows, seller, item),
           :ok <- Checks.priced(rows, {seller, item}, price) do
        copper = price * n
        offer = offer_fact(rows, seller, {item, n, copper})

        {:ok, [offer],
         "#{Facts.name(rows, seller)} offers #{Checks.some(rows, item, n)} for #{copper} copper."}
      end
    end

    # The offer goes to the one other person here, or to nobody when more are here.
    defp offer_fact(rows, seller, {item, n, copper}) do
      to =
        case Facts.perceived(rows, seller).people do
          [one] -> one
          _none_or_many -> nil
        end

      %{
        "fact" => "offer",
        "seller" => seller,
        "to" => to,
        "item" => item,
        "quantity" => n,
        "copper" => copper
      }
    end
  end

  defmodule Give do
    @moduledoc "`/give <item> to <person>` and `/give <amount> to <person>`: items and coins."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts
    alias TalesForge.World.Prices

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Grammar.new("/give", "Give an item or coins to a person here.", [
          Grammar.arg(:item, :item_or_coins),
          Grammar.arg(:person, :person, prep: "to")
        ])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(rows, actor, %{item: {:coins, copper}, person: person_word}) do
      with {:ok, person} <- Checks.person(rows, actor, person_word),
           :ok <- Checks.coin(rows, {actor, copper}, "you have too little coin") do
        {:ok, Checks.pay(rows, {actor, person}, copper),
         "You give #{Prices.money(copper)} to #{Facts.name(rows, person)}."}
      end
    end

    def run(rows, actor, %{item: {want, word}, person: person_word}) do
      with {:ok, person} <- Checks.person(rows, actor, person_word),
           {:ok, item, n} <- Checks.carried(rows, actor, {word, want}) do
        facts = Checks.move(rows, {item, n}, {actor, person})
        {:ok, facts, "You give #{Checks.some(rows, item, n)} to #{Facts.name(rows, person)}."}
      end
    end
  end

  defmodule Buy do
    @moduledoc "`/buy <item> from <person>`: the actor buys at the price of the seller."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Grammar.new("/buy", "Buy an item from a person here.", [
          Grammar.arg(:item, :count_and_item),
          Grammar.arg(:person, :person, prep: "from")
        ])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    # A buy with no number is for one (decision 0028): a seller's stock is
    # not the buyer's stack.
    @impl true
    def run(rows, actor, %{item: {want, word}, person: npc_word}) do
      with {:ok, npc} <- Checks.person(rows, actor, npc_word),
           {:ok, item} <- Checks.stocked(rows, npc, word),
           {:ok, n} <- Checks.stock(rows, npc, {item, Checks.one(want)}) do
        bought(rows, actor, {npc, item, n})
      end
    end

    defp bought(rows, actor, {npc, item, n}) do
      price = Facts.price(rows, npc, item)

      with :ok <- Checks.priced(rows, {npc, item}, price),
           :ok <- Checks.coin(rows, {actor, price * n}, "you have too little coin") do
        to = if Facts.served?(rows, npc, item), do: "gone", else: actor

        facts =
          Checks.move(rows, {item, n}, {Facts.stock_holder(rows, npc), to}) ++
            Checks.pay(rows, {actor, npc}, price * n)

        {:ok, facts,
         "You buy #{Checks.some(rows, item, n)} from #{Facts.name(rows, npc)} for #{price * n} copper."}
      end
    end
  end

  defmodule Sell do
    @moduledoc "`/sell <item> to <person>`: the actor sells a carried item to a buyer."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Grammar.new("/sell", "Sell an item you carry to a person here.", [
          Grammar.arg(:item, :count_and_item),
          Grammar.arg(:person, :person, prep: "to")
        ])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(rows, actor, %{item: {want, word}, person: npc_word}) do
      with {:ok, npc} <- Checks.person(rows, actor, npc_word),
           {:ok, item, n} <- Checks.carried(rows, actor, {word, want}),
           :ok <- buys(rows, npc, item) do
        sold(rows, actor, {npc, item, n})
      end
    end

    defp buys(rows, npc, item) do
      if Facts.buys?(rows, npc, item),
        do: :ok,
        else: {:refused, "#{Facts.name(rows, npc)} does not buy #{Facts.name(rows, item)}"}
    end

    defp sold(rows, actor, {npc, item, n}) do
      price = Facts.sale_price(rows, npc, item)

      with :ok <- Checks.priced(rows, {npc, item}, price),
           :ok <-
             Checks.coin(rows, {npc, price * n}, "#{Facts.name(rows, npc)} has too little coin") do
        facts =
          Checks.move(rows, {item, n}, {actor, Facts.stock_holder(rows, npc)}) ++
            Checks.pay(rows, {npc, actor}, price * n)

        {:ok, facts,
         "You sell #{Checks.some(rows, item, n)} to #{Facts.name(rows, npc)} for #{price * n} copper."}
      end
    end
  end

  defmodule Accept do
    @moduledoc "`/accept`: the actor buys the goods of the open offer (the checks of a buy)."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Map.put(Grammar.new("/accept", "Accept the offer made to you.", []), :needs, :open_offer)

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(rows, buyer, _args) do
      with {:ok, offer} <- Checks.open_offer(rows, buyer), do: accept(rows, buyer, offer)
    end

    defp accept(rows, buyer, offer) do
      %{seller: seller, item: item, quantity: n, copper: copper} = offer

      with {:ok, ^n} <- Checks.stock(rows, seller, {item, n}),
           :ok <- Checks.coin(rows, {buyer, copper}, "you have too little coin") do
        to = if Facts.served?(rows, seller, item), do: "gone", else: buyer

        facts =
          Checks.move(rows, {item, n}, {Facts.stock_holder(rows, seller), to}) ++
            Checks.pay(rows, {buyer, seller}, copper)

        {:ok, [Checks.close_offer(offer) | facts],
         "You buy #{Checks.some(rows, item, n)} from #{Facts.name(rows, seller)} for #{copper} copper."}
      else
        {:ok, _less} ->
          {:refused, "#{Facts.name(rows, seller)} has no #{Facts.name(rows, item)}"}

        refused ->
          refused
      end
    end
  end

  defmodule Decline do
    @moduledoc "`/decline`: the actor turns the open offer down."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Map.put(
          Grammar.new("/decline", "Turn the offer made to you down.", []),
          :needs,
          :open_offer
        )

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(rows, actor, _args) do
      with {:ok, offer} <- Checks.open_offer(rows, actor) do
        {:ok, [Checks.close_offer(offer)],
         "You decline the #{Facts.name(rows, offer.item)} from #{Facts.name(rows, offer.seller)}."}
      end
    end
  end

  defmodule Ask do
    @moduledoc """
    `/ask <person> about <hook>` (#899). The NPC answers in a turn, so the
    engine books nothing here: `run/3` hands the ask back.
    """

    alias TalesForge.Game.Chronicle.Commands.Grammar

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Grammar.new("/ask", "Ask a person here about a lead.", [
          Grammar.arg(:person, :person),
          Grammar.arg(:hook, :hook, prep: "about")
        ])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(_rows, _actor, args), do: {:ask, args}
  end

  defmodule OfferLead do
    @moduledoc """
    The NPC move `offer_lead <hook>` (no leading `/`): the NPC offers a hook
    it knows to the player `character`. The hook must be in `offerable`,
    the `offer_lead` targets of the merged layers of allowed commands
    (`TalesForge.Game.Chronicle.Layers.Hooks.offerable/1`). The engine books
    `hook.offered`.
    """

    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts
    alias TalesForge.Game.Chronicle.Hooks

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Map.put(
          Grammar.new("offer_lead", "Offer a lead you know to the player.", [
            Grammar.arg(:hook, :hook)
          ]),
          :needs,
          :layers
        )

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(rows, actor, %{hook: hook, character: character, offerable: offerable}) do
      cond do
        hook not in Hooks.known(rows, actor) ->
          {:refused, "#{Facts.name(rows, actor)} does not know the lead #{hook}"}

        hook not in offerable ->
          {:refused, "#{Facts.name(rows, character)} was already offered the lead #{hook}"}

        true ->
          fact = %{
            "fact" => "hook.offered",
            "character" => character,
            "hook" => hook,
            "npc" => actor
          }

          {:ok, [fact], "#{Facts.name(rows, actor)} offers the lead #{hook}."}
      end
    end
  end
end
