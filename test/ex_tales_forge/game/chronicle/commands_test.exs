defmodule TalesForge.Game.Chronicle.CommandsTest do
  # Issue #937: each command declares its grammar. The parser, Jev's
  # catalogue and the slash chips read the registry.
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Sessions

  defmodule Wave do
    @moduledoc "A throwaway command for the registry test."
    alias TalesForge.Game.Chronicle.Commands.Grammar

    @behaviour Grammar

    @impl true
    def grammar,
      do: Grammar.new("/wave", "Wave at a person.", [Grammar.arg(:person, :person, prep: "at")])

    @impl true
    def parse(words), do: Grammar.parse(grammar(), words)

    @impl true
    def run(_rows, _actor, %{person: person}), do: {:ok, [], "You wave at #{person}."}
  end

  @world [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{"fact" => "at", "thing" => "axe", "place" => "ground", "in" => "inn"},
    %{
      "fact" => "hook",
      "id" => "osric_nest",
      "text" => "Osric has a nest.",
      "names" => ["osric"]
    },
    %{"fact" => "knows_hook", "npc" => "brenna", "hook" => "osric_nest"},
    %{"fact" => "purse", "who" => "gavin", "copper" => 10},
    %{"fact" => "place", "id" => "inn", "name" => "Inn", "exits" => ["square"]},
    %{"fact" => "place", "id" => "square", "name" => "Square", "exits" => ["inn"]}
  ]

  defp rows, do: Enum.map(@world, &%{kind: "chronicle.fact", tick: 0, actor: nil, payload: &1})

  # The verb a catalogue line starts with: the longest verb of the registry.
  defp verb_of(line) do
    verbs = Enum.map(Commands.all(), & &1.grammar().verb)

    verbs
    |> Enum.filter(&(line == &1 or String.starts_with?(line, &1 <> " ")))
    |> Enum.max_by(&String.length/1, fn -> nil end)
  end

  describe "the catalogue" do
    test "has every verb of the registry, and no verb that a module does not declare" do
      lines = Allowed.commands(rows(), "gavin")
      declared = MapSet.new(Commands.all(), & &1.grammar().verb)

      for command <- Commands.all(), command.grammar().needs == nil do
        assert Enum.any?(lines, &(verb_of(&1) == command.grammar().verb)),
               "no line for #{command.grammar().verb}"
      end

      assert Enum.all?(lines, &(verb_of(&1) in declared))
    end

    test "offers /ask and offer_lead lines, and /accept only while an offer is open" do
      lines = Allowed.commands(rows(), "gavin")
      assert "/ask brenna about osric_nest" in lines
      assert "/pick up axe" in lines
      assert "/give 1 copper to brenna" in lines
      refute "/accept" in lines
      refute Enum.any?(lines, &String.starts_with?(&1, "offer_lead"))
      assert "offer_lead osric_nest" in Allowed.commands(rows(), "brenna", "gavin")

      offer = %{
        "fact" => "offer",
        "seller" => "brenna",
        "to" => "gavin",
        "item" => "axe",
        "quantity" => 1,
        "copper" => 1
      }

      open = rows() ++ [%{kind: "chronicle.fact", tick: 1, actor: "brenna", payload: offer}]
      assert "/accept" in Allowed.commands(open, "gavin")
      assert "/decline" in Allowed.commands(open, "gavin")
    end

    test "lists /say to <person> for each person here, not for the actor or a person elsewhere" do
      osric = [
        %{"fact" => "thing", "id" => "osric", "name" => "Osric", "kind" => "person"},
        %{"fact" => "at", "thing" => "osric", "place" => "square"}
      ]

      rows =
        rows() ++ Enum.map(osric, &%{kind: "chronicle.fact", tick: 0, actor: nil, payload: &1})

      lines = Allowed.commands(rows, "gavin")

      assert "/say to brenna" in lines
      refute "/say to gavin" in lines
      refute Enum.any?(lines, &String.ends_with?(&1, "osric"))
      assert "/say to gavin" in Allowed.commands(rows, "brenna")
    end

    # #964: with every person of the world, the Tin Valley catalogue had 905
    # lines, and the Jev pick raised in the play page.
    test "the Tin Valley catalogue fits in one Jev pick" do
      {:ok, session} = Sessions.create_session(%{name: "Catalogue", adventure_id: "tin_valley"})
      _ = Chronicle.run(session.id, :start)
      rows = Chronicle.load(session.id)

      assert length(Allowed.commands(rows, Cast.player(session.id))) <= 254
    end

    test "a command module added to the registry shows up in the catalogue and parses" do
      Application.put_env(:ex_tales_forge, :extra_chronicle_commands, [Wave])
      on_exit(fn -> Application.delete_env(:ex_tales_forge, :extra_chronicle_commands) end)

      assert Wave in Commands.all()
      assert "/wave at brenna" in Allowed.commands(rows(), "gavin")
      assert {:ok, {Wave, %{person: "brenna"}}} = Commands.parse("/wave at brenna")

      assert {:clarify, %{verb: "wave", argument: :person, problem: :missing}} =
               Commands.parse("/wave")
    end
  end

  describe "grammar" do
    test "each module declares a verb, its arguments and a help line" do
      for command <- Commands.all() do
        assert %{verb: verb, args: args, help: help} = command.grammar()
        assert is_binary(verb) and is_list(args) and help != ""
      end
    end

    test "aliases are read as the verb" do
      grammar = %{Grammar.new("/take", "Take.", [Grammar.arg(:item, :item)]) | aliases: ["/grab"]}
      assert {:ok, %{item: "axe"}} = Grammar.parse(grammar, ["/grab", "axe"])
      assert :error = Grammar.parse(grammar, ["/drop", "axe"])
    end
  end

  describe "parse" do
    test "reads the words of each command" do
      assert {:ok, {Commands.Sell, %{item: {2, "rations"}, person: "brenna"}}} =
               Commands.parse("/sell 2 rations to brenna")

      assert {:ok, {Commands.PickUp, %{item: {:all, "small pouch"}}}} =
               Commands.parse("/pick up small pouch")

      assert {:ok, {Commands.Give, %{item: {:coins, 20}, person: "brenna"}}} =
               Commands.parse("/give 2 silver to brenna")

      assert {:ok, {Commands.Ask, %{person: "brenna", hook: "osric"}}} =
               Commands.parse("/ask brenna about osric")

      assert {:ok, {Commands.Look, %{}}} = Commands.parse("/look")
    end

    test "an unknown verb, or words after a verb with no arguments, is an error" do
      assert :error = Commands.parse("/dance")
      assert :error = Commands.parse("/look around")
      assert :error = Commands.parse("/pick axe")
    end
  end

  describe "clarify reasons" do
    test "name the missing argument" do
      assert {:clarify, %{verb: "sell", argument: :item, problem: :missing}} =
               Commands.parse("/sell")

      assert {:clarify, %{verb: "sell", argument: :person, problem: :missing, given: ["axe"]}} =
               Commands.parse("/sell axe")

      assert {:clarify, %{verb: "ask", argument: :hook, problem: :missing}} =
               Commands.parse("/ask brenna")

      assert {:clarify, %{verb: "pick up", argument: :item, problem: :missing}} =
               Commands.parse("/pick up")

      assert {:clarify, %{verb: "buy", argument: :item, problem: :missing}} =
               Commands.parse("/buy from brenna")
    end

    test "a number alone is an unclear item" do
      assert {:clarify, %{verb: "drop", argument: :item, problem: :unclear}} =
               Commands.parse("/drop 2")
    end

    test "book nothing and use no tick" do
      for input <- ["/sell", "/sell axe", "/ask brenna", "/pick up"] do
        assert {{:clarify, %{}}, []} = Chronicle.decide(rows(), {:command, "gavin", input})
      end
    end
  end
end
