defmodule TalesForge.Game.CharacterVoice.ChaTrustAndPricesTest do
  @moduledoc """
  #1174: CHA sets first-impression trust, scales trust drift in Mind, and
  drives copper price margins across quoting and buying.
  """
  # async: false - runs real Talk.player/3 and Turn.run/3 turns with stubbed Jev/LLM
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  doctest TalesForge.Characters.Charisma
  doctest TalesForge.World.Prices
  doctest TalesForge.World.Prices.Margin

  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.Characters.Charisma
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.CharacterTalk.Capture
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Say.Trade, as: SayTrade
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Context
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn
  alias TalesForge.World

  @aldo "aldo_of_brennick"
  @brenna "innkeep"

  @tags %{
    "threat" => :o3,
    "polite_inquiry" => :o5,
    "neutral" => :o7
  }

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    mode = Application.get_env(:ex_tales_forge, :intent_jev)

    on_exit(fn ->
      Application.put_env(:jev, :endpoints, endpoints)

      if mode,
        do: Application.put_env(:ex_tales_forge, :intent_jev, mode),
        else: Application.delete_env(:ex_tales_forge, :intent_jev)
    end)

    :ok
  end

  defp stub_gut(tag) do
    Application.put_env(:ex_tales_forge, :intent_jev, :on)

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )

    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, gut: @tags[tag]))
  end

  defp open_with_cha(cha, target_slug) do
    {:ok, game_id} = GameTalk.open("tin_valley")
    on_exit(fn -> GameTalk.close(game_id) end)

    :ok =
      GameTalk.setup(game_id, target_slug, %{
        place: "valley_inn",
        items: [],
        witnesses: [],
        known: true
      })

    set_player_cha(game_id, cha)
    game_id
  end

  defp set_player_cha(game_id, cha) do
    player_id = Cast.player(game_id)
    player = Repo.get!(GameCharacter, player_id)
    definition = put_in(player.definition || %{}, ["stats", "CHA"], cha)

    player
    |> Ecto.Changeset.change(stats: %{cha: cha}, definition: definition)
    |> Repo.update!()

    :ok
  end

  defp talk_turn(game_id, line, opts \\ []) do
    if tag = Keyword.get(opts, :gut), do: stub_gut(tag)

    player = Cast.player(game_id)
    said = Talk.player(game_id, player, line)
    assert {:said, _} = said.outcome

    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: line,
        action: %SingleAction{action_type: :talk}
      })

    {:ok, payload} =
      Turn.run(game_id, {line, action}, said: true, adapters: Capture.adapters(true, nil))

    {messages, step} = Capture.drain()
    %{said: said, payload: payload, messages: messages, step: step}
  end

  defp voice_prefix(messages) do
    user = List.last(messages).content
    [prefix, _] = String.split(user, "\n\n## Your mind right now\n", parts: 2)
    prefix
  end

  defp voice_tail(messages) do
    user = List.last(messages).content
    [_, rest] = String.split(user, "\n\n## Your mind right now\n", parts: 2)
    [tail, _] = String.split(rest, "\n\n## This turn\n", parts: 2)
    tail
  end

  defp gm_sections(game_id) do
    session = Sessions.get_session!(game_id)
    ctx = Context.build_gm_context(session)
    {Assemble.session_stable_section(ctx), Assemble.per_turn_section(ctx)}
  end

  describe "1. first-meeting starting trust and dynamic CHA cue" do
    test "unmet character starts at -0.25 / 0.0 / +0.25 and cue sits only in dynamic per-turn prompts" do
      runs =
        for {cha, expected_start} <- [{7, -0.25}, {11, 0.0}, {16, 0.25}] do
          game_id = open_with_cha(cha, @aldo)
          aldo_id = Session.id(game_id, @aldo)
          player_id = Cast.player(game_id)

          assert Relationships.score(aldo_id, player_id) == expected_start

          {gm_fixed, gm_turn} = gm_sections(game_id)
          turn = talk_turn(game_id, "/say Good evening, Aldo. to Aldo of Brennick")

          assert turn.step.deltas.trust_before == expected_start
          assert voice_tail(turn.messages) =~ Charisma.cue(cha)
          refute voice_prefix(turn.messages) =~ "First impression:"

          assert gm_turn =~ "## First impression"
          assert gm_turn =~ Charisma.cue(cha)
          refute gm_fixed =~ "First impression"

          %{cha: cha, voice_prefix: voice_prefix(turn.messages), gm_fixed: gm_fixed}
        end

      [low, avg, high] = runs
      assert low.voice_prefix == avg.voice_prefix
      assert avg.voice_prefix == high.voice_prefix
      assert low.gm_fixed == avg.gm_fixed
      assert avg.gm_fixed == high.gm_fixed
    end
  end

  describe "2. trust drift on a social stumble and polite recovery" do
    test "low CHA loses more trust on provocation and high CHA recovers faster on polite follow-up" do
      low_game = open_with_cha(7, @aldo)
      high_game = open_with_cha(16, @aldo)

      low_provoke =
        talk_turn(low_game, "/say Tell me the truth or else. to Aldo of Brennick", gut: "threat")

      high_provoke =
        talk_turn(high_game, "/say Tell me the truth or else. to Aldo of Brennick", gut: "threat")

      low_after_provoke =
        Relationships.score(Session.id(low_game, @aldo), Cast.player(low_game))

      high_after_provoke =
        Relationships.score(Session.id(high_game, @aldo), Cast.player(high_game))

      low_drop = low_provoke.step.deltas.trust_before - low_after_provoke
      high_drop = high_provoke.step.deltas.trust_before - high_after_provoke

      assert low_drop > high_drop
      assert_in_delta low_drop, 0.3125, 1.0e-4
      assert_in_delta high_drop, 0.1875, 1.0e-4

      _low_polite =
        talk_turn(low_game, "/say I am sorry, I spoke out of turn. to Aldo of Brennick",
          gut: "polite_inquiry"
        )

      _high_polite =
        talk_turn(high_game, "/say I am sorry, I spoke out of turn. to Aldo of Brennick",
          gut: "polite_inquiry"
        )

      low_after_polite =
        Relationships.score(Session.id(low_game, @aldo), Cast.player(low_game))

      high_after_polite =
        Relationships.score(Session.id(high_game, @aldo), Cast.player(high_game))

      low_gain = low_after_polite - low_after_provoke
      high_gain = high_after_polite - high_after_provoke

      assert high_gain > low_gain
      assert_in_delta low_gain, 0.0375, 1.0e-4
      assert_in_delta high_gain, 0.0625, 1.0e-4
    end
  end

  describe "3. trust-driven quote and purchase agree to the exact copper" do
    test "first-meeting quote, stock block, and purchase match +20% / 0% / -10% formatted via World.money/1" do
      for {cha, expected_copper} <- [{7, 36}, {11, 30}, {16, 27}] do
        game_id = open_with_cha(cha, @brenna)
        player = Cast.player(game_id)
        brenna = Session.id(game_id, @brenna)
        expected_money = World.money(expected_copper)

        # Character stock block agrees
        stock = Cast.stock(game_id, [@brenna])[@brenna]
        room = Enum.find(stock, &(&1["id"] == "room_night"))
        assert room["price_copper"] == expected_copper

        # Price question quotes and opens offer at the exact trust-adjusted copper
        quote_said =
          Talk.player(game_id, player, "/say How much is a room for the night? to Brenna Holt")

        assert {:said, quote_line} = quote_said.outcome
        assert quote_line =~ expected_money

        rows_after_quote = Chronicle.load(game_id)
        open_offer = Offers.open(rows_after_quote, player)
        assert open_offer.copper == expected_copper

        say_trade =
          SayTrade.of(rows_after_quote, %{
            "speaker" => player,
            "listener" => brenna,
            "words" => "How much is a room for the night?"
          })

        assert say_trade.offer.copper == expected_copper
        assert say_trade.heard =~ expected_money

        # Buying deducts the exact quoted copper and formats the Chronicle memory via World.money/1
        purse_before = Facts.purse(rows_after_quote, player)

        buy_said =
          Talk.player(game_id, player, "/say I'll take the room for the night to Brenna Holt")

        assert {:said, buy_line} = buy_said.outcome
        assert buy_line =~ expected_money

        rows_after_buy = Chronicle.load(game_id)
        assert purse_before - Facts.purse(rows_after_buy, player) == expected_copper

        # Character sheet stock block formats the trust-adjusted price via World.money/1
        sheet =
          TalesForge.Characters.sheet(game_id, @brenna, stock: Cast.stock(game_id, [@brenna]))

        assert sheet =~ expected_money
      end
    end

    test "provoking a trader removes the high-CHA discount and moves both quote and buy to +20%" do
      game_id = open_with_cha(16, @brenna)
      player = Cast.player(game_id)
      brenna = Session.id(game_id, @brenna)

      # Provoke Brenna until persisted trust drops to <= -0.2
      Enum.reduce_while(1..6, :ok, fn n, _acc ->
        _turn =
          talk_turn(
            game_id,
            "/say You are cheating everyone here, turn #{n}. to Brenna Holt",
            gut: "threat"
          )

        if Relationships.score(brenna, player) <= -0.2,
          do: {:halt, :ok},
          else: {:cont, :ok}
      end)

      assert Relationships.score(brenna, player) <= -0.2

      expected_copper = 36
      expected_money = World.money(expected_copper)

      quote_said =
        Talk.player(game_id, player, "/say How much is a room for the night? to Brenna Holt")

      assert {:said, quote_line} = quote_said.outcome
      assert quote_line =~ expected_money

      purse_before = Facts.purse(Chronicle.load(game_id), player)

      buy_said =
        Talk.player(game_id, player, "/say I'll take the room for the night to Brenna Holt")

      assert {:said, buy_line} = buy_said.outcome
      assert buy_line =~ expected_money
      assert purse_before - Facts.purse(Chronicle.load(game_id), player) == expected_copper
    end
  end
end
