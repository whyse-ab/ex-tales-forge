defmodule TalesForge.Game.NarrationGuardTurnTest do
  @moduledoc """
  #833: on a clarify turn the GM stream is buffered, a flagged narration is
  replaced in the stored turn and in the player entries, the player-facing
  stream never carries the replaced text, and the replacement is logged and
  stored as a `turn.narration_replaced` event.
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import ExUnit.CaptureLog
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Characters.Store
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Turn
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn, as: TurnRow
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @fixture Path.expand("../../fixtures/turn_replay/gavin_c99e15c0.json", __DIR__)

  @gavin2 ~s(Brenna smiles. "Both the ale and the stew? I could do bread and cheese instead, if you'd rather.")

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    fixture = @fixture |> File.read!() |> Jason.decode!()
    %{fixture: fixture, session: session(fixture)}
  end

  test "Gavin turn 2: the flagged narration is replaced, and the stream never carries it", %{
    fixture: fixture,
    session: session
  } do
    [t2 | _] = fixture["turns"]
    stub_llm(gm(@gavin2))
    me = self()

    adapters = %Effects{
      gm: fn %{opts: opts} = gm ->
        # The GM streams its text in two chunks, as the streaming client does.
        opts[:on_text].({:text, "Brenna smiles."})
        opts[:on_text].({:text, @gavin2})
        TalesForge.AI.LLM.complete_turn(gm)
      end,
      stream: fn _id, chunk -> send(me, {:stream, chunk}) end
    }

    log =
      capture_log(fn ->
        assert {:ok, payload} =
                 Turn.run(session.id, {t2["text"], t2["player_action"]}, adapters: adapters)

        send(me, {:payload, payload})
      end)

    assert_received {:payload, payload}
    gm_entry = Enum.find(payload.entries, &(&1.role == "gm"))
    line = ~s(Brenna Holt asks, "The ale for 2 copper, or the bowl of stew for 5 copper?")
    assert gm_entry.text == line

    stored = Repo.one!(from(t in TurnRow, where: t.game_session_id == ^session.id, select: t))
    assert stored.narrative == line

    streamed = collect_stream()
    assert streamed == [{:text, line}]
    refute Enum.any?(streamed, fn {:text, text} -> text =~ "bread" end)

    assert log =~ "narration replaced session=#{session.id} turn=#{stored.turn_number}"
    assert log =~ "bread and cheese"

    assert [%{"turn" => turn, "found" => found}] =
             Repo.all(
               from(e in SessionEvent,
                 where: e.game_session_id == ^session.id and e.kind == "turn.narration_replaced",
                 select: e.payload
               )
             )

    assert turn == stored.turn_number
    assert %{"kind" => "goods", "detail" => "bread and cheese"} in found
  end

  test "a clarify narration that only asks is kept, and streams once after the check", %{
    fixture: fixture,
    session: session
  } do
    [t2 | _] = fixture["turns"]
    text = ~s(Brenna looks up. "Both the ale and the stew?")
    stub_llm(gm(text))
    me = self()

    adapters = %Effects{
      gm: fn %{opts: opts} = gm ->
        opts[:on_text].({:text, text})
        TalesForge.AI.LLM.complete_turn(gm)
      end,
      stream: fn _id, chunk -> send(me, {:stream, chunk}) end
    }

    assert {:ok, payload} =
             Turn.run(session.id, {t2["text"], t2["player_action"]}, adapters: adapters)

    assert Enum.find(payload.entries, &(&1.role == "gm")).text == text
    assert collect_stream() == [{:text, text}]
  end

  defp collect_stream(acc \\ []) do
    receive do
      {:stream, chunk} -> collect_stream([chunk | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp gm(narrative) do
    fn
      :gm, _user, _system ->
        %{"narrative" => narrative, "context_summary" => "", "npc_memory_updates" => []}

      _kind, _user, _system ->
        :default
    end
  end

  defp session(fixture) do
    {:ok, created} =
      Sessions.create_session(%{name: "Gavin guard", adventure_id: fixture["adventure_id"]})

    session = Sessions.get_session!(created.id)
    character = Map.put(session.world_state["character"], "location_id", fixture["location_id"])

    world =
      Map.merge(session.world_state, %{
        "character" => character,
        "location_id" => fixture["location_id"]
      })

    session = session |> GameSession.changeset(%{world_state: world}) |> save_session!()

    # Brenna's stock is on the chronicle (#920).
    brenna = Store.get_by_slug(session.id, "innkeep")
    reset_chronicle!(session.id, %{brenna.id => %{"stock" => fixture["brenna_stock"]}})
    session
  end
end

defmodule TalesForge.Game.NarrationGuardGroundedTurnTest do
  @moduledoc """
  #1364: character replies stay grounded in the Chronicle facts of the turn.
  """
  use TalesForge.DataCase, async: true

  @moduletag :capture_log

  import Ecto.Query

  alias TalesForge.AdventureIds
  alias TalesForge.Game
  alias TalesForge.Game.CharacterTalk
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Schemas.SessionEvent

  setup do
    keeper = AdventureIds.keeper_id()
    {:ok, id} = CharacterTalk.open(AdventureIds.adventure_id())
    :ok = CharacterTalk.setup(id, keeper, %{witnesses: []})

    stock = AdventureIds.character(keeper)["stock"]
    item = Enum.find(stock, &(is_integer(&1["price_copper"]) and &1["price_copper"] > 0))

    %{id: id, keeper: keeper, item: item}
  end

  test "a spoken offer at a valid price passes unchanged", ctx do
    name = String.downcase(ctx.item["name"])
    price = TalesForge.World.money(ctx.item["price_copper"])
    reply = ~s(The keeper smiles. "The #{name} is #{price}.")

    result = say(ctx, "Good evening", reply)

    assert result.reply == reply
    assert events(ctx.id) == []
    assert facts_section(result) =~ "No coins moved"
  end

  for {name, reply, kind} <- [
        {"coin sweep", "The keeper swept the copper into her apron.", "coins"},
        {"eating", "You ate the {item} and smiled.", "goods"}
      ] do
    test "an invented #{name} is replaced and the prompt has the turn facts", ctx do
      name = String.downcase(ctx.item["name"])
      result = say(ctx, "Good evening", String.replace(unquote(reply), "{item}", name))

      assert result.reply == "#{name_of(ctx, ctx.keeper)} waits, and asks what you mean."
      assert [%{"found" => found}] = events(ctx.id)
      assert Enum.any?(found, &(&1["kind"] == unquote(kind)))

      section = facts_section(result)
      assert section =~ "- said: the character spoke to you."

      assert section =~
               "No coins moved and no items were served, given, taken, dropped, or consumed."
    end
  end

  test "a character who is not a trader is guarded too", ctx do
    other =
      AdventureIds.character_ids()
      |> Enum.find(fn id ->
        character = AdventureIds.character(id)
        id != ctx.keeper and List.wrap(character["stock"]) == []
      end)

    :ok = CharacterTalk.setup(ctx.id, other, %{witnesses: []})
    ctx = %{ctx | keeper: other}

    past = ~s(The soldier nods. "The silver you gave me buys you this much: ask your question.")
    assert say(ctx, "Tell me more", past).reply == past
    assert events(ctx.id) == []

    result = say(ctx, "Good evening", "The soldier pocketed the coins.")
    assert result.reply == "#{name_of(ctx, other)} waits, and asks what you mean."
    assert [_] = events(ctx.id)
  end

  test "a booked purchase allows narration of the exchange", ctx do
    player = Cast.player(ctx.id)
    before = Facts.purse(Chronicle.load(ctx.id), player)
    word = String.downcase(ctx.item["name"])

    reply =
      "The keeper swept the copper into her apron and served the #{word}. You ate the #{word}."

    result = say(ctx, "I'll take the #{word}", reply)

    assert before - Facts.purse(Chronicle.load(ctx.id), player) == ctx.item["price_copper"]
    assert result.reply == reply
    assert events(ctx.id) == []

    section = facts_section(result)
    assert section =~ "1 × #{ctx.item["name"]} moved to the character."
    assert section =~ "the character paid #{TalesForge.World.money(ctx.item["price_copper"])}."
    refute section =~ "No coins moved"

    later = say(ctx, "Good evening", reply)
    assert later.reply != reply
    assert [_] = events(ctx.id)
  end

  test "a booked gift of coins allows narration of the payment", ctx do
    player = Cast.player(ctx.id)
    before = Facts.purse(Chronicle.load(ctx.id), player)
    reply = "The keeper pocketed the coins."

    result = say(ctx, "Here's two copper for you", reply)

    assert before - Facts.purse(Chronicle.load(ctx.id), player) == 2
    assert result.reply == reply
    assert events(ctx.id) == []
    assert facts_section(result) =~ "the character paid 2 copper."
  end

  defp say(ctx, words, reply) do
    {:ok, result} =
      Game.say_to_character(
        %{game_id: ctx.id, slug: ctx.keeper, words: words},
        caller: fn _messages -> {:ok, reply} end
      )

    result
  end

  defp facts_section(result) do
    prompt = List.last(result.messages).content
    assert [_before, section] = String.split(prompt, "## What happened this turn\n", parts: 2)
    section
  end

  defp name_of(ctx, slug), do: Facts.name(Chronicle.load(ctx.id), Session.id(ctx.id, slug))

  defp events(id) do
    Repo.all(
      from e in SessionEvent,
        where: e.game_session_id == ^id and e.kind == "turn.narration_replaced",
        select: e.payload
    )
  end
end
