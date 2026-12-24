defmodule TalesForge.Game.Chronicle.Command.FromAnswers.Answers do
  @moduledoc """
  Helpers of `TalesForge.Game.Chronicle.Command.FromAnswers`: the travel-first
  rule for compound travel-and-action turns (#1202), and the `Command` built
  from the filled slots of the verb. Pure.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Rules.Movement

  @doc """
  The `/go` grammar of `menu` when the turn is a compound travel-and-action
  turn to another place (#1202), else `grammar`: Jev answers a place, `/go`
  is offered, the chosen non-`/go` verb requires a person, Jev answers no
  person, and the place is a known place other than the actor's place.
  """
  @spec travel_first(map(), {map(), map(), String.t()}, {[Facts.row()], String.t()}) :: map()
  def travel_first(%{verb: verb} = grammar, {menu, answers, _text}, {rows, actor})
      when verb != "/go" do
    go = Enum.find(menu.verbs, &(&1.verb == "/go"))

    if go != nil and is_binary(answers[:place]) and answers[:person] == nil and
         needs_person?(grammar) and elsewhere?(rows, actor, answers[:place]),
       do: go,
       else: grammar
  end

  def travel_first(grammar, _answers, _who), do: grammar

  defp needs_person?(grammar),
    do: Enum.any?(grammar.args, &(&1.type == :person and not &1.optional))

  # True when the place words name a known place other than the actor's place.
  defp elsewhere?(rows, actor, words) do
    places = Movement.places(Facts.world(rows))
    wanted = words |> String.downcase() |> String.trim() |> String.replace_prefix("the ", "")

    named =
      Enum.find(Map.keys(places), fn id ->
        wanted in Movement.terms(id, Map.get(places, id, %{}))
      end)

    named != nil and named != Facts.place(rows, actor)
  end

  @doc false
  @spec said({[Facts.row()], String.t()}, map(), {map(), String.t()}) :: Command.t()
  def said({rows, actor}, %{verb: "/say"} = grammar, {args, text}) do
    {who, typed} = Command.resolve(rows, :who, args[:who])

    %Command{
      verb: :say,
      grammar: grammar,
      actor: actor,
      words: String.trim(text),
      who: who,
      typed: if(typed, do: %{who: typed}, else: %{}),
      input: text
    }
  end

  def said(who, grammar, {args, text}) do
    args = counted(grammar, args)
    Command.new(who, grammar, {named(grammar, args), text})
  end

  defp named(grammar, args) do
    Map.new(grammar.args, fn arg -> {arg.name, args[Command.slot(arg.type)]} end)
    |> Map.reject(fn {_name, value} -> is_nil(value) end)
  end

  defp counted(grammar, args) do
    case {Enum.find(grammar.args, &(Command.slot(&1.type) == :what)), args[:what]} do
      {%{type: type}, value} when is_binary(value) ->
        Map.put(args, :what, count(type, value))

      _other ->
        args
    end
  end

  defp count(type, value) do
    case Grammar.read(type, value |> String.downcase() |> String.split()) do
      {:ok, {:coins, _copper} = coins} -> coins
      {:ok, {want, item}} -> {want, cased(value, item)}
      _unclear -> {:all, value}
    end
  end

  defp cased(value, item) do
    case Regex.run(~r/#{Regex.escape(item)}/iu, value) do
      [match] -> match
      _none -> item
    end
  end
end
