defmodule TalesForge.Game.Checks.NarrationGuard.Transfers do
  @moduledoc false

  @coin_verbs ~w(
    sweep sweeps sweeping swept scoop scoops scooped scooping
    take takes taking took taken pocket pockets pocketing pocketed
    collect collects collecting collected accept accepts accepting accepted
    tuck tucks tucking tucked slide slides sliding slid
    drop drops dropping dropped hand hands handing handed
    give gives giving gave given pay pays paying paid
    pass passes passing passed push pushes pushing pushed
    toss tosses tossing tossed receive receives receiving received
    grab grabs grabbing grabbed slip slips slipping slipped
    put puts putting throw throws throwing threw
  )

  @coin_middle ~w(
    up over out back across away you me him her them us
    the your a an his her my their our some these those of
    one two three four five six seven eight nine ten eleven twelve
    twenty thirty forty fifty hundred few couple pair
  )

  @handover_re Regex.compile!(
                 "\\bcoins?\\s+you\\s+(?:slide|slid|hand|pass|give|count|lay|set|put|push)\\b|" <>
                   "\\b(?:" <>
                   Enum.join(@coin_verbs, "|") <>
                   ")\\s+(?:(?:" <>
                   Enum.join(@coin_middle ++ ["\\d+"], "|") <>
                   ")\\s+){0,5}(?:(?:copper|silver|gold)\\s+)?(?:coins?|coppers?|silvers?|gold)\\b|" <>
                   "\\b(?:coins?|coppers?|silver|gold)\\s+changed\\s+hands\\b"
               )

  @item_verbs ~w(
    serve serves served serving pour pours poured pouring
    ladle ladles ladled ladling hand hands handed handing
    give gives gave given giving pass passes passed passing
    slide slides slid sliding pick picks picked picking
    grab grabs grabbed grabbing take takes took taken taking
    drop drops dropped dropping toss tosses tossed tossing
    receive receives received receiving deliver delivers delivered delivering
    eat eats ate eaten eating drink drinks drank drunk drinking
    sip sips sipped sipping consume consumes consumed consuming
    devour devours devoured devouring swallow swallows swallowed swallowing
    finish finishes finished finishing bite bites bit biting
  )

  @item_re Regex.compile!("\\b(?:" <> Enum.join(@item_verbs, "|") <> ")\\b")

  @not_now ~r/(?:^|[^\p{L}'])(?:not|never|nobody|nothing|no\s+one|don't|doesn't|didn't|won't|wouldn't|can't|cannot|couldn't|hasn't|haven't|hadn't|isn't|aren't|wasn't|weren't|will|would|could|can|may|might|should|shall|must|want\s+to|wants\s+to|like\s+to|hope\s+to|going\s+to|able\s+to|\p{L}+'(?:ll|d))\s+(?:(?:ever|usually|always|really|just|still|even|be|been|have|soon|also)\s+)*$/u
  @conditional ~r/^[\s"'(\[]*(?:if|unless|suppose)\b/
  @passive ~r/(?:^|\s)((?:[\p{L}']+\s+){0,5}[\p{L}']+)\s+(?:was|were|is|are|been|got|gets)\s+$/u

  @object_stop ~r/(?:,|—|\b(?:for|about|at|beside|near|behind|under|above|before|after|because|than|without|instead|is|are|was|were|be|been|am|on|onto|in|across|along|toward|towards|through|around|next\s+to|while|but|then|as|where|which|who|look|glance|breath|seat|time|advice|news|warning|answer|smile|nod)\b)/

  @pronoun_re ~r/^(?:it|them)\s+(?:over|up|across|away|to\s+you)\b|^(?:it|them)$/
  @before_you_re ~r/\b(?:sets?|places?|placed|puts?|putting)\s+([^,]+?)\s+(?:in\s+front\s+of\s+you|before\s+you)\b/

  @common ~w(bowl bowls mug mugs cup cups flask bottle plate meal food supper dinner breakfast lunch water soup)

  @spec coins(String.t()) :: [map()]
  def coins(text) do
    for clause <- clauses(text),
        [{start, len}] <- Regex.scan(@handover_re, clause, return: :index),
        actual?(clause, start),
        do: %{kind: :coins, detail: binary_part(clause, start, len)}
  end

  @spec items(String.t(), [map()]) :: [map()]
  def items(text, known) do
    names =
      Enum.flat_map(known, fn item -> Enum.flat_map(phrases(item), &String.split(&1, " and ")) end)

    all =
      (names ++ @common)
      |> Enum.reject(&(&1 == ""))
      |> Enum.uniq()
      |> Enum.sort_by(&(-byte_size(&1)))

    pattern = Regex.compile!("\\b(?:" <> Enum.map_join(all, "|", &Regex.escape/1) <> ")s?\\b")

    text
    |> clauses()
    |> Enum.flat_map(&clause_items(&1, pattern))
    |> Enum.uniq()
  end

  defp clause_items(clause, pattern) do
    matches = Regex.scan(@item_re, clause, return: :index)
    ends = Enum.map(Enum.drop(matches, 1), &start_of/1) ++ [byte_size(clause)]

    actions =
      Enum.zip_with(matches, ends, fn [{start, len}], next ->
        action(clause, {start, len, next}, pattern)
      end)

    List.flatten(actions) ++ placed(clause, pattern)
  end

  defp start_of([{start, _}]), do: start

  defp placed(clause, pattern) do
    for [{start, _}, {os, ol}] <- Regex.scan(@before_you_re, clause, return: :index),
        actual?(clause, start),
        found = found(binary_part(clause, os, ol), pattern),
        finding <- found,
        do: finding
  end

  defp action(clause, {start, len, next}, pattern) do
    if actual?(clause, start) do
      verb = binary_part(clause, start, len)
      object = object(binary_part(clause, start + len, next - start - len))
      direct = found(object, pattern) ++ passive(binary_part(clause, 0, start), pattern)
      direct ++ pronoun(verb, object, direct)
    else
      []
    end
  end

  defp object(rest) do
    rest
    |> String.split(@object_stop, parts: 2)
    |> hd()
    |> String.split(~r/\s+/, trim: true)
    |> Enum.take(7)
    |> Enum.join(" ")
  end

  defp passive(prefix, pattern) do
    case Regex.run(@passive, prefix) do
      [_, subject] -> found(subject, pattern)
      nil -> []
    end
  end

  defp pronoun(verb, object, []) do
    if Regex.match?(@pronoun_re, object) and
         Regex.match?(~r/^(?:hand|pass|pick|eat|ate|drink|drank|serv|pour)/, verb),
       do: [%{kind: :goods, detail: verb <> " " <> object}],
       else: []
  end

  defp pronoun(_verb, _object, _found), do: []

  defp found(phrase, pattern) do
    case Regex.run(pattern, phrase) do
      [item] -> [%{kind: :goods, detail: item}]
      nil -> []
    end
  end

  defp actual?(clause, start) do
    prefix = binary_part(clause, 0, start)
    not Regex.match?(@conditional, clause) and not Regex.match?(@not_now, prefix)
  end

  defp clauses(text),
    do:
      String.split(text, ~r/[.!?;\n,]+|\s+(?:and|but)\s+(?=(?:you|i|she|he|they|we)\s)/u,
        trim: true
      )

  @offer_re ~r/\b(?:instead|offers?|offered|offering|serve[sd]?|serving|rather|how\s+about|what\s+about|recommend|would\s+you\s+like|care\s+for)\b/

  @spec goods(String.t(), map()) :: [map()]
  def goods(text, facts) do
    stock = facts[:stock] || []
    moved = outcome_items(facts[:record])
    allowed = stock ++ moved

    text
    |> offered_or_served()
    |> Enum.flat_map(&named_items(&1, allowed ++ (facts[:catalogue] || [])))
    |> Enum.uniq_by(& &1["id"])
    |> Enum.reject(&allowed?(&1, allowed))
    |> Enum.map(&%{kind: :goods, detail: String.downcase(&1["name"] || &1["id"])})
  end

  defp allowed?(item, allowed), do: Enum.any?(allowed, &(&1["id"] == item["id"]))

  defp offered_or_served(text) do
    offered =
      text
      |> String.split(~r/(?<=[.!?;])\s+/)
      |> Enum.filter(&Regex.match?(@offer_re, &1))

    offered ++ Enum.map(handed(text), &List.last/1)
  end

  @give_re ~r/\b(?:hands|gives|passes|slides|offers|serves)\s+(?:you\s+)?(?:(?:a|an|the|some|your)\s+)?([a-z' -]+?)(?:[.,;!?]|\s+for\b|\s+and\b|$)/
  @place_re ~r/\b(?:slides?|sets?|places?|puts?|pushes)\s+(?:(?:a|an|the|some)\s+)?([a-z' -]+?)\s+(?:(?:across|over)(?:\s+the\s+[a-z]+)?\s+to|in\s+front\s+of|before|toward|towards)\s+you\b|\bsets?\s+(?:(?:a|an|the|some)\s+)?([a-z' -]+?)\s+before\s+you\b/

  defp handed(text), do: Regex.scan(@give_re, text) ++ Regex.scan(@place_re, text)

  defp outcome_items(record) do
    items = (record || %{})["items"] || %{}
    List.wrap(items["gained"]) ++ List.wrap(items["lost"])
  end

  defp named_items(phrase, known) do
    phrase = String.downcase(phrase)

    Enum.filter(known, fn item ->
      Enum.any?(phrases(item), &Regex.match?(~r/\b#{Regex.escape(&1)}\b/, phrase))
    end)
  end

  @generic ~w(bowl mug flask bottle coil quiver piece of a the and)

  defp phrases(item) do
    name = String.downcase(item["name"] || item["id"] || "")
    words = String.split(name)
    last = List.last(words)

    short? = length(words) > 1 and Enum.at(words, -2) == "of" and last not in @generic
    if short?, do: [name, last], else: [name]
  end
end
