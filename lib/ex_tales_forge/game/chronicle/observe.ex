defmodule TalesForge.Game.Chronicle.Observe do
  @moduledoc """
  Searching for hidden things (#1305): a contested `Observe` on the `hidden`
  and `revealed` facts of `TalesForge.Game.Chronicle.Containers.Sight`.
  """

  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Containers.Sight
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Skills
  alias TalesForge.Game.Rules.Mechanics

  @skill "insight"
  @default_difficulty 2
  @bonus 2
  @nothing "You search, and you find nothing."
  @nothing_new "You search again, and you find nothing new."

  @spot_cues ~w(behind under beneath below above inside in into on beside near by
                within between around through along atop against carefully slowly
                feeling tapping listening)

  @stop ~w(the a an i me my and or to of for with from is are you your this that here
           there place room anything something hidden search searches check checks look
           looks looking find finds)

  @same %{"counter" => "bar", "counters" => "bar", "bars" => "bar"}

  @spec search([map()], String.t(), String.t() | nil) :: {:ok, [map()], String.t()}
  def search(rows, actor, words) do
    here = Containers.holder(rows, actor)
    ctx = %{rows: rows, actor: actor, here: here, hidden: hidden_here(rows, actor, here)}
    words = if is_binary(words), do: String.trim(words), else: ""
    attempt(ctx, words)
  end

  defp attempt(%{rows: rows, actor: actor, here: here} = ctx, "") do
    if swept?(rows, actor, here), do: {:ok, [], @nothing_new}, else: roll(ctx, {"broad", 0})
  end

  defp attempt(%{rows: rows, hidden: hidden} = ctx, words) do
    case Enum.filter(hidden, &matches?(spot(rows, &1), words)) do
      [] -> roll(ctx, {"targeted", @bonus})
      matched -> found(ctx, {matched, []})
    end
  end

  @spec targeted?(String.t()) :: boolean()
  def targeted?(words), do: words |> tokens() |> Enum.any?(&(&1 in @spot_cues))

  defp hidden_here(rows, actor, here) do
    rows |> Sight.hidden(actor) |> Enum.uniq() |> Enum.filter(&in_place?(rows, &1, here))
  end

  defp in_place?(rows, id, here) do
    case Containers.holder(rows, id) do
      ^here -> true
      holder when holder in [nil, "gone"] -> false
      holder -> Containers.container?(rows, holder) and in_place?(rows, holder, here)
    end
  end

  defp hidden_fact(rows, id),
    do: Enum.find(Containers.facts(rows, "hidden"), %{}, &(&1["thing"] == id))

  defp spot(rows, id), do: hidden_fact(rows, id)["spot"]

  defp difficulty(rows, id) do
    case hidden_fact(rows, id)["difficulty"] do
      n when is_integer(n) -> n
      _missing -> @default_difficulty
    end
  end

  defp swept?(rows, actor, here) do
    Enum.any?(
      Containers.facts(rows, "check"),
      &(&1["who"] == actor and &1["place"] == here and &1["search"] == "broad")
    )
  end

  defp matches?(spot, _words) when not is_binary(spot), do: false

  defp matches?(spot, words) do
    said = keys(words)
    spot |> keys() |> Enum.any?(&(&1 in said))
  end

  defp tokens(text),
    do: text |> String.downcase() |> String.split(~r/[^\p{L}]+/u, trim: true)

  defp keys(text) do
    for word <- tokens(text),
        word not in @stop and word not in @spot_cues,
        do: Map.get(@same, word, word)
  end

  defp roll(%{rows: rows, actor: actor, here: here, hidden: hidden} = ctx, {kind, bonus}) do
    sheet = Skills.sheet(rows, actor)

    difficulty =
      hidden |> Enum.map(&difficulty(rows, &1)) |> Enum.min(fn -> @default_difficulty end)

    effective = Mechanics.effective_level(sheet, @skill) - difficulty + bonus
    rolled = :rand.uniform(20)
    outcome = Mechanics.resolve_check(rolled, effective, Mechanics.raw_level(sheet, @skill))
    wins = outcome == "success" and hidden != []

    check = %{
      "fact" => "check",
      "who" => actor,
      "place" => here,
      "search" => kind,
      "skill" => @skill,
      "roll" => rolled,
      "effective" => effective,
      "outcome" => if(wins, do: "success", else: "failure")
    }

    if wins, do: found(ctx, {hidden, [check]}), else: {:ok, [check], @nothing}
  end

  defp found(%{rows: rows, actor: actor}, {ids, before}) do
    revealed =
      Enum.flat_map(ids, fn id ->
        {:ok, facts, _reply} = Sight.reveal(id, actor)
        facts
      end)

    names = ids |> Enum.map(&Facts.name(rows, &1)) |> Enum.uniq()
    {:ok, before ++ revealed, "You search, and you find #{list(names)}."}
  end

  defp list([one]), do: "the #{one}"
  defp list(names), do: Enum.map_join(names, " and ", &"the #{&1}")
end
