defmodule TalesForgeWeb.StoryManuscriptTest do
  @moduledoc """
  `PlayComponents.narrative_panel/1` renders the story for both skins from one
  template. The only difference with the Living Manuscript skin on is the
  `data-ms-role` attribute on each entry (and on the streaming reply), which
  `manuscript.css` styles the story by, the player's heading ("You said"), the
  input's placeholder and the Act button's label ("Write"). Off, the markup is
  byte-identical to what it was before the skin.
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

  defp story(extra) do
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

  test "off (the default), no role hook is rendered and nothing says manuscript" do
    html = story([])

    assert roles(html) == []
    refute html =~ "data-ms-role"
    refute html =~ "manuscript"
    assert html == story(ui_manuscript: false)
  end

  test "on, each entry and the streaming reply carry their role" do
    assert roles(story(ui_manuscript: true)) ==
             ~w(scene player gm npc thought gm)
  end

  test "on, the hook, \"You said\", the placeholder and Write are the only differences from off" do
    on = story(ui_manuscript: true, character_name: "Elara Voss", thinking: false)

    undone =
      on
      |> String.replace(~r/ data-ms-role="\w+"/, "")
      |> String.replace("You said", "You")
      |> String.replace("Speak as Elara Voss, or describe what you do…", "What do you do?")
      |> String.replace("Write", "Act")

    assert undone == story(thinking: false)
  end

  test "off, a character name changes nothing: the placeholder and Act are as before" do
    html = story(character_name: "Elara Voss", thinking: false)

    assert html == story(thinking: false)
    assert html =~ ~s(placeholder="What do you do?")
    assert text?(html, "Act")
    refute html =~ "Write"
    refute html =~ "You said"
  end

  test "on, the player is headed \"You said\", the input names the character, Act reads Write" do
    html = story(ui_manuscript: true, character_name: "Elara Voss", thinking: false)

    assert text?(html, "You said")
    assert html =~ ~s(placeholder="Speak as Elara Voss, or describe what you do…")
    assert text?(html, "Write")
    refute text?(html, "Act")
  end

  test "on, a character without a name keeps the old placeholder" do
    for name <- [nil, ""] do
      assert story(ui_manuscript: true, character_name: name) =~
               ~s(placeholder="What do you do?")
    end
  end

  test "on, a dead or loading player keeps today's placeholder text" do
    assert story(ui_manuscript: true, character_name: "Elara", session_status: "dead") =~
             ~s(placeholder="You are dead.")

    assert story(ui_manuscript: true, character_name: "Elara", scene_loading: true) =~
             ~s(placeholder="Wait for the scene…")
  end

  test "on, the roll line and the heading text are still there for the skin to style" do
    html = story(ui_manuscript: true)

    assert html =~ "data-roll-line"
    assert html =~ "Insight 40: success"
    assert html =~ "You arrive at Tin Valley"
    assert html =~ "Game Master"
  end
end
