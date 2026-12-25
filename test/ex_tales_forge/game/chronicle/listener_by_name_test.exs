defmodule TalesForge.Game.Chronicle.ListenerByNameTest do
  @moduledoc """
  Issue #1267: words to the place that name a present character by name reach
  that character, so a price question gets the seller's inventory and prices.
  Jev is the stub (TalesForge.Game.Chronicle.TalkStub), and the LLM is stubbed.
  """
  # async: false - sets global Application env keys for TalkStub and the LLM stub
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions

  @features Ids.game_features()
  @pack Ids.adventure(@features)

  # A seller with two or more goods, and another character at the seller's place.
  # The seller is not the keeper of its place, so the keeper rule cannot pick it.
  @seller Enum.find(@pack.npcs, fn npc ->
            place = @pack.locations[npc["default_location_id"]] || %{}

            length(List.wrap(npc["stock"])) >= 2 and
              place["keeper"] != get_in(npc, ["derive", "occupation"]) and
              Enum.any?(@pack.npcs, fn other ->
                other["id"] != npc["id"] and
                  other["default_location_id"] == npc["default_location_id"]
              end)
          end)
  @place @seller["default_location_id"]
  @other Enum.find(@pack.npcs, fn npc ->
           npc["id"] != @seller["id"] and npc["default_location_id"] == @place
         end)

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "Listener by name", adventure_id: "tin_valley"})

    id = session.id
    _ = Chronicle.run(id, :start)
    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())

    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")

      for key <- [:chronicle_talk_pid, :chronicle_talk_reads, :chronicle_talk_lines],
          do: Application.delete_env(:ex_tales_forge, key)

      if pid = Instance.whereis(id), do: GenServer.stop(pid)
    end)

    test_pid = self()

    stub_llm(fn
      kind, user, _system when kind in [:gm, :character_voice] ->
        send(test_pid, {:prompt, kind, user})
        %{"narrative" => next_line()}

      _kind, _user, _system ->
        :default
    end)

    me = Chronicle.Cast.player(id)
    seller = Session.id(id, @seller["id"])
    other = Session.id(id, @other["id"])

    for place <- path_to(@place), do: Sessions.submit_message(id, "/go " <> place)
    rows = Chronicle.load(id)
    assert Facts.place(rows, me) == @place
    assert Enum.sort(Facts.perceived(rows, me).people) == Enum.sort([seller, other])
    flush()

    %{id: id, me: me, seller: seller, other: other}
  end

  # The places from the start place to `place`, by name.
  defp path_to(place) do
    [Ids.start_place_id(), @pack.locations[place]["parent"], place]
    |> Enum.uniq()
    |> Enum.reject(&(&1 in [nil, Ids.start_place_id()]))
    |> Enum.map(&Ids.place_name(&1, @features))
  end

  defp next_line do
    case Application.get_env(:ex_tales_forge, :chronicle_talk_lines, []) do
      [line | _rest] -> line
      [] -> "The stub narrates."
    end
  end

  defp flush do
    receive do
      {:prompt, _kind, _user} -> flush()
    after
      0 -> :ok
    end
  end

  defp rows(id), do: Chronicle.load(id)

  defp say(id, text) do
    unless String.starts_with?(text, "/"),
      do: Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{text => %{verb: "/say"}})

    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, text)
    assert_received {:prompt, _kind, prompt}
    prompt
  end

  defp last_said(id, me),
    do: rows(id) |> Facts.facts("said") |> Enum.filter(&(&1["speaker"] == me)) |> List.last()

  defp narrative(id) do
    Sessions.get_session!(id) |> Repo.preload(:turns) |> Map.get(:turns) |> List.last()
  end

  defp goods(id, who), do: {Chronicle.inventory(rows(id), who), Chronicle.purse(rows(id), who)}

  defp prices(id, seller) do
    for %{item: item, copper: copper} <- Facts.items_for_sale(rows(id), seller) do
      {String.downcase(item), TalesForge.World.money(copper)}
    end
  end

  defp assert_inventory_prompt(prompt, id, seller) do
    assert prompt =~ "You sell these goods at these prices:"
    for {item, price} <- prices(id, seller), do: assert(prompt =~ "#{item} for #{price}")
  end

  defp seller_name, do: @seller["name"]

  defp items, do: @seller["stock"] |> Enum.take(2) |> Enum.map(&String.downcase(&1["name"]))

  defp first_line,
    do:
      "#{seller_name()}? How much for a #{Enum.at(items(), 0)}, and what would a #{Enum.at(items(), 1)} cost me?"

  defp second_line,
    do:
      "I mean I want to buy a blade — what price for a #{Enum.at(items(), 0)}, and what price for a #{Enum.at(items(), 1)}?"

  test "words to the place that name the seller reach the seller, with its inventory and prices",
       %{id: id, me: me, seller: seller} do
    before = {goods(id, me), goods(id, seller)}
    prompt = say(id, first_line())

    assert %{"listener" => ^seller} = last_said(id, me)
    assert_inventory_prompt(prompt, id, seller)
    refute narrative(id).narrative =~ "waits, and asks what you mean."
    assert {goods(id, me), goods(id, seller)} == before
    assert Chronicle.open_offer(rows(id), me) == nil
  end

  test "the second line, which names nobody, goes to the seller who answered, with the same prices",
       %{id: id, me: me, seller: seller} do
    say(id, first_line())
    before = {goods(id, me), goods(id, seller)}
    prompt = say(id, second_line())

    assert %{"listener" => ^seller} = last_said(id, me)
    assert_inventory_prompt(prompt, id, seller)
    refute narrative(id).narrative =~ "waits, and asks what you mean."
    assert {goods(id, me), goods(id, seller)} == before
    assert Chronicle.open_offer(rows(id), me) == nil
  end

  test "the first name of the seller also reaches the seller", %{id: id, me: me, seller: seller} do
    first = seller_name() |> String.split() |> hd()
    prompt = say(id, "#{first}, what do you sell?")

    assert %{"listener" => ^seller} = last_said(id, me)
    assert_inventory_prompt(prompt, id, seller)
  end

  test "an explicit 'to <person>' wins over a name in the words", %{id: id, me: me, other: other} do
    say(id, "/say #{seller_name()}, hello to #{Facts.name(rows(id), other)}")

    assert %{"listener" => ^other} = last_said(id, me)
  end

  test "the guard replaces a reply with a wrong price by the seller's inventory and prices",
       %{id: id, me: me, seller: seller} do
    Application.put_env(:ex_tales_forge, :chronicle_talk_lines, [
      ~s(#{seller_name()} says, "The #{Enum.at(items(), 0)} is nine silver.")
    ])

    say(id, first_line())

    reply = narrative(id).narrative
    refute reply =~ "waits, and asks what you mean."
    assert reply =~ ~s(#{seller_name()} says, "I have )
    for {item, price} <- prices(id, seller), do: assert(reply =~ "#{item} for #{price}")
    assert Chronicle.open_offer(rows(id), me) == nil
  end

  test "words to the place that name nobody keep today's listener rules",
       %{id: id, me: me, other: other} do
    say(id, "Is the road safe?")
    keeper = Facts.world(rows(id))["locations"][@place]["keeper"]
    listener = last_said(id, me)["listener"]
    if keeper == nil, do: assert(listener == nil), else: assert(is_binary(listener))

    # The most recent speaker answers words that name nobody.
    say(id, "/say Hello to #{Facts.name(rows(id), other)}")
    say(id, "Fine weather today.")
    assert %{"listener" => ^other} = last_said(id, me)
  end
end
