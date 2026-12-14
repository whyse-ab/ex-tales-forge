defmodule TalesForge.Game.Intent.Clarify do
  @moduledoc """
  When the player's intent is unclear, nothing moves and the person they
  address asks a short clarifying question in character, echoing the
  player's own words ("A meal? You hungry? Stew or bread and cheese?",
  "Yes to the ale, or the kindling?"). Fredrik's steer via Case on #478;
  `docs/design-trade-offers.md`.

  `decide/1` is pure. It reads Jev's confidence and candidate readings (the
  probabilities of its labels), with the open offer when one is in the
  context, and returns `:act` or `{:clarify, %Clarify{}}` with the
  candidates the question offers:

    1. **An open offer.** Jev answers it `accept`, `decline`, `other_offer`
       (something else offered in the narration) or `other`. Two or more
       plausible answers (each at least #{0.25}) where one is `accept`, or
       an `accept` below the goods threshold, clarify between them. A clear
       `accept` of an offer with options and no pick clarifies between the
       options. A clear `accept` (the buy) or `decline` acts.
    2. **The action read.** The band (`TalesForge.Game.Intent.Clarification.band/2`)
       clarifies below the threshold for its class (moving goods or coins
       needs more confidence than talk) or when two plausible readings play
       out differently; the candidates are those readings.
    3. **A buy that names nothing for sale.** A buy aimed at the seller
       ("I order a meal" with no kind target) whose words name no item of
       the seller's stock clarifies between the seller's priced stock.

  How hard the person works to understand comes from data she already has
  (`patience/1`, pure: her OCEAN agreeableness and conscientiousness, the
  Maslow level she lives at, and her mood): a patient one is `:helpful`
  (she echoes the player's words and offers the candidates); an impatient
  one is `:brusque` (a short brush-off: "Speak plainly or move on").
  Either way nothing moves. Jev only reports its
  confidence and candidates; it never picks the style.

  The game never reads the player's words for any of this: Jev does
  (`TalesForge.AI.Jev.Reading`). The words only go to the GM to echo.
  """

  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Intent.Clarification, as: IntentClarification
  alias TalesForge.Game.Trade.Inventory
  alias TalesForge.Game.Trade.Offer

  @plausible 0.25
  @max_candidates 4
  # The patience formula (`patience/1`): OCEAN weights, a trait's value when
  # none is authored, the shift for the Maslow level she lives at (a lower,
  # unmet need leaves less patience) and for her mood.
  @agreeableness_weight 0.6
  @conscientiousness_weight 0.4
  @default_trait 5
  @maslow_shift %{
    "physiological" => -4.0,
    "safety" => -2.0,
    "belonging" => 0.0,
    "esteem" => 0.5,
    "self_actualisation" => 1.0
  }
  # Moods are the NPC's state (pack and simulation vocabulary).
  @short_moods ~w(uneasy aggrieved angry annoyed irritated impatient hostile busy grim tired)
  @warm_moods ~w(cheerful friendly content happy pleased warm)
  # At or above this patience she helps; below it she brushes off.
  @helpful_from 5.0

  defstruct words: "", candidates: [], npc_id: nil, npc: nil, style: :helpful, buy: nil

  @typedoc """
  A clarifying question for the GM to voice: the player's `words`, the
  `candidates` it offers (short phrases), the person who asks (`npc_id`,
  `npc`), when known, and how (`style`). For an unclear buy, `buy` is the buy
  read: the board makes its priced goods the open offer, and nothing moves
  (#832, `TalesForge.Game.Resolution`).
  """
  @type style :: :helpful | :brusque
  @type t :: %__MODULE__{
          words: String.t(),
          candidates: [String.t()],
          npc_id: String.t() | nil,
          npc: String.t() | nil,
          style: style(),
          buy: SingleAction.t() | nil
        }

  defmodule Input do
    @moduledoc """
    What `TalesForge.Game.Intent.Clarify.decide/1` reads: Jev's `reading`, its
    target `candidates`, the intent `context` (with `"open_offer"` while
    one is open), the player's `words`, the action `band`, and the
    confidence a goods or coin move needs (`goods_min`).
    """
    defstruct reading: %{},
              candidates: [],
              context: %{},
              words: "",
              band: :act,
              goods_min: 0.70

    @typedoc "The input of a clarify decision."
    @type t :: %__MODULE__{
            reading: map(),
            candidates: [map()],
            context: map(),
            words: String.t(),
            band: atom(),
            goods_min: float()
          }
  end

  @doc """
  `:act`, or `{:clarify, clarify}` with the candidates to ask between.

      iex> alias TalesForge.Game.Intent.Clarify
      iex> offer = %{"giver" => "innkeep", "giver_name" => "Brenna Holt", "price" => 2, "options" => [],
      ...>   "item" => %{"id" => "ale_mug", "name" => "Ale"}}
      iex> reading = %{action: :speak, offer_answer: :accept, offer_pick: nil,
      ...>   probabilities: %{offer_answer: %{accept: 0.55, other_offer: 0.4, decline: 0.03, other: 0.02}}}
      iex> {:clarify, c} = Clarify.decide(%Clarify.Input{reading: reading, words: "Yes.", context: %{"open_offer" => offer}})
      iex> c.candidates
      ["yes to the open offer: Brenna Holt sells Ale for 2c", "something else offered in the last narration"]
      iex> Clarify.decide(%Clarify.Input{reading: %{reading | probabilities: %{offer_answer: %{accept: 0.97}}},
      ...>   words: "Yes.", context: %{"open_offer" => offer}})
      :act
  """
  @spec decide(Input.t()) :: :act | {:clarify, t()}
  def decide(%Input{} = input) do
    case offer_decision(input) do
      :none -> action_decision(input)
      decided -> decided
    end
  end

  @doc """
  The clarify as the player action carries it (`\"clarify\"`), with the
  unclear buy (`\"buy\"`) only when there is one.
  """
  @spec to_map(t()) :: map()
  def to_map(%__MODULE__{} = c) do
    map = %{
      "words" => c.words,
      "candidates" => c.candidates,
      "npc_id" => c.npc_id,
      "npc" => c.npc,
      "style" => Atom.to_string(c.style)
    }

    if c.buy, do: Map.put(map, "buy", SingleAction.encode(c.buy)), else: map
  end

  @doc """
  How the person asking works to understand: `:helpful` (echo the words,
  offer the candidates) at a patience (`patience/1`) of #{@helpful_from} or
  more, else `:brusque` (a short brush-off). Nobody known (the narrator)
  is helpful.

      iex> alias TalesForge.Game.Intent.Clarify
      iex> brenna = %{"ocean" => %{"agreeableness" => 8, "conscientiousness" => 7}, "maslow" => "belonging", "disposition" => "cheerful"}
      iex> Clarify.style(brenna)
      :helpful
      iex> Clarify.style(%{brenna | "maslow" => "physiological"})
      :brusque
      iex> Clarify.style(%{"ocean" => %{"agreeableness" => 4, "conscientiousness" => 8}, "maslow" => "safety", "disposition" => "uneasy"})
      :brusque
      iex> Clarify.style(nil)
      :helpful
  """
  @spec style(map() | nil) :: style()
  def style(%{} = detail),
    do: if(patience(detail) >= @helpful_from, do: :helpful, else: :brusque)

  def style(_detail), do: :helpful

  @doc """
  A person's patience with an unclear player, from data she already has
  (her details in the intent context, `TalesForge.Characters.Cast.details/1`):

      #{@agreeableness_weight} × agreeableness + #{@conscientiousness_weight} × conscientiousness
        + Maslow shift (physiological −4, safety −2, belonging 0, esteem +0.5, self-actualisation +1)
        + mood shift (a short mood −1, a warm one +1, else 0)

  OCEAN traits are 0-10 (#{@default_trait} when not authored).

      iex> TalesForge.Game.Intent.Clarify.patience(%{"ocean" => %{"agreeableness" => 8, "conscientiousness" => 7}, "maslow" => "belonging", "disposition" => "cheerful"})
      8.6
  """
  @spec patience(map()) :: float()
  def patience(%{} = detail) do
    ocean = detail["ocean"] || %{}

    (@agreeableness_weight * trait(ocean["agreeableness"]) +
       @conscientiousness_weight * trait(ocean["conscientiousness"]) +
       Map.get(@maslow_shift, detail["maslow"], 0.0) + mood_shift(detail["disposition"]))
    |> Float.round(2)
  end

  defp trait(value) when is_number(value), do: value
  defp trait(_value), do: @default_trait

  defp mood_shift(mood) when mood in @short_moods, do: -1
  defp mood_shift(mood) when mood in @warm_moods, do: 1
  defp mood_shift(_mood), do: 0

  # The person `npc_id` of `context`, her style.
  defp style_of(_context, nil), do: :helpful
  defp style_of(context, npc_id), do: style(get_in(context, ["npc_details", npc_id]))

  # --- 1. the open offer ---------------------------------------------------------

  defp offer_decision(%Input{context: %{"open_offer" => %{} = stored}, reading: reading} = input) do
    offer = Offer.from_world(stored)

    case unclear_answer(reading, offer, input.goods_min) || unpicked(reading, offer) do
      nil -> if reading[:offer_answer] in [:accept, :decline], do: :act, else: :none
      candidates -> clarify(input, offer, candidates)
    end
  end

  defp offer_decision(%Input{}), do: :none

  # Two plausible answers, one of them `accept`, or an `accept` below the
  # goods threshold: the answers to ask between, else nil.
  defp unclear_answer(reading, offer, goods_min) do
    answers = plausible(reading, reading[:offer_answer])

    cond do
      :accept in answers and length(answers) > 1 ->
        Enum.map(answers, &answer_text(&1, offer))

      reading[:offer_answer] == :accept and probability(reading, :accept) < goods_min ->
        Enum.map(top_answers(reading), &answer_text(&1, offer))

      true ->
        nil
    end
  end

  # A clear `accept` of an offer with options that picks none: the options.
  defp unpicked(%{offer_answer: :accept, offer_pick: nil}, %Offer{options: [_ | _] = options}),
    do: Enum.map(options, &option_text/1)

  defp unpicked(_reading, _offer), do: nil

  # The offer answers at least plausible, most likely first; with no
  # probabilities, Jev's answer alone.
  defp plausible(reading, answer) do
    case offer_probabilities(reading) do
      probs when map_size(probs) == 0 ->
        List.wrap(answer)

      probs ->
        probs
        |> Enum.filter(fn {_label, p} -> p >= @plausible end)
        |> Enum.sort_by(fn {_label, p} -> -p end)
        |> Enum.map(&elem(&1, 0))
    end
  end

  defp top_answers(reading) do
    reading
    |> offer_probabilities()
    |> Enum.sort_by(fn {_label, p} -> -p end)
    |> Enum.take(2)
    |> Enum.map(&elem(&1, 0))
  end

  defp probability(reading, label) do
    probs = offer_probabilities(reading)
    if map_size(probs) == 0, do: 1.0, else: Map.get(probs, label, 0.0)
  end

  defp offer_probabilities(reading), do: get_in(reading, [:probabilities, :offer_answer]) || %{}

  defp answer_text(:accept, offer), do: "yes to the open offer: #{Offer.text(offer)}"
  defp answer_text(:decline, offer), do: "no to the open offer: #{Offer.text(offer)}"
  defp answer_text(:other_offer, _offer), do: "something else offered in the last narration"
  defp answer_text(_other, _offer), do: "something else"

  defp option_text(%{"item" => item, "price" => price}),
    do: "#{item["name"] || item["id"]} (#{price}c)"

  defp clarify(%Input{words: words, context: context}, %Offer{giver: giver}, candidates),
    do:
      {:clarify,
       %__MODULE__{
         words: words,
         candidates: Enum.uniq(candidates),
         npc_id: giver.slug,
         npc: giver.name,
         style: style_of(context, giver.slug)
       }}

  # --- 2. and 3. the action read ----------------------------------------------------

  defp action_decision(%Input{band: :clarify} = input) do
    candidates = IntentClarification.candidates(input.reading, input.candidates)
    {npc_id, npc} = addressed(input)

    {:clarify,
     %__MODULE__{
       words: input.words,
       candidates: candidates,
       npc_id: npc_id,
       npc: npc,
       style: style_of(input.context, npc_id),
       buy: clarified_buy(input.reading)
     }}
  end

  defp action_decision(%Input{reading: %{action: :buy}} = input) do
    case unnamed_buy(input) do
      nil -> :act
      {npc_id, stock} -> {:clarify, stock_question(input, npc_id, stock)}
    end
  end

  defp action_decision(%Input{}), do: :act

  # The buy of an unclear buy read, for the open offer; nil for other reads.
  defp clarified_buy(%{action: :buy, extraction: %{actions: [%SingleAction{} = buy | _]}}),
    do: buy

  defp clarified_buy(_reading), do: nil

  # A buy with no item, no options and no item target, whose words name
  # nothing in the seller's stock: `{seller_id, priced_stock}`, else nil.
  # A quoted order names its goods (`Inventory.item_named/2`).
  defp unnamed_buy(%Input{reading: reading, context: context, words: words} = input) do
    params = primary_params(reading)
    target = reading[:target]
    stock = seller_stock(context, target)

    unless params["item_id"] not in [nil, ""] or params["options"] not in [nil, []] or
             item_target?(input.candidates, target) or stock == [] or
             Inventory.item_named(words, stock) do
      {target, stock}
    end
  end

  defp primary_params(%{extraction: %{actions: [%{parameters: %{} = params} | _]}}), do: params
  defp primary_params(_reading), do: %{}

  defp item_target?(_candidates, nil), do: false

  defp item_target?(candidates, target),
    do: Enum.any?(candidates, &(&1.id == target and &1.kind == :item))

  # The seller's priced stock (every trader's here when the buy names none),
  # cheapest first.
  defp seller_stock(context, target) do
    stocks = Map.get(context, "npc_stock", %{})

    stocks
    |> Map.get(target)
    |> case do
      nil -> stocks |> Map.values() |> Enum.concat()
      list -> list
    end
    |> Inventory.normalize_stock()
    |> Enum.filter(&((&1["price_copper"] || 0) > 0))
    |> Enum.sort_by(& &1["price_copper"])
  end

  defp stock_question(%Input{} = input, npc_id, stock) do
    {_id, name} = addressed(%{input | reading: Map.put(input.reading, :target, npc_id)})

    %__MODULE__{
      words: input.words,
      candidates:
        stock
        |> Enum.take(@max_candidates)
        |> Enum.map(&"#{&1["name"] || &1["id"]} (#{&1["price_copper"]}c)"),
      npc_id: npc_id,
      npc: name,
      style: style_of(input.context, npc_id),
      buy: clarified_buy(input.reading)
    }
  end

  # The person the read aims at, when it is someone here.
  defp addressed(%Input{reading: reading, context: context}) do
    target = reading[:target]
    name = get_in(context, ["npc_details", target, "name"])

    if target in List.wrap(context["present_npcs"]),
      do: {target, name || target},
      else: {nil, nil}
  end
