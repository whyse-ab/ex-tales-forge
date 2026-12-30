defmodule TalesForge.Game.Chronicle.NpcOfferTurnTest do
  # Issue #989 (decision 0053): a price question in a `/say` to a seller opens
  # the seller's offer from the stock price, through the turn. No LLM decides
  # the offer: the GM and the NPC Actor (decision 0068) are a stubbed LLM, and Jev is the stub
  # (TalesForge.Game.Chronicle.TalkStub). "ok" accepts the offer on the
  # chronicle, and "nah" declines it.
  # async: false - uses stub_llm (mutates LLM_PROVIDER/XAI_API_KEY env) and :gm_line Application env
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Chronicle.TalkStub

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    {:ok, session} =
      Sessions.create_session(%{name: "Price question", adventure_id: "tin_valley"})

    id = session.id
    _ = Chronicle.run(id, :start)

    TalkStub.put(:pid, self())

    on_exit(fn ->
      Application.delete_env(:ex_tales_forge, :gm_line)

      if pid = Instance.whereis(id), do: GenServer.stop(pid)
    end)

    test_pid = self()

    stub_llm(fn
      kind, user, _system when kind in [:gm, :character_voice] ->
        send(test_pid, {:prompt, user})

        %{
          "narrative" =>
            Application.get_env(:ex_tales_forge, :gm_line, "Brenna Holt wipes the counter.")
        }

      _kind, _user, _system ->
        :default
    end)

    %{
      id: id,
      me: Chronicle.Cast.player(id),
      brenna: Session.id(id, "innkeep"),
      aldo: Session.id(id, "aldo_of_brennick")
    }
  end

  defp say(id, text) do
    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, text)
    assert_received {:prompt, prompt}
    prompt
  end

  defp rows(id), do: Chronicle.load(id)
  defp offers(id), do: for(%{payload: %{"fact" => "offer"} = f} <- rows(id), do: f)
  defp goods(id, who), do: {Chronicle.inventory(rows(id), who), Chronicle.purse(rows(id), who)}

  # What the NPC `name` heard, in its NPC Actor prompt (decision 0068): the
  # words and the facts of a price question.
  defp heard(prompt, name) do
    assert prompt =~ ~s("name": "#{name}")
    [_, heard] = String.split(prompt, "## This turn\n", parts: 2)
    heard |> String.split("\n\n## What happened this turn\n", parts: 2) |> hd()
  end

  defp narrative(id) do
    Sessions.get_session!(id) |> Repo.preload(:turns) |> Map.get(:turns) |> List.last()
  end

  defp here(id, people),
    do:
      Chronicle.run(
        id,
        {:seed, for(p <- people, do: %{"fact" => "at", "thing" => p, "place" => "valley_inn"})}
      )

  test "\"what does ale cost?\" to Brenna opens an offer of ale at her stock price; nothing moves",
       %{id: id, me: me, brenna: brenna} do
    before = {goods(id, me), goods(id, brenna)}
    price = Facts.price(rows(id), brenna, "ale_mug")
    assert price == 2

    prompt = say(id, "/say what does ale cost? to brenna")

    assert %{seller: ^brenna, to: ^me, item: "ale_mug", quantity: 1, copper: ^price} =
             Chronicle.open_offer(rows(id), me)

    assert {goods(id, me), goods(id, brenna)} == before
    assert heard(prompt, "Brenna Holt") =~ "You offered the character Ale for 2 copper."
    # No model reads the offer: the engine opens it from the stock facts.
    refute_received {:jev_read, "what does ale cost?" <> _, _menu}
  end

  test "the same question twice in a row gives the same price", %{id: id, me: me} do
    say(id, "/say what does ale cost? to brenna")
    say(id, "/say what does ale cost? to brenna")

    assert [
             %{"exchange" => %{"out_b" => %{"coins" => 2}}},
             %{"exchange" => %{"out_b" => %{"coins" => 2}}}
           ] =
             offers(id)

    assert %{item: "ale_mug", copper: 2} = Chronicle.open_offer(rows(id), me)
  end

  test "then \"ok\" buys the ale: coins and goods move on the chronicle, and the offer closes",
       %{id: id, me: me, brenna: brenna} do
    say(id, "/say what does ale cost? to brenna")
    purse = Chronicle.purse(rows(id), me)
    ale = Facts.quantity(rows(id), "ale_mug", Facts.stock_holder(rows(id), brenna))

    assert {:ok, %{status: :chronicle, said: said}} = Sessions.submit_message(id, "ok")
    assert %Command{verb: :accept} = said.command
    assert {:ok, _bought} = said.outcome

    assert Chronicle.purse(rows(id), me) == purse - 2
    assert Facts.quantity(rows(id), "ale_mug", Facts.stock_holder(rows(id), brenna)) == ale - 1
    assert Chronicle.open_offer(rows(id), me) == nil
  end

  test "\"nah\" declines the offer, and nothing moves", %{id: id, me: me} do
    say(id, "/say what does ale cost? to brenna")
    before = goods(id, me)

    assert {:ok, %{status: :chronicle, said: %{command: %Command{verb: :decline}}}} =
             Sessions.submit_message(id, "nah")

    assert Chronicle.open_offer(rows(id), me) == nil
    assert goods(id, me) == before
  end

  test "\"any bread?\" when Brenna has no bread lists her inventory, opens no offer and moves nothing",
       %{id: id, me: me, brenna: brenna} do
    Chronicle.run(
      id,
      {:seed,
       [
         %{
           "fact" => "at",
           "thing" => "bread_cheese",
           "place" => Facts.stock_holder(rows(id), brenna),
           "quantity" => 0
         }
       ]}
    )

    before = {goods(id, me), goods(id, brenna)}

    prompt = say(id, "/say any bread? to brenna")

    assert offers(id) == []
    assert Chronicle.open_offer(rows(id), me) == nil
    assert {goods(id, me), goods(id, brenna)} == before
    line = heard(prompt, "Brenna Holt")

    assert line =~
             "You sell these goods at these prices: ale for 2 copper, bowl of stew for 5 copper and room and bed for 3 silver."

    refute line =~ "bread and cheese for"
  end

  test "\"Hello\" to Brenna opens no offer", %{id: id, me: me} do
    prompt = say(id, "/say Hello to brenna")

    assert offers(id) == []
    assert Chronicle.open_offer(rows(id), me) == nil

    assert heard(prompt, "Brenna Holt") ==
             "Human woman in her late twenties, medium height, wiry and agile build, olive-tanned weathered skin, sharp hazel eyes, shoulder-length chestnut-brown hair half-tied back with a leather thong, and a small pale scar across her left knuckle. Wears a laced undyed linen shirt under a fitted russet-brown wool tunic, a worn forest-green roughspun wool travel cloak pinned at one shoulder with a plain brass ring brooch, and dark grey wool trousers tucked into flat-soled turned-leather riding boots. A broad forged-buckle leather belt holds a plain hunting knife in a worn sheath on her left hip, a small leather pouch and rolled oilskin tool case on her right, and a coiled hemp cord slung at her side. says to you: <<player_text>>Hello<</player_text>>"
  end

  test "a question to Aldo, who sells nothing, opens no offer", %{id: id, me: me, aldo: aldo} do
    assert is_binary(aldo)
    assert Facts.items_for_sale(rows(id), aldo) == []
    here(id, [aldo])

    say(id, "/say what does ale cost? to aldo")

    assert offers(id) == []
    assert Chronicle.open_offer(rows(id), me) == nil
  end

  test "with three people here, the offer goes from the person addressed to the player",
       %{id: id, me: me, brenna: brenna, aldo: aldo} do
    here(id, [aldo, Session.id(id, "guild_steward")])

    say(id, "/say what does ale cost? to aldo")
    assert offers(id) == []

    prompt = say(id, "/say what does ale cost? to brenna")

    assert [%{"proposed_by" => ^brenna, "to" => ^me, "exchange" => %{"out_b" => %{"coins" => 2}}}] =
             offers(id)

    assert heard(prompt, "Brenna Holt") =~ "Ale for 2 copper"

    assert {:ok, %{said: %{command: %Command{verb: :accept}}}} =
             Sessions.submit_message(id, "yes")

    assert Chronicle.open_offer(rows(id), me) == nil
  end

  test "a narration that quotes another price or takes the coin is replaced with the offer",
       %{id: id} do
    Application.put_env(
      :ex_tales_forge,
      :gm_line,
      ~s(Brenna Holt grins. "Ale is four copper tonight." You pay her and she hands you a mug of ale.)
    )

    say(id, "/say what does ale cost? to brenna")

    assert narrative(id).narrative == ~s(Brenna Holt says, "Ale, 2 copper.")
  end

  # Issue #985: the innkeep lets a room for the night at the pack price, 3 silver.
  defp rooms(id, brenna),
    do: Facts.quantity(rows(id), "room_night", Facts.stock_holder(rows(id), brenna))

  test "How much is a room for the night? to Brenna opens a room offer at 3 silver, twice the same",
       %{id: id, me: me, brenna: brenna} do
    prompt = say(id, "/say How much is a room for the night? to brenna")

    assert %{seller: ^brenna, to: ^me, item: "room_night", quantity: 1, copper: 30} =
             Chronicle.open_offer(rows(id), me)

    assert heard(prompt, "Brenna Holt") =~
             "You offered the character Room and Bed for 3 silver."

    say(id, "/say how much for a bed? to brenna")

    assert [
             %{"exchange" => %{"out_b" => %{"coins" => 30}}},
             %{"exchange" => %{"out_b" => %{"coins" => 30}}}
           ] =
             offers(id)

    assert %{item: "room_night", copper: 30} = Chronicle.open_offer(rows(id), me)
  end

  test "then ok pays 30 copper for the room, books it as served, and puts nothing in the inventory",
       %{id: id, me: me, brenna: brenna} do
    say(id, "/say How much is a room for the night? to brenna")
    purse = Chronicle.purse(rows(id), me)
    inventory = Chronicle.inventory(rows(id), me)
    left = rooms(id, brenna)

    assert {:ok, %{status: :chronicle, said: %{command: %Command{verb: :accept}} = said}} =
             Sessions.submit_message(id, "ok")

    assert {:ok, _booked} = said.outcome
    assert Chronicle.purse(rows(id), me) == purse - 30
    assert Chronicle.inventory(rows(id), me) == inventory
    assert rooms(id, brenna) == left - 1
    assert Chronicle.open_offer(rows(id), me) == nil
  end

  test "then 'no thanks' declines the room offer, and nothing moves", %{id: id, me: me} do
    say(id, "/say How much is a room for the night? to brenna")
    before = goods(id, me)

    assert {:ok, %{status: :chronicle, said: %{command: %Command{verb: :decline}}}} =
             Sessions.submit_message(id, "no thanks")

    assert Chronicle.open_offer(rows(id), me) == nil
    assert goods(id, me) == before
  end

  # Issue #1084 (#1078, #1080, decision 0081): a buy that names the offered
  # room settles the open offer, and the line states the fewest coins.
  describe "Valley Inn room quote, then a buy in natural words" do
    setup %{id: id} do
      TalkStub.put(:reads, %{
        "I'll take the room for the night." => %{verb: "/buy", item: "room"}
      })

      say(id, "/say How much is a room for the night? to brenna")
      :ok
    end

    test ~s("I'll take the room for the night." buys the room for 3 silver),
         %{id: id, me: me, brenna: brenna} do
      assert coins(id, me) == "2g 10s 0c"
      left = rooms(id, brenna)

      assert {:ok, %{status: :chronicle, said: said}} =
               Sessions.submit_message(id, "I'll take the room for the night.")

      assert %Command{verb: :buy} = said.command
      assert {:ok, line} = said.outcome
      assert line =~ "for 3 silver."
      refute line =~ "30 copper"
      assert coins(id, me) == "2g 7s 0c"
      assert rooms(id, brenna) == left - 1
      assert Chronicle.open_offer(rows(id), me) == nil
    end

    test ~s("ok" gives the same buy and the same line), %{id: id, me: me} do
      assert {:ok, %{status: :chronicle, said: said}} = Sessions.submit_message(id, "ok")
      assert %Command{verb: :accept} = said.command
      assert {:ok, line} = said.outcome
      assert line =~ "for 3 silver."
      assert coins(id, me) == "2g 7s 0c"
    end
  end

  defp coins(id, me) do
    TalesForge.Game.PlayPanel.format_coins(%{"copper" => Chronicle.purse(rows(id), me)})
  end
end
