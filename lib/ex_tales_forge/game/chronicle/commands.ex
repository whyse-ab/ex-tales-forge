defmodule TalesForge.Game.Chronicle.Commands do
  @moduledoc """
  Issue #922 (decision 0025) and #937 (decision 0035): the slash commands of
  the chronicle (`TalesForge.Game.Chronicle`) and the engine-charged spend and
  earn.

  Each command is a module: `Look`, `Leads`, `Skills`, `PickUp`, `Pick`,
  `Drop`, `Give`, `Buy`, `Sell`, `Offer`, `Accept`, `Decline`, `Ask`, `Say`,
  `OfferLead` and `Go`. `/go <place>` (alias `/walk`, #947) moves the actor
  to a place: it checks the route on the `place` facts, books a `move` fact
  and an `at` fact, and costs the travel ticks of the route. `/say <words>
  [to <person>]` (#964, decision 0046) books a `said` fact; the listener
  answers in a turn. `/pick` (#980) is offered only by a smart object here
  (`TalesForge.Game.Chronicle.Objects`).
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

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.World

  @commands [
    __MODULE__.Look,
    __MODULE__.Leads,
    __MODULE__.Skills,
    __MODULE__.PickUp,
    __MODULE__.Pick,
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

  @doc "The command module of the verb `verb`, or nil."
  @spec module(atom() | nil) :: module() | nil
  def module(verb), do: Enum.find(all(), &(Command.verb(&1.grammar().verb) == verb))

  @doc """
  The reply and the new chronicle rows for `result`, the check of the input
  `input` of `actor` on `rows`: the facts at the next tick, or one
  `chronicle.refusal` row at this tick. A refusal replies its plain reason
  (#1015); the story never shows it, the narration tells it in the world.
  """
  @spec booked([Facts.row()], {String.t() | nil, String.t()} | Command.t(), term()) ::
          {term(), [Facts.row()]}
  def booked(rows, who, {kind, facts, reply}), do: booked(rows, who, {kind, facts, reply, 1})

  # A command gives its tick cost (#947): a move costs the travel ticks of
  # its route. Every booked command uses at least 1 chronicle tick. A
  # `:said` outcome books its fact first, and the listener answers in a
  # turn (#964).
  def booked(rows, %Command{actor: actor, input: input}, result),
    do: booked(rows, {actor, input}, result)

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

    {{:refused, reason}, [refusal]}
  end

  # The NPC answers an ask in a turn: nothing is booked here.
  def booked(_rows, _who, {:ask, _args} = ask), do: {ask, []}

  @doc """
  The `Command` of the slash `input` of `actor` on `rows`
  (`{rows, actor}`): `{:ok, %Command{}}`, `{:clarify, reason}` for a known
  verb with a missing or unclear argument, or `:error`. A leading `'` is a
  shortcut for `/say` (#964): `'Hello` is `/say Hello`. The slots hold the
  ids of things in the world (`TalesForge.Game.Chronicle.Command`).
  """
  @spec parse({[Facts.row()], String.t()}, String.t()) ::
          {:ok, Command.t()} | {:clarify, map()} | :error
  def parse(who, "'" <> words), do: parse(who, "/say " <> words)

  def parse({rows, actor}, input) do
    words = String.split(input)

    Enum.find_value(all(), :error, fn command ->
      case command.parse(words) do
        :error -> nil
        {:ok, args} -> __MODULE__.Seller.fill(rows, build({rows, actor}, command, {args, input}))
        clarify -> clarify
      end
    end)
  end

  defp build(who, module, {args, input}),
    do: Command.new(who, module.grammar(), {args, input})

  @doc """
  Runs the `command` of its actor on `rows` and books the result
  (`booked/3`): `{reply, new_rows}`.
  """
  @spec run([Facts.row()], Command.t()) :: {term(), [Facts.row()]}
  def run(rows, %Command{verb: verb, actor: actor} = command) do
    case module(verb) do
      nil -> booked(rows, command, {:refused, "unknown command"})
      module -> booked(rows, command, module.run(rows, actor, command))
    end
  end

  @doc "The engine pays `copper` to `actor` from outside the chronicle's purses, for example a wage."
  @spec earn([Facts.row()], {String.t(), integer(), String.t() | nil}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def earn(rows, {actor, copper, why}) when is_integer(copper) and copper > 0 do
    fact = %{"fact" => "earn", "who" => actor, "copper" => copper, "why" => why}

    {:ok, [fact, Checks.purse_fact(actor, Checks.change(Facts.purse(rows, actor), copper))],
     "You earn #{World.money(copper)}#{for_why(why)}."}
  end

  def earn(_rows, _earning), do: {:refused, "the pay is not a positive amount"}

  @doc "The engine charges `copper` to `actor`, paid to `payee` when there is one."
  @spec spend([Facts.row()], {String.t(), integer(), String.t() | nil, String.t() | nil}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def spend(_rows, {_actor, copper, _payee, _why}) when not is_integer(copper) or copper <= 0,
    do: {:refused, "the cost is not a positive amount"}

  def spend(rows, {actor, copper, payee, why}) do
    with :ok <- Checks.coin(rows, {actor, copper}, "you have too little coin") do
      fact = %{"fact" => "spend", "who" => actor, "to" => payee, "copper" => copper, "why" => why}

      {:ok, [fact | paid(rows, {actor, payee}, copper)],
       "You pay #{World.money(copper)}#{for_why(why)}."}
    end
  end

  # With no payee, the coins leave the chronicle's purses.
  defp paid(rows, {actor, nil}, copper),
    do: [Checks.purse_fact(actor, Checks.change(Facts.purse(rows, actor), -copper))]

  defp paid(rows, who, copper), do: Checks.pay(rows, who, copper)

  defp for_why(nil), do: ""
  defp for_why(why), do: " for #{why}"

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

  defmodule Drop do
    @moduledoc "`/drop <item>`: the actor puts items on the ground here."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Exchange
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
    def run(rows, actor, %Command{what: {want, _item}} = command) do
      with {:ok, item, n} <- Checks.carried(rows, actor, command) do
        ground = Facts.place(rows, actor)

        exchange = %Exchange{
          holder_a: actor,
          out_a: %{items: %{item => n}},
          holder_b: ground,
          out_b: %{}
        }

        with {:ok, facts} <- Exchange.commit(rows, actor, exchange) do
          {:ok, facts, "You drop #{Checks.what(rows, {item, n}, want)}."}
        end
      end
    end
  end

  defmodule Offer do
    @moduledoc "`/offer <item>`: the seller offers goods to the one person here, at the price."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts
    alias TalesForge.Game.Chronicle.Pricing
    alias TalesForge.World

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
    def run(rows, seller, %Command{what: {want, _item}} = command) do
      to = single_listener(rows, seller)

      with {:ok, item} <- Checks.stocked(rows, seller, command),
           {:ok, n} <- Checks.stock(rows, seller, {item, Checks.one(want)}),
           price = offer_price(rows, {seller, to}, item),
           :ok <- Checks.priced(rows, {seller, item}, price) do
        copper = price * n

        offer = %{
          "fact" => "offer",
          "seller" => seller,
          "to" => to,
          "item" => item,
          "quantity" => n,
          "copper" => copper
        }

        {:ok, [offer],
         "#{Facts.name(rows, seller)} offers #{Checks.some(rows, item, n)} for #{World.money(copper)}."}
      end
    end

    defp single_listener(rows, seller) do
      case Facts.perceived(rows, seller).people do
        [one] -> one
        _none_or_many -> nil
      end
    end

    defp offer_price(rows, {seller, nil}, item), do: Facts.price(rows, seller, item)
    defp offer_price(rows, {seller, to}, item), do: Pricing.price(rows, {seller, to}, item)
  end

  defmodule Give do
    @moduledoc "`/give <item> to <person>` and `/give <amount> to <person>`: items and coins."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Exchange
    alias TalesForge.Game.Chronicle.Facts
    alias TalesForge.World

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
    def run(rows, actor, %Command{what: {:coins, copper}} = command) do
      with {:ok, person} <- Checks.person(rows, actor, command),
           exchange = %Exchange{
             holder_a: actor,
             out_a: %{coins: copper},
             holder_b: person,
             out_b: %{}
           },
           {:ok, facts} <- Exchange.commit(rows, actor, exchange) do
        {:ok, facts, "You give #{World.money(copper)} to #{Facts.name(rows, person)}."}
      end
    end

    def run(rows, actor, %Command{what: {_want, _item}} = command) do
      with {:ok, person} <- Checks.person(rows, actor, command),
           {:ok, item, n} <- Checks.carried(rows, actor, command) do
        exchange = %Exchange{
          holder_a: actor,
          out_a: %{items: %{item => n}},
          holder_b: person,
          out_b: %{}
        }

        with {:ok, facts} <- Exchange.commit(rows, actor, exchange) do
          {:ok, facts, "You give #{Checks.some(rows, item, n)} to #{Facts.name(rows, person)}."}
        end
      end
    end
  end

  defmodule Buy do
    @moduledoc """
    `/buy <item> [from <person>]`: the actor buys at the price of the seller.
    With no person named, the parse finds the seller
    (`TalesForge.Game.Chronicle.Commands.Seller`, decision 0082).
    """

    alias TalesForge.Game.Chronicle.Commands.Accept
    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Facts
    alias TalesForge.Game.Chronicle.Pricing

    @behaviour Grammar

    @impl true
    def grammar,
      do:
        Grammar.new("/buy", "Buy an item from a person here.", [
          Grammar.arg(:item, :count_and_item),
          Grammar.arg(:person, :person, prep: "from", optional: true)
        ])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    # A buy with no number is for one (decision 0028): a seller's stock is
    # not the buyer's stack.
    # A buy from the seller of the open offer settles that offer when it names
    # the offered item or no stocked item ("the room", decision 0081).
    @impl true
    def run(rows, actor, %Command{what: {want, _item}} = command) do
      with {:ok, npc} <- Checks.person(rows, actor, command) do
        stocked = Checks.stocked(rows, npc, command)

        case Checks.open_offer(rows, actor) do
          {:ok, %{seller: ^npc, item: item} = offer}
          when stocked == {:ok, item} or elem(stocked, 0) == :refused ->
            Accept.settle(rows, actor, offer)

          _no_offer ->
            buy(rows, actor, {npc, want, stocked})
        end
      end
    end

    defp buy(rows, actor, {npc, want, stocked}) do
      with {:ok, item} <- stocked,
           n = Checks.one(want),
           price = Pricing.price(rows, {npc, actor}, item),
           :ok <- Checks.priced(rows, {npc, item}, price),
           do: Accept.sale(rows, actor, {npc, item, n, price * n})
    end
  end

  defmodule Sell do
    @moduledoc "`/sell <item> to <person>`: the actor sells a carried item to a buyer."

    alias TalesForge.Game.Chronicle.Commands.Checks
    alias TalesForge.Game.Chronicle.Commands.Grammar
    alias TalesForge.Game.Chronicle.Exchange
    alias TalesForge.Game.Chronicle.Facts
    alias TalesForge.World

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
    def run(rows, actor, %Command{what: {_want, _item}} = command) do
      with {:ok, npc} <- Checks.person(rows, actor, command),
           {:ok, item, n} <- Checks.carried(rows, actor, command),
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
           exchange =
             %Exchange{
               holder_a: actor,
               out_a: %{items: %{item => n}},
               holder_b: Facts.stock_holder(rows, npc),
               out_b: %{coins: price * n}
             },
           {:ok, facts} <- Exchange.commit(rows, actor, exchange) do
        {:ok, facts,
         "You sell #{Checks.some(rows, item, n)} to #{Facts.name(rows, npc)} for #{World.money(price * n)}."}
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
    def run(_rows, _actor, %Command{} = command), do: {:ask, command}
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
    def run(rows, actor, %Command{about: hook, who: character, offerable: offerable}) do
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
