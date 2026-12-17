defmodule TalesForge.World.Perception.VisionTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.Game.Context
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Perception

  # #1029: the GM gets Marta as the character sees her, with no focus or stock.
  test "Crossroads GM prompt has Marta by appearance, no focus, stock or initiative internals" do
    {:ok, session} = Sessions.create_session(%{name: "Perception Crossroads"})
    prompt = Assemble.format_gm_prompt(Context.build_gm_context(session))

    assert prompt =~ "Sharp-eyed woman in her forties"
    refute prompt =~ "missing ledger"
    refute prompt =~ ~s("stock":)
    refute prompt =~ "initiative_emitted"
    refute prompt =~ "concern_wait_ticks"
    refute prompt =~ "runtime_state"
  end

  test "ordinary looks keep alert/prepared/scout in situation lines" do
    world = %{
      "situation_lines" => [
        "Brenna looks alert behind the bar.",
        "The square is prepared for market day.",
        "A guild scout waits by the well."
      ]
    }

    scrubbed = Perception.scrub_situation_lines(world, [])
    assert scrubbed["situation_lines"] == world["situation_lines"]
  end

  test "hidden scout events still strip alert/prepared/scout situation lines" do
    world = %{
      "situation_lines" => [
        "The nest is prepared and on alert; scouts out.",
        "You have just pushed through the inn door."
      ]
    }

    hidden = [
      %{
        "kind" => "player.failed_notice",
        "payload" => %{"what" => "approached from the west road; scouts unseen"}
      }
    ]

    scrubbed = Perception.scrub_situation_lines(world, hidden)
    assert scrubbed["situation_lines"] == ["You have just pushed through the inn door."]
  end
end
