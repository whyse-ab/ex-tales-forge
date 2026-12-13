defmodule TalesForge.Game.GMOpeningPromptTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.Game.Context
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.World.Schemas.Scene

  test "GM turn prompt includes the opening scene, clearly labelled" do
    {:ok, session} = GameSessions.create_session(%{name: "GM Opening Prompt"})

    opening =
      TalesForge.World.Scenes.opening(session.id) ||
        Repo.insert!(%Scene{
          game_session_id: session.id,
          location_id: "weary_pilgrim",
          location_name: "The Weary Pilgrim",
          narrative: "Smoke curls under the low beams as you push through the door."
        })

    # Make the narrative distinctive so we know the prompt carried this row.
    {:ok, opening} =
      opening
      |> Ecto.Changeset.change(%{
        narrative: "UNIQUE_OPENING_MARKER: Marta glances up as you push through the door.",
        location_name: "The Weary Pilgrim"
      })
      |> Repo.update()

    prompt = Assemble.format_gm_prompt(Context.build_gm_context(session))

    assert prompt =~ "## Opening scene (The Weary Pilgrim) — already told to the player"
    assert prompt =~ "This is how the session began. Do not rewrite or re-narrate it."
    # After a move the opening is history: the per-turn "Scene now" wins.
    refute prompt =~ "respond to their action from here"
    assert prompt =~ "UNIQUE_OPENING_MARKER"
    assert prompt =~ opening.narrative
  end

  test "GM prompt omits the opening section when no scene exists yet" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, session} = GameSessions.create_session(%{name: "GM Opening Missing"})
      assert TalesForge.World.Scenes.opening(session.id) == nil

      prompt = Assemble.format_gm_prompt(Context.build_gm_context(session))

      refute prompt =~ "## Opening scene — already told"
      refute prompt =~ "already told to the player"
    end)
  end
end
