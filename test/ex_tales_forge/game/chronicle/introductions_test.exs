defmodule TalesForge.Game.Chronicle.IntroductionsTest do
  @moduledoc """
  Issue #1023: a name is a fact. The player character knows a name only
  after a `knows` fact: at the start (`known_at_start` of the pack), or when
  Jev reads in the GM reply that a person gives a name. Until then the GM
  and the player get the appearance.
  """
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  alias TalesForge.Characters
  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Context
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn

  @people ~w(innkeep marit_harrow)
  @intro ~s(The woman at the bar wipes her hands. "I'm Brenna Holt. This is my inn.")
  @other ~s(The woman nods to the hearth. "That is Marit Harrow, our headwoman.")
  @nothing "The woman at the bar wipes a mug and smiles."

  setup do
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :chronicle_talk_names) end)
  end

  defp tin_valley(known_at_start \\ nil) do
    {:ok, session} = Sessions.create_session(%{name: "Knows", adventure_id: "tin_valley"})
    clear_chronicle!(session.id)
    if known_at_start, do: put_stored_world!(session.id, "known_at_start", known_at_start)
    _started = Chronicle.run(session.id, :start)
    Sessions.get_session!(session.id)
  end

  defp knows?(session, slug),
    do:
      Names.knows?(
        Chronicle.load(session.id),
        Cast.player(session.id),
        Session.id(session.id, slug)
      )

  defp names(map), do: Application.put_env(:ex_tales_forge, :chronicle_talk_names, map)

  # One turn through `Turn.run/3`: the GM writes `narrative`.
  defp play(session, narrative) do
    adapters = %Effects{
      gm: fn _gm_turn -> {:ok, %GMReply{narrative: narrative}} end,
      stream: fn _id, _chunk -> :ok end,
      store: &Persist.persist/1
    }

    speak = %SingleAction{action_type: :speak, target: "innkeep"}
    action = PlayerAction.encode(%PlayerAction{overall_intent: "Hello", action: speak})
    {:ok, _payload} = Turn.run(session.id, {"Hello", action}, adapters: adapters, role: :playtest)
  end

  # "Scene now" and "Present people" of the GM prompt of `session`.
  defp gm_people(session) do
    context = Context.build_gm_context(session)
    present = context.intent_context["present_npcs"]

    Context.scene_now_section(context) <>
      Characters.gm_sections(session.id, present, strangers: context.strangers)
  end

  describe "at the start" do
    test "Swords of Tin Valley knows the hired swords and Old Rook at start, and no one else here" do
      session = tin_valley()

      assert TalesForge.World.Pack.materialize("tin_valley")["known_at_start"] ==
               ~w(elin_harrow ness_corrow aldo_of_brennick old_rook)

      for slug <- ~w(elin_harrow ness_corrow aldo_of_brennick old_rook),
          do: assert(knows?(session, slug), slug)

      for slug <- @people, do: refute(knows?(session, slug), slug)
    end

    test "a pack with known_at_start: [innkeep] books knows for Brenna only" do
      session = tin_valley(["innkeep"])

      assert knows?(session, "innkeep")
      for slug <- @people -- ["innkeep"], do: refute(knows?(session, slug), slug)
    end
  end

  describe "a name in the GM reply (Jev)" do
    test "Brenna gives her name: knows is booked for Brenna" do
      session = tin_valley()
      names(%{@intro => "Brenna Holt"})

      play(session, @intro)

      assert knows?(session, "innkeep")
      refute knows?(session, "marit_harrow")
    end

    test "a line with no name books nothing" do
      session = tin_valley()
      names(%{@intro => "Brenna Holt"})
      before = Facts.facts(Chronicle.load(session.id), "knows")

      play(session, @nothing)

      assert Facts.facts(Chronicle.load(session.id), "knows") == before
      refute knows?(session, "innkeep")
    end

    test "someone else names Marit: knows is booked for Marit" do
      session = tin_valley()
      names(%{@other => "Marit Harrow"})

      play(session, @other)

      assert knows?(session, "marit_harrow")
      refute knows?(session, "innkeep")
    end
  end

  describe "only a person here (#1203)" do
    @absent ~s(The woman nods to the door. "Wil Carrow works the yard out there.")
    @osric ~s(The man in the guild coat bows. "Osric Vane, steward of the guild.")

    defp met?(session, name),
      do: Enum.any?(TalesForge.Game.memories(session.id), &(&1["title"] =~ "Met #{name}"))

    test "a name of an absent person books no knows and no Met memory" do
      session = tin_valley()
      names(%{@absent => "Wil Carrow"})

      play(session, @absent)

      refute knows?(session, "wil_carrow")
      refute met?(session, "Wil Carrow")
    end

    test "a person here who gives the name: knows and the Met memory are booked" do
      session = tin_valley()
      at = %{"fact" => "at", "thing" => Cast.player(session.id), "place" => "market_square"}
      _ = Chronicle.run(session.id, {:seed, [at]})
      names(%{@osric => "Osric Vane"})

      play(session, @osric)

      assert knows?(session, "guild_steward")

      assert Enum.any?(
               TalesForge.Game.memories(session.id),
               &(&1["title"] == "Met Osric Vane" and &1["text"] =~ "Market Square")
             )
    end
  end

  describe "the GM prompt" do
    test "the GM system prompt forbids a made-up name for a stranger" do
      assert TalesForge.AI.Prompt.Files.gm_system() =~
               "Never invent a name or alias for a stranger whose name is not in the facts."
    end

    test "a new Tin Valley session has no unknown name in Scene now or in the Present people" do
      text = gm_people(tin_valley())
      [scene, people] = String.split(text, "## Present people", parts: 2)

      assert scene =~ "rolled sleeves dusted with flour"
      assert scene =~ ~r/\(person_\d+\)/

      for name <- ["Brenna Holt", "Marit Harrow", "(innkeep)", "(marit_harrow)"],
          do: refute(scene =~ name, name)

      blocks = people |> String.split("\n", parts: 2) |> List.last() |> json()
      brenna = Enum.find(blocks, &(&1["appearance"] =~ "rolled sleeves dusted with flour"))

      assert Map.keys(brenna) == ["appearance", "id"]
      assert brenna["id"] =~ ~r/^person_\d+$/
      refute people =~ ~r/brenna holt/i
      refute people =~ "own_name"
      refute people =~ ~s("id": "innkeep")
    end

    test "after knows, the name is in Scene now and in the block" do
      session = tin_valley(["innkeep"])
      text = gm_people(session)

      assert text =~ "Present: "
      assert text =~ "Brenna Holt (innkeep)"
      assert text =~ ~s("name": "Brenna Holt")
      refute text =~ "own_name"
    end
  end

  describe "the Present panel" do
    test "an unknown person shows the appearance; after knows, the name" do
      session = tin_valley()
      cast = Characters.cast(session.id)

      panel = fn ->
        TalesForge.Game.present_npcs(
          session.world_state,
          cast,
          TalesForge.Game.strangers(session.id)
        )
      end

      brenna = Enum.find(panel.(), &(&1.id == "innkeep"))
      assert brenna.name == "Stout woman in a flour-dusted apron"
      assert brenna.title =~ "rolled sleeves dusted with flour"
      assert %{role: nil, known?: false} = brenna
      refute Enum.any?(panel.(), &(&1.name == "Brenna Holt"))

      Chronicle.run(
        session.id,
        {:know, Cast.player(session.id), Session.id(session.id, "innkeep")}
      )

      assert %{name: "Brenna Holt", role: "innkeep", known?: true} =
               Enum.find(panel.(), &(&1.id == "innkeep"))
    end
  end

  defp json(text) do
    [json | _] = String.split(text, "\n## ", parts: 2)
    Jason.decode!(json)
  end
end