end

defmodule TalesForge.Game.Intent.Clarification do
  @moduledoc """
  The act / clarify decision for a Jev intent reading, the candidate
  readings a clarifying question offers, and the question for an attack
  with no clear target.

  The three entry points are `band/2`, `candidates/2` and `combat_target/3`.

  A turn clarifies when the read is unsure or two plausible readings would
  play out differently, acts when it is confident (`>= act_min`), and
  otherwise plays its best guess:

    * Moving goods or coins (`:coin` and `:items` classes) needs
      `act_min`; below it the turn clarifies. Talk and the rest clarify
      below `ask_below` (or Jev's raw confidence below `ask_below_raw`;
      calibration lifts low raw reads a long way) only when the top two
      readings fall in different classes, or for a move or a fight when the
      target itself is unsure.
    * A runner-up reading of another class with a probability of at least
      the `runner_up` threshold (default #{0.25}) is plausible: two
      plausible readings clarify.

  The question itself is voiced by the GM, in character, echoing the
  player's words (`TalesForge.Game.Intent.Clarify`); there is no templated
  "Do you want to …?" prompt. See `docs/design-trade-offers.md`.
  """

  alias TalesForge.AI.Jev
  alias TalesForge.Game.Actions.SingleAction

  @default_act_min 0.70
  @default_ask_below 0.45
  @default_ask_below_raw 0.45
  @v2_act_min 0.80
  @v2_ask_below 0.45
  @v2_ask_below_raw 0.30
  @v2_runner_up 0.40
  # Two move/fight targets compete when the runner-up is this close to the top.
  @target_margin 0.25
  # A runner-up reading at least this likely is plausible.
  @default_runner_up 0.25
  # The classes that move goods or coins.
  @goods_classes [:coin, :items]

  # Getting the class wrong is what a wrong guess costs the player. Talk-like
  # actions are cheap; the others commit the character to something.
  @classes %{
    speak: :talk,
    observe: :talk,
    interact: :talk,
    use_item: :talk,
    freeform: :talk,
    other: :talk,
    move: :move,
    combat: :combat,
    buy: :coin,
    sell: :coin,
    trade: :coin,
    spend: :coin,
    pickup: :items,
    drop: :items,
    wait: :time,
    train: :time,
    rest: :time,
    work: :time,
    equip: :items,
    give: :items
  }

  @verbs %{
    observe: "look around",
    interact: "handle",
    use_item: "use",
    pickup: "pick up",
    drop: "drop",
    buy: "buy",
    ask_price: "ask the price of",
    sell: "sell",
    trade: "trade",
    spend: "pay",
    wait: "wait",
    train: "train",
    rest: "rest",
    work: "work",
    equip: "equip",
    give: "give something to",
    freeform: "do something else",
    other: "do something else"
  }

  @typedoc "The turn's decision for a reading: act on it, play a best guess, or clarify."
  @type decision :: :act | :best_guess | :clarify

  @doc """
  The band thresholds for `version`. `:v1` (the default, `JEV_CLARIFY_V2` off)
  is today's set: `act_min` #{@default_act_min}, `ask_below`
  #{@default_ask_below}, `ask_below_raw` #{@default_ask_below_raw},
  `runner_up` #{@default_runner_up}. `:v2` (`JEV_CLARIFY_V2=on`) is
  #{@v2_act_min} / #{@v2_ask_below} / #{@v2_ask_below_raw} / #{@v2_runner_up}.
  """
  @spec defaults() :: keyword(float())
  @spec defaults(:v1 | :v2) :: keyword(float())
  def defaults(version \\ :v1)

  def defaults(:v1),
    do: [
      act_min: @default_act_min,
      ask_below: @default_ask_below,
      ask_below_raw: @default_ask_below_raw,
      runner_up: @default_runner_up
    ]

  def defaults(:v2),
    do: [
      act_min: @v2_act_min,
      ask_below: @v2_ask_below,
      ask_below_raw: @v2_ask_below_raw,
      runner_up: @v2_runner_up
    ]

  @doc "The consequence class of an action type."
  @spec class(atom()) :: atom()
  def class(action), do: Map.get(@classes, action, :talk)

  @doc """
  The decision for a `t:TalesForge.AI.Jev.reading/0`.

  `opts` may set `:act_min` (default #{@default_act_min}), `:ask_below`
  (default #{@default_ask_below}), `:ask_below_raw` (default
  #{@default_ask_below_raw}; `0.0` turns the raw check off) and
  `:runner_up` (default #{@default_runner_up}).

  The turn clarifies when a goods or coin read is below `act_min`, when the
  top two readings play out differently and either the calibrated confidence
  is below `ask_below` or the raw confidence (`reading.raw_confidence`, when
  present) is below `ask_below_raw`, or when a runner-up of another class is
  plausible. Otherwise it acts at a calibrated confidence `>= act_min` and
  plays its best guess in between.

      iex> alias TalesForge.Game.Intent.Clarification, as: C
      iex> C.band(%{action: :buy, confidence: 0.6, top2: [:buy, :speak], action_probabilities: %{buy: 0.9}})
      :clarify
      iex> C.band(%{action: :speak, confidence: 0.6, top2: [:speak, :observe], action_probabilities: %{speak: 0.6, observe: 0.4}})
      :best_guess
      iex> C.band(%{action: :speak, confidence: 0.9, top2: [:speak, :buy], action_probabilities: %{speak: 0.6, buy: 0.3}})
      :clarify
  """
  @spec band(Jev.reading() | map(), keyword()) :: decision()
  def band(reading, opts \\ []) do
    act_min = Keyword.get(opts, :act_min, @default_act_min)
    ask_below = Keyword.get(opts, :ask_below, @default_ask_below)
    ask_below_raw = Keyword.get(opts, :ask_below_raw, @default_ask_below_raw)
    runner_up = Keyword.get(opts, :runner_up, @default_runner_up)
    confidence = reading.confidence || 1.0

    cond do
      moves_goods?(reading) and confidence < act_min ->
        :clarify

      unsure?({confidence, raw_confidence(reading)}, {ask_below, ask_below_raw}) and
          split_class?(reading) ->
        :clarify

      plausible_rival?(reading, runner_up) ->
        :clarify

      confidence >= act_min ->
        :act

      true ->
        :best_guess
    end
  end

  # `{calibrated, raw}` confidence against `{ask_below, ask_below_raw}`.
  defp unsure?({confidence, raw}, {ask_below, ask_below_raw}) do
    confidence < ask_below or (is_number(raw) and raw < ask_below_raw)
  end

  defp raw_confidence(reading), do: Map.get(reading, :raw_confidence)

  # A read that would move goods or coins; a buy that only asks the price
  # (Jev's `ask_price`) moves nothing.
  defp moves_goods?(%{action: action} = reading),
    do: class(action) in @goods_classes and not asks?(reading)

  defp asks?(%{extraction: %{actions: [%SingleAction{parameters: %{"ask" => true}} | _]}}),
    do: true

  defp asks?(_reading), do: false

  # A runner-up action of another class, at least plausible (the top label
  # is the read itself, also when decoding renamed it: `ask_price` is a buy).
  defp plausible_rival?(%{action: action} = reading, runner_up) do
    top = List.first(Map.get(reading, :top2, [])) || action

    reading
    |> Map.get(:action_probabilities, %{})
    |> Enum.any?(fn {other, p} ->
      other not in [action, top] and p >= runner_up and class(other) != class(action)
    end)
  end

  # True when the top two readings would commit the character to different
  # kinds of consequence, or a move or fight whose target is itself unsure (so
  # a wrong guess is worth a question).
  defp split_class?(%{top2: [a, b | _]} = reading) when a != b do
    class(a) != class(b) or split_target?(reading)
  end

  defp split_class?(reading), do: split_target?(reading)

  defp split_target?(%{action: action} = reading) when action in [:move, :combat] do
    case target_ranking(reading) do
      [{_first, p1}, {_second, p2} | _] -> p2 > 0 and p1 - p2 < @target_margin
      _ -> false
    end
  end

  defp split_target?(_reading), do: false

  @doc """
  The readings a clarifying question offers, as short phrases: the top
  reading with its target, and the runner-up ("buy Mug of Ale", "talk to
  Brenna Holt").
  """
  @spec candidates(Jev.reading(), [Jev.candidate()]) :: [String.t()]
  def candidates(reading, candidates) do
    reading |> readings(candidates) |> Enum.map(&phrase(&1, candidates)) |> Enum.uniq()
  end

  # The two readings offered: the top action with its target, and either the
  # runner-up action (with the best target of a kind it can take) or, when
  # the actions agree and the target is what is unsure, the runner-up target.
  defp readings(reading, candidates) do
    [first_type | rest] = Enum.uniq(reading.top2 ++ [reading.action])
    primary = List.first(reading.extraction.actions)
    first = %SingleAction{primary | action_type: first_type}
    second = second_reading(first, List.first(rest), {reading, candidates})
    Enum.uniq_by([first, second], &{&1.action_type, &1.target})
  end

  defp second_reading(first, nil, {reading, _candidates}), do: runner_up_target(first, reading)

  defp second_reading(first, type, {reading, candidates}) do
    if class(type) == class(first.action_type) and split_target?(reading),
      do: runner_up_target(first, reading),
      else: %SingleAction{
        action_type: type,
        target: best_target_for(type, reading, candidates),
        parameters: %{}
      }
  end

  defp runner_up_target(first, reading) do
    case target_ranking(reading) do
      [_top, {id, _p} | _] -> %SingleAction{first | target: id}
      _ -> %SingleAction{action_type: :other, target: nil, parameters: %{}}
    end
  end

  @doc """
  The target candidates by probability, highest first: `[{id | nil, p}]`
  (`nil` is "no target"). Empty when the reply carried no target question.
  """
  @spec target_ranking(map()) :: [{String.t() | nil, float()}]
  def target_ranking(%{target_ranking: ranking}) when is_list(ranking), do: ranking
  def target_ranking(_reading), do: []

  defp best_target_for(type, reading, candidates) do
    kinds =
      case type do
        :move -> [:place, :npc_elsewhere]
        t when t in [:speak, :combat] -> [:npc, :npc_elsewhere]
        t when t in [:buy, :ask_price, :sell, :pickup, :drop, :use_item, :trade] -> [:item]
        :interact -> [:fixture, :item]
        _ -> []
      end

    by_id = Map.new(candidates, &{&1.id, &1.kind})

    reading
    |> target_ranking()
    |> Enum.find_value(fn {id, _p} -> if Map.get(by_id, id) in kinds, do: id end)
  end

  defp phrase(%SingleAction{action_type: :move, target: t}, candidates),
    do: "go to #{target_text(t, candidates) || "somewhere else"}"

  defp phrase(%SingleAction{action_type: :combat, target: t}, candidates),
    do: "attack #{target_text(t, candidates) || "them"}"

  defp phrase(%SingleAction{action_type: :speak, target: t}, candidates),
    do: "talk to #{target_text(t, candidates) || "them"}"

  defp phrase(
         %SingleAction{target: nil, parameters: %{"options" => [_ | _] = ids}} = a,
         candidates
       ),
       do:
         "#{@verbs[a.action_type] || a.action_type} #{Enum.map_join(ids, " or ", &target_text(&1, candidates))}"

  defp phrase(%SingleAction{action_type: type, target: t}, candidates) do
    case target_text(t, candidates) do
      nil -> @verbs[type] || Atom.to_string(type)
      text -> "#{@verbs[type] || Atom.to_string(type)} #{text}"
    end
  end

  defp target_text(nil, _candidates), do: nil

  defp target_text(id, candidates) do
    case Enum.find(candidates, &(&1.id == id)) do
      %{text: text} ->
        text |> String.split(" — ") |> List.first() |> String.split(" (") |> List.first()

      _ ->
        id
    end
  end

  @doc """
  The question for an attack with no clear target (#281 item 6, QA
  2026-10-14 21:15): "Whom do you attack?", one option for each person here
  (`people` is `[{id, name}]`). Each option attacks that person; the option
  action carries `"target_chosen"` so the combat step takes the target as
  chosen (`TalesForge.Game.Combat.target/3`).
  """
  @spec combat_target(map(), [{String.t(), String.t()}], String.t()) :: map()
  def combat_target(reading, people, raw_action) do
    id = Base.encode16(:crypto.strong_rand_bytes(8), case: :lower)
    primary = List.first(reading.extraction.actions) || %SingleAction{action_type: :combat}
    params = primary.parameters || %{}

    options =
      Enum.map(people, fn {npc_id, _name} ->
        %SingleAction{
          action_type: :combat,
          target: npc_id,
          parameters: Map.put(params, "target_chosen", true)
        }
      end)

    %{
      "clarification_id" => id,
      "source" => "combat_target",
      "question" => "Whom do you attack? #{Enum.map_join(people, ", or ", &elem(&1, 1))}?",
      "options" =>
        people
        |> Enum.with_index()
        |> Enum.map(fn {{_npc_id, name}, idx} ->
          %{
            "id" => "option_#{idx}",
            "label" => "combat",
            "description" => "Attack #{name}",
            "action_index" => idx
          }
        end),
      "option_actions" => Enum.map(options, &[encode_action(&1)]),
      "allow_free_text" => true,
      "overall_intent" => reading.extraction.overall_intent,
      "confidence" => reading.confidence,
      "raw_action" => raw_action,
      "actions" => Enum.map(reading.extraction.actions, &encode_action/1)
    }
  end

  defp encode_action(action), do: SingleAction.encode(action)
