defmodule TalesForge.Game.CharacterVoice.WisTellsTest do
  @moduledoc """
  #1175: WIS gives free tells from character psyche and mind state in the
  dynamic per-turn prompt of talk turns and GM turns.
  """
  # async: false - runs real Talk.player/3 and Turn.run/3 turns with stubbed Jev/LLM
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  doctest TalesForge.Characters.Wisdom

  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.CharacterTalk.Capture
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Context
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn

  @aldo "aldo_of_brennick"
  @notice "## What you notice"
  @subtle_aldo "Aldo of Brennick hesitates"
  @strong_elin "Elin Harrow is visibly agitated."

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

    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, gut: tag))
  end

  defp open_with_wis(wis, trust) do
    {:ok, game_id} = GameTalk.open("tin_valley")
    on_exit(fn -> GameTalk.close(game_id) end)

    :ok =
      GameTalk.setup(game_id, @aldo, %{
        place: "valley_inn",
        items: [],
        witnesses: [],
        known: true,
        trust: trust
      })

    player = Repo.get!(GameCharacter, Cast.player(game_id))
    definition = put_in(player.definition || %{}, ["stats", "WIS"], wis)

    player
    |> Ecto.Changeset.change(stats: %{wis: wis}, definition: definition)
    |> Repo.update!()

    session = Sessions.get_session!(game_id)
    world = put_in(session.world_state, ["character", "stats", "WIS"], wis)
    session |> Ecto.Changeset.change(world_state: world) |> Repo.update!()

    game_id
  end

  defp run_turn(game_id, line, type) do
    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: line,
        action: %SingleAction{action_type: type}
      })

    opts = [adapters: Capture.adapters(true, nil)]
    opts = if type == :talk, do: Keyword.put(opts, :said, true), else: opts
    {:ok, _payload} = Turn.run(game_id, {line, action}, opts)
    {messages, _step} = Capture.drain()
    %{messages: messages, prompt: messages |> List.last() |> Map.get(:content, "")}
  end

  defp talk_turn(game_id, line) do
    stub_gut(:o5)
    player = Cast.player(game_id)
    said = Talk.player(game_id, player, line)
    assert {:said, _} = said.outcome
    run_turn(game_id, line, :talk)
  end

  defp voice_prefix(prompt) do
    [prefix, _] = String.split(prompt, "\n\n## Your mind right now\n", parts: 2)
    prefix
  end

  defp notice(prompt) do
    case String.split(prompt, @notice, parts: 2) do
      [_, rest] -> rest |> String.split("\n\n", parts: 2) |> hd()
      [_] -> ""
    end
  end

  defp gm_sections(game_id) do
    session = Sessions.get_session!(game_id)
    ctx = Context.build_gm_context(session)
    {Assemble.session_stable_section(ctx), Assemble.per_turn_section(ctx)}
  end

  describe "1. talk turn with a guarded character" do
    test "low WIS gets no free tell, average WIS only strong tells, high WIS subtle tells" do
      line = "/say Good evening, Aldo. to Aldo of Brennick"

      runs =
        for wis <- [7, 11, 16] do
          game_id = open_with_wis(wis, -0.5)
          turn = talk_turn(game_id, line)
          Map.put(turn, :wis, wis)
        end

      [low, avg, high] = runs

      refute low.prompt =~ @notice

      assert avg.prompt =~ @notice
      assert notice(avg.prompt) =~ @strong_elin
      refute notice(avg.prompt) =~ @subtle_aldo
      refute notice(avg.prompt) =~ "guarded purpose"

      assert high.prompt =~ @notice
      assert notice(high.prompt) =~ @subtle_aldo
      assert notice(high.prompt) =~ @strong_elin
      refute notice(high.prompt) =~ ~r/\d/
      refute notice(high.prompt) =~ ~r/mood|trust_delta|strategy|ocean|maslow|stall|neuroticism/

      assert voice_prefix(low.prompt) == voice_prefix(avg.prompt)
      assert voice_prefix(avg.prompt) == voice_prefix(high.prompt)
      refute voice_prefix(high.prompt) =~ @notice

      for turn <- runs do
        assert hd(turn.messages).role == "system"
        refute hd(turn.messages).content =~ @notice
      end
    end
  end

  describe "2. place look turn" do
    test "the GM dynamic per-turn prompt has the WIS tell for high WIS and none for low WIS" do
      results =
        for wis <- [7, 16] do
          game_id = open_with_wis(wis, -0.5)
          turn = run_turn(game_id, "/look", :look)
          {fixed, _} = gm_sections(game_id)
          %{wis: wis, prompt: turn.prompt, fixed: fixed, messages: turn.messages}
        end

      [low, high] = results

      refute low.prompt =~ @notice
      assert high.prompt =~ @notice
      assert notice(high.prompt) =~ @strong_elin
      assert notice(high.prompt) =~ "Aldo of Brennick keeps a polite manner"
      refute notice(high.prompt) =~ ~r/\d/

      assert low.fixed == high.fixed
      refute high.fixed =~ @notice
    end
  end
end
