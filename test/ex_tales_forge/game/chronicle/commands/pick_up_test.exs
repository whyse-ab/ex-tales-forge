defmodule TalesForge.Game.Chronicle.Commands.PickUpTest do
  @moduledoc """
  Issue #1172: picking up clue items in the Old mine tunnel (Tin Valley), by
  slash command and by free text, including plain aliases, plural groups and
  taking an open unowned container (decision 0101). No Jev, no LLM.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.Game
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.PickUp
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Chronicle.Talk.Read
  alias TalesForge.Game.Sessions
  alias TalesForge.Scenario

  defp move_to_old_adit(s) do
    seed(s, [%{"fact" => "at", "thing" => s.actor, "place" => "old_adit"}])
  end

  defp inventory_ids(s) do
    s |> rows() |> Facts.inventory(s.actor) |> Enum.map(& &1.id)
  end

  defp jev(answers), do: fn _menu -> {:ok, answers} end

  describe "slash /pick up at Old mine tunnel (Tin Valley)" do
    test "/pick up guild tally slip, wagon pin and water-gate pin move each item to inventory" do
      s =
        new(:tin_valley)
        |> move_to_old_adit()
        |> play([
          "/pick up guild tally slip",
          "/pick up wagon pin",
          "/pick up water-gate pin"
        ])

      assert Enum.all?(s.steps, &match?({:ok, _}, &1.outcome))
      ids = inventory_ids(s)
      assert "guild_tally_slip" in ids
      assert "wagon_pin" in ids
      assert "water_gate_pin" in ids

      assert Facts.quantity(rows(s), "guild_tally_slip", "waxed_cloth_bundle") == 0
      assert Facts.quantity(rows(s), "wagon_pin", "waxed_cloth_bundle") == 0
      assert Facts.quantity(rows(s), "water_gate_pin", "waxed_cloth_bundle") == 0
    end

    test "/pick up the bundle takes all three items and empties the bundle" do
      s =
        new(:tin_valley)
        |> move_to_old_adit()
        |> play(["/pick up the bundle"])

      assert {:ok, reply} = Scenario.last(s).outcome
      assert reply =~ "Iron water-gate pin"
      assert reply =~ "Wagon pin"
      assert reply =~ "Stamped Guild tally slip"
      assert reply =~ "waxed cloth bundle"

      ids = inventory_ids(s)
      assert "water_gate_pin" in ids
      assert "wagon_pin" in ids
      assert "guild_tally_slip" in ids

      s = play(s, ["/pick up the bundle"])
      assert_refused(s, "the waxed cloth bundle is empty")
    end

    test "/pick up pins takes both pins from the bundle" do
      s =
        new(:tin_valley)
        |> move_to_old_adit()
        |> play(["/pick up pins"])

      assert {:ok, reply} = Scenario.last(s).outcome
      assert reply =~ "Iron water-gate pin"
      assert reply =~ "Wagon pin"

      ids = inventory_ids(s)
      assert "water_gate_pin" in ids
      assert "wagon_pin" in ids
      refute "guild_tally_slip" in ids
    end

    test "/pick up of the locked crate or its items is refused as closed" do
      s =
        new(:tin_valley)
        |> move_to_old_adit()
        |> play(["/pick up crate"])

      assert_refused(s, "the crate is closed")

      s = play(s, ["/pick up guild orders"])
      assert_refused(s, "the crate is closed")

      s = play(s, ["/pick up lamp oil"])
      assert_refused(s, "the crate is closed")
    end

    test "/pick up of an owned open container is refused" do
      s = new(:tin_valley) |> play(["/pick up bar counter"])
      assert_refused(s, "that is Brenna Holt's; ask Brenna Holt for it")
    end
  end

  describe "free-text pickup routing and matching at Old mine tunnel" do
    test "Jev menu includes the open waxed cloth bundle at old_adit" do
      s = new(:tin_valley) |> move_to_old_adit()
      menu = Allowed.commands(rows(s), s.actor)
      assert "waxed cloth bundle" in menu.slots.item
    end

    test "I take the tally slip routes to PickUp with capitalized Jev option or alias fallback" do
      s = new(:tin_valley) |> move_to_old_adit()
      r = rows(s)

      assert {:ok, %Command{verb: :pick_up, what: {:all, "guild_tally_slip"}}} =
               Read.pick(
                 {r, s.actor},
                 "I take the tally slip",
                 jev(%{verb: "/pick up", item: "Stamped Guild tally slip"})
               )

      assert {:ok, %Command{verb: :pick_up, what: {:all, "guild_tally_slip"}}} =
               Read.pick(
                 {r, s.actor},
                 "I take the tally slip",
                 jev(%{verb: "/pick up", item: nil})
               )
    end

    test "I take the bundle routes to PickUp and takes all three items" do
      s = new(:tin_valley) |> move_to_old_adit()
      r = rows(s)

      for answers <- [
            %{verb: "/pick up", item: "waxed cloth bundle"},
            %{verb: "/pick up", item: nil}
          ] do
        assert {:ok, %Command{verb: :pick_up} = cmd} =
                 Read.pick({r, s.actor}, "I take the bundle", jev(answers))

        assert {:ok, _facts, reply} = PickUp.run(r, s.actor, cmd)
        assert reply =~ "Iron water-gate pin"
        assert reply =~ "Wagon pin"
        assert reply =~ "Stamped Guild tally slip"
      end
    end

    test "grab the pins routes to PickUp and takes both pins whether Jev picks one pin or nil" do
      s = new(:tin_valley) |> move_to_old_adit()
      r = rows(s)

      for answers <- [
            %{verb: "/pick up", item: nil},
            %{verb: "/pick up", item: "Iron water-gate pin"}
          ] do
        assert {:ok, %Command{verb: :pick_up} = cmd} =
                 Read.pick({r, s.actor}, "grab the pins", jev(answers))

        assert {:ok, _facts, reply} = PickUp.run(r, s.actor, cmd)
        assert reply =~ "Iron water-gate pin"
        assert reply =~ "Wagon pin"
      end
    end

    test "replaying Gentry's free-text pickups puts the clue items in the Character tab inventory" do
      s = new(:tin_valley) |> move_to_old_adit()

      prev_adapter = Application.get_env(:ex_tales_forge, :chronicle_talk)
      prev_reads = Application.get_env(:ex_tales_forge, :chronicle_talk_reads)
      prev_lines = Application.get_env(:ex_tales_forge, :chronicle_talk_lines)

      on_exit(fn ->
        Application.put_env(:ex_tales_forge, :chronicle_talk, prev_adapter)
        Application.put_env(:ex_tales_forge, :chronicle_talk_reads, prev_reads || %{})
        Application.put_env(:ex_tales_forge, :chronicle_talk_lines, prev_lines || [])
      end)

      Application.put_env(:ex_tales_forge, :chronicle_talk, TalesForge.Game.Chronicle.TalkStub)

      Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
        "I take the tally slip" => %{verb: "/pick up", item: "Stamped Guild tally slip"},
        "grab the pins" => %{verb: "/pick up", item: nil}
      })

      Application.put_env(:ex_tales_forge, :chronicle_talk_lines, [
        "You tuck the slip away.",
        "You pocket both iron pins."
      ])

      assert %{outcome: {:ok, _}} = Talk.player(s.session, s.actor, "I take the tally slip")
      assert %{outcome: {:ok, _}} = Talk.player(s.session, s.actor, "grab the pins")

      # Character tab reads inventory from session.world_state["character"]["inventory"]
      # populated by Game.put_goods/1 (Cast.goods/1).
      session = s.session |> Sessions.get_session!() |> Game.put_goods()
      goods_names = Enum.map(Cast.goods(s.session)[s.actor]["inventory"], & &1["name"])
      assert "Stamped Guild tally slip" in goods_names
      assert "Iron water-gate pin" in goods_names
      assert "Wagon pin" in goods_names

      tab_names =
        session.world_state
        |> get_in(["character", "inventory"])
        |> Enum.map(& &1["name"])

      assert "Stamped Guild tally slip" in tab_names
      assert "Iron water-gate pin" in tab_names
      assert "Wagon pin" in tab_names
    end
  end
end
