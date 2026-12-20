defmodule TalesForge.Game.Chronicle.GoTest do
  @moduledoc """
  `/go <place>` (#947): moving to a place is a typed command on the fact
  chronicle. It checks the route, books a `move` fact and an `at` fact, and the
  narrator only tells the way and the arrival. After this, `/go` is the only
  way a character changes place.
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Processor.Scene, as: SceneProcessor
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn
  alias TalesForge.Repo

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Go", adventure_id: "tin_valley"})
    %{id: session.id, me: Cast.player(session.id)}
  end

  defp go(id, me, command), do: Game.slash_command(id, me, command)
  defp rows(id), do: Chronicle.load(id)
  defp world(id), do: Repo.get!(GameSession, id).world_state
  defp facts(id, fact), do: for(r <- rows(id), r.payload["fact"] == fact, do: r.payload)
  defp refusals(id), do: for(r <- rows(id), r.kind == "chronicle.refusal", do: r.payload)
  defp chronicle_tick(id), do: Facts.tick(rows(id))
  defp place(id, me), do: Facts.place(rows(id), me)

  defp row_place(_id, me),
    do: Repo.one!(from c in GameCharacter, where: c.id == ^me, select: c.location_id)

  defp turn_count(id),
    do:
      Repo.aggregate(
        from(t in TalesForge.Game.Schemas.Turn, where: t.game_session_id == ^id),
        :count
      )

  describe "a move" do
    for command <- ["/go market square", "/walk to the square", "/go to market square"] do
      test "#{command} from the Valley Inn books a move and an at fact", %{id: id, me: me} do
        assert %{outcome: {:ok, _}} = go(id, me, unquote(command))

        assert [%{"who" => ^me, "from" => "valley_inn", "to" => "market_square"}] =
                 facts(id, "move")

        assert List.last(facts(id, "at"))["place"] == "market_square"
        assert place(id, me) == "market_square"
        assert row_place(id, me) == "market_square"
        assert world(id)["location_id"] == "market_square"

        assert Sessions.get_session!(id).world_state["character"]["location_id"] ==
                 "market_square"

        assert world(id)["location_name"] == "Market Square"
      end
    end

    test "after the move, /look and the people seen are those of Market Square", %{
      id: id,
      me: me
    } do
      go(id, me, "/go market square")
      assert world(id)["present_npcs"] == ~w(guild_man_2 guild_steward lem_drury)
      assert %{outcome: {:ok, _}} = go(id, me, "/look")
    end

    test "/go out from the inn goes to Tin Valley village", %{id: id, me: me} do
      assert %{outcome: {:ok, _}} = go(id, me, "/go out")
      assert place(id, me) == "tin_valley_village"
      assert world(id)["location_id"] == "tin_valley_village"
    end

    test "a move advances the world clock by the ticks of the move fact", %{id: id, me: me} do
      before = world(id)["world_tick"]
      go(id, me, "/go market square")
      [%{"ticks" => ticks}] = facts(id, "move")
      assert world(id)["world_tick"] == before + ticks
    end

    test "region-scale travel charges its travel ticks on the chronicle tick and the world clock",
         %{id: id, me: me} do
      chronicle_before = chronicle_tick(id)
      world_before = world(id)["world_tick"]

      assert %{outcome: {:ok, _}} = go(id, me, "/go cut above the nest")
      move = List.last(facts(id, "move"))
      assert move["to"] == "orc_approach"
      assert move["ticks"] >= 2
      assert chronicle_tick(id) == chronicle_before + move["ticks"]
      assert world(id)["world_tick"] == world_before + move["ticks"]
    end

    test "a route past a checkpoint stops at the checkpoint", %{id: id, me: me} do
      assert %{outcome: {:ok, _}} = go(id, me, "/go out")
      assert %{outcome: {:ok, _}} = go(id, me, "/go orc nest")
      assert place(id, me) == "orc_approach"
    end

    test "the next scene step asks for no second arrival scene", %{id: id, me: me} do
      go(id, me, "/go market square")
      assert world(id)["last_scene_location"] == "market_square"
      refute SceneProcessor.needs_scene?(world(id))
    end
  end

  describe "the narrator" do
    test "gets the move fact and what the character sees, and no grid or map", %{
      id: id,
      me: me
    } do
      %{narration: narration} = go(id, me, "/go market square")
      text = inspect(narration, limit: :infinity, pretty: false)

      assert Enum.any?(narration.facts, &(&1.payload["fact"] == "move"))
      assert Map.has_key?(narration.perceives, :people)
      refute text =~ "grid"
      refute text =~ "\"map\""
      refute text =~ "positions"
    end
  end

  describe "a refusal" do
    for {command, reason} <- [
          {"/go dragon", "there's no dragon you know of"},
          {"/go valley inn", "you are already at Valley Inn"}
        ] do
      test "#{command} books one refusal, moves nothing and uses no tick", %{id: id, me: me} do
        chronicle_before = chronicle_tick(id)
        world_before = world(id)["world_tick"]
        turns_before = turn_count(id)

        assert %{outcome: {:refused, said}} = go(id, me, unquote(command))
        assert said =~ unquote(reason)

        assert [%{"reason" => unquote(reason)}] = refusals(id)
        assert facts(id, "move") == []
        assert place(id, me) == "valley_inn"
        assert world(id)["location_id"] == "valley_inn"
        assert chronicle_tick(id) == chronicle_before
        assert world(id)["world_tick"] == world_before
        assert turn_count(id) == turns_before
      end
    end
  end

  describe "/go alone" do
    test "asks for the place, books nothing and uses no tick", %{id: id, me: me} do
      chronicle_before = chronicle_tick(id)
      world_before = world(id)["world_tick"]
      turns_before = turn_count(id)

      assert %{outcome: {:clarify, _}} = go(id, me, "/go")

      assert refusals(id) == []
      assert facts(id, "move") == []
      assert chronicle_tick(id) == chronicle_before
      assert world(id)["world_tick"] == world_before
      assert turn_count(id) == turns_before
    end
  end

  describe "free text" do
    test "\"I walk to the tavern\" that Jev reads as /go valley inn moves through /go", %{
      id: id
    } do
      Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
        "I walk to the tavern" => "/go valley inn"
      })

      on_exit(fn -> Application.delete_env(:ex_tales_forge, :chronicle_talk_reads) end)

      go(id, Cast.player(id), "/go market square")
      assert {:ok, %{status: :chronicle}} = Sessions.submit_message(id, "I walk to the tavern")

      assert [%{"to" => "market_square"}, %{"from" => "market_square", "to" => "valley_inn"}] =
               facts(id, "move")

      assert world(id)["location_id"] == "valley_inn"
    end

    test "Jev's catalogue offers /go for each place the actor can name", %{id: id, me: me} do
      lines = Allowed.commands(rows(id), me)
      assert TalesForge.ChronicleMenu.line?(rows(id), me, lines, "/go market square")
      assert TalesForge.ChronicleMenu.line?(rows(id), me, lines, "/go valley inn")
    end
  end

  describe "a move intent that reaches the turn" do
    test "moves no one", %{id: id} do
      action = %PlayerAction{
        overall_intent: "I walk to the market square",
        action: %SingleAction{action_type: :move, target: "market_square", parameters: %{}}
      }

      assert {:ok, _} =
               Turn.run(id, {"I walk to the market square", PlayerAction.encode(action)})

      assert world(id)["location_id"] == "valley_inn"
      assert facts(id, "move") == []
    end
  end

  describe "an NPC actor" do
    test "can /go with the same checks", %{id: id} do
      npc =
        Repo.one!(
          from c in GameCharacter,
            where: c.game_session_id == ^id and c.slug == "guild_steward",
            select: c.id
        )

      assert place(id, npc) == "market_square"
      assert {{:ok, _}, _} = ChronicleTyped.resolve(id, npc, "/go valley inn")
      assert place(id, npc) == "valley_inn"
      assert row_place(id, npc) == "valley_inn"

      assert {{:refused, said}, _} = ChronicleTyped.resolve(id, npc, "/go valley inn")
      assert said =~ "you are already at Valley Inn"

      assert {{:refused, said}, _} = ChronicleTyped.resolve(id, npc, "/go dragon")
      assert said =~ "there's no dragon you know of"
    end
  end
end