end

defmodule TalesForge.Game.Intent.Bands do
  @moduledoc """
  Assemble the act / clarify band opts from
  `TalesForge.Game.Intent.Clarification.defaults/1`, the live Config values,
  and caller overrides.
  """

  alias TalesForge.Game.Intent.Clarification, as: IntentClarification
  alias TalesForge.Ops.Config

  @doc """
  `IntentClarification.defaults(version)` with `overrides` applied for keys
  that are present and not `nil` (including `0.0`).
  """
  @spec opts(:v1 | :v2, keyword()) :: keyword(float())
  def opts(version \\ :v1, overrides \\ []) do
    Enum.map(IntentClarification.defaults(version), fn {key, default} ->
      case Keyword.get(overrides, key) do
        nil -> {key, default}
        value -> {key, value}
      end
    end)
  end

  @doc """
  The live band opts: v2 defaults when `JEV_CLARIFY_V2` is on, otherwise
  today's Config values plus today's `runner_up`. `overrides` from the
  caller win.
  """
  @spec configured(keyword()) :: keyword(float())
  def configured(overrides \\ []) do
    version = if Config.jev_clarify_v2?(), do: :v2, else: :v1

    base =
      if version == :v2 do
        []
      else
        [
          act_min: Config.intent_act_min_confidence(),
          ask_below: Config.intent_ask_below_confidence(),
          ask_below_raw: Config.intent_ask_below_raw_confidence()
        ]
      end

    opts(version, Keyword.merge(base, overrides))
  end
