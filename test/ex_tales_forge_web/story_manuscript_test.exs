defmodule TalesForgeWeb.StoryManuscriptTest do
  @moduledoc """
  `PlayComponents.narrative_panel/1` renders the story as manuscript prose:
  each entry carries `data-ms-role`, a player's line is headed "You said",
  the input names the character and the button reads "Write".
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias TalesForgeWeb.PlayLive.GmReveal
  alias TalesForgeWeb.PlayComponents

  @entries [
    {"entries-1", %{id: 1, role: "scene", location_name: "Tin Valley", text: "Rain on slate."}},
    {"entries-2", %{id: 2, role: "player", text: "I knock."}},
    {"entries-3", %{id: 3, role: "gm", text: "The door opens.", roll: "Insight 40: success"}},
    {"entries-4", %{id: 4, role: "npc", npc_name: "Old Mara", text: "Come in."}},
    {"entries-5", %{id: 5, role: "thought", text: "Odd."}}
  ]

  defp story(extra \\ []) do
    render_component(
      &PlayComponents.narrative_panel/1,
      Keyword.merge(
        [
          streams: %{entries: @entries},
          scene_loading: false,
          thinking: true,
          input_disabled: false,
          gm_reveal: GmReveal.from_config()
        ],
        extra
      )
    )
  end

  defp text?(html, text), do: Regex.match?(~r/>\s*#{Regex.escape(text)}\s*</, html)

  defp roles(html), do: Regex.scan(~r/data-ms-role="(\w+)"/, html) |> Enum.map(&List.last/1)

  test "each entry and the streaming reply carry their role" do
    assert roles(story()) == ~w(scene player gm npc thought gm)
  end

  test "the player is headed \"You said\", the input names the character, the button reads Write" do
    html = story(character_name: "Elara Voss", thinking: false)

    assert text?(html, "You said")
    assert html =~ ~s(placeholder="Speak as Elara Voss, or describe what you do…")
    assert text?(html, "Write")
    refute text?(html, "Act")
  end

  test "a character without a name keeps the generic placeholder" do
    for name <- [nil, ""] do
      assert story(character_name: name) =~ ~s(placeholder="What do you do?")
    end
  end

  test "a dead or loading player keeps today's placeholder text" do
    assert story(character_name: "Elara", session_status: "dead") =~
             ~s(placeholder="You are dead.")

    assert story(character_name: "Elara", scene_loading: true) =~
             ~s(placeholder="Wait for the scene…")
  end

  test "the input carries a short placeholder for narrow screens when a character is present" do
    html = story(character_name: "Elara Voss")

    assert html =~ ~s(data-short-placeholder="Speak as Elara Voss…")
    assert html =~ ~s(data-full-placeholder="Speak as Elara Voss, or describe what you do…")
  end

  test "the short placeholder is absent when the scene loads, the player is dead, or there is no name" do
    refute story(character_name: "Elara", scene_loading: true) =~ "data-short-placeholder"
    refute story(character_name: "Elara", session_status: "dead") =~ "data-short-placeholder"

    for name <- [nil, ""] do
      refute story(character_name: name) =~ "data-short-placeholder"
    end
  end

  test "the roll line and the heading text are still there for the skin to style" do
    html = story()

    assert html =~ "data-roll-line"
    assert html =~ "Insight 40: success"
    assert html =~ "You arrive at Tin Valley"
    assert html =~ "Game Master"
  end

  # #1016: the engine's reply is plain story prose, with no "Narrator" heading
  # and no grey box.
  test "the engine's reply is plain prose with no Narrator box" do
    engine = {"entries-6", %{id: 6, role: "engine", text: "You buy the stew for 5 copper."}}
    html = story(streams: %{entries: [engine]}, thinking: false)

    assert html =~ "You buy the stew for 5 copper."
    refute html =~ "Narrator"
    assert html =~ ~r/data-ms-role="engine">\s*<div class="text-sm text-\[var\(--paper-ink\)\]">/
  end
end
