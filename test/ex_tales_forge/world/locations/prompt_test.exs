defmodule TalesForge.World.Locations.PromptTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Prompt.Sections.Surroundings
  alias TalesForge.Game.Adapters
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Gm
  alias TalesForge.Game.Mechanics
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Reactions
  alias TalesForge.Game.Run
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Locations
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions

  doctest TalesForge.AI.Prompt.Sections.Surroundings

  @door %Position{grid_id: "valley_inn", cell: {9, 0, 0}, facing: :s}

  test "in the Valley Inn the character sees the room from its stored position" do
    lines = Locations.Prompt.surroundings(world(@door))

    assert lines =~ ~r/^ahead: .*open hearth 6 m/m
    assert lines =~ ~r/^left: .*stairs up/m
    refute lines =~ "kitchen hearth"
  end

  test "the view turns with the stored facing" do
    lines = Locations.Prompt.surroundings(world(%Position{@door | cell: {9, 8, 0}, facing: :n}))
    assert lines =~ ~r/^ahead: .*main door/m
  end

  test "a character with no position has no surroundings" do
    assert Locations.Prompt.surroundings(world(nil)) == nil
  end

  defp world(pos) do
    %{"adventure_id" => "tin_valley", "character" => %{"id" => "pc"}}
    |> Positions.put("pc", pos)
  end

  test "the section renders the surroundings, and nothing without them" do
    ctx = %TalesForge.AI.Prompt.Ctx{
      flags: %{},
      data: %{surroundings: "ahead: open hearth 6 m"}
    }

    assert :surroundings in TalesForge.AI.Prompt.Profile.ids(%{ctx | call: :gm})
    assert Surroundings.render(ctx) =~ "## Around the character (from the map)\n"
    assert Surroundings.render(%{ctx | data: %{surroundings: nil}}) == nil
  end

  test "the GM prompt of a Tin Valley turn has the view" do
    {:ok, session} = Sessions.create_session(%{name: "Grid", adventure_id: "tin_valley"})
    prompt = gm_prompt(session)
    assert prompt =~ "## Around the character (from the map)"
    assert prompt =~ "open hearth 6 m"
  end

  # The map is the server's. The GM gets the words of the view, never the
  # grid itself: not a row of any grid file, not a stored position.
  test "the GM prompt never carries the grid" do
    {:ok, session} = Sessions.create_session(%{name: "Grid", adventure_id: "tin_valley"})
    prompt = gm_prompt(session)

    rows =
      for file <- Path.wildcard("priv/adventures/tin_valley/world/grids/**/*.txt"),
          row <- file |> File.read!() |> String.split("\n"),
          String.length(row) >= 10,
          do: row

    assert rows != []
    leaked = Enum.filter(rows, &String.contains?(prompt, &1))

    assert leaked == [],
           "the GM prompt carries grid rows #{inspect(leaked)}; send the view text only"

    for key <- ~w(grid_id positions facing),
        do: refute(prompt =~ key, "the GM prompt carries the grid field #{key}")
  end

  defp gm_prompt(session) do
    me = self()

    adapters = %Adapters{
      gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages} ->
        send(me, {:gm, Enum.map_join(messages, "\n", & &1.content)})
        {:ok, %TalesForge.Game.Structs.GMStructuredResponse{narrative: "The fire crackles."}}
      end,
      stream: fn _id, _chunk -> :ok end
    }

    action = %TalesForge.Game.Structs.PlayerAction{
      overall_intent: "look around",
      action: %TalesForge.Game.Structs.SingleAction{action_type: :observe, target: nil}
    }

    {session, 1}
    |> Run.new({"look around", action}, role: :playtest, adapters: adapters)
    |> PremiseCheck.Step.check()
    |> Mechanics.apply()
    |> Reactions.react()
    |> Place.settle()
    |> Prompt.build()
    |> Gm.narrate()

    assert_received {:gm, text}
    text
  end
end