end

defmodule TalesForge.Game.Intent.Calibration do
  @moduledoc """
  Maps the Jev intent read's raw confidence to a calibrated one: the measured
  chance that the action read is right.

  Jev's confidence is its top probability rescaled so that a uniform guess is 0
  (`Jev.confidence/2`); over 16 action labels that reads low, so the raw value
  is under-confident. The map is a monotonic, piecewise-linear curve fitted
  on the eval set's **tune split** (isotonic regression, pool-adjacent-violators,
  `TalesForge.Ops.Eval.fit_calibration/2`) and stored as data in
  `priv/intent/calibration.json` with a version. A monotonic map never changes
  which reading is on top; it only moves the confidence the act / ask bands
  (`TalesForge.Game.Intent.Clarification`) compare against.

  The file is read at compile time (`@external_resource`), so a new fit is a
  data change plus a rebuild. `version/0` is logged with every read.
  """

  @path Path.join([__DIR__, "..", "..", "..", "..", "priv", "intent", "calibration.json"])
        |> Path.expand()
  @external_resource @path

  @map (case File.read(@path) do
          {:ok, body} -> Jason.decode!(body)
          {:error, _} -> %{"version" => "identity", "points" => [[0.0, 0.0], [1.0, 1.0]]}
        end)

  @typedoc "A calibration map: a `version` and sorted `[x, y]` knots."
  @type t :: %{required(String.t()) => term()}

  @doc "The calibration map compiled into the release."
  @spec map() :: t()
  def map, do: @map

  @doc "The version of the compiled calibration map, for logs and `ai_calls.meta`."
  @spec version() :: String.t()
  def version, do: Map.get(@map, "version", "identity")

  @doc ~S"""
  The calibrated confidence for a raw confidence, by linear interpolation
  between the map's knots and clamped to the first and last knot. `nil` stays
  `nil`.

      iex> map = %{"points" => [[0.0, 0.2], [0.5, 0.8], [1.0, 1.0]]}
      iex> TalesForge.Game.Intent.Calibration.apply(0.25, map)
      0.5
      iex> TalesForge.Game.Intent.Calibration.apply(2.0, map)
      1.0
      iex> TalesForge.Game.Intent.Calibration.apply(nil, map)
      nil
  """
  @spec apply(number() | nil, t()) :: float() | nil
  def apply(raw, map \\ @map)
  def apply(nil, _map), do: nil

  def apply(raw, %{"points" => points}) when is_number(raw) do
    points
    |> Enum.map(fn [x, y] -> {x / 1, y / 1} end)
    |> interpolate(raw / 1)
    |> Float.round(4)
  end

  defp interpolate([{_x, y}], _raw), do: y
  defp interpolate([{x0, y0} | _], raw) when raw <= x0, do: y0

  defp interpolate([{x0, y0}, {x1, y1} | rest], raw) do
    cond do
      raw <= x1 and x1 > x0 -> y0 + (y1 - y0) * (raw - x0) / (x1 - x0)
      raw <= x1 -> y1
      true -> interpolate([{x1, y1} | rest], raw)
    end
  end
end
