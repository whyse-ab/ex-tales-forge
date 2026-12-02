defmodule TalesForgeWeb.StoryManuscriptTest do
  @moduledoc """
  `PlayComponents.narrative_panel/1` renders the story for both skins from one
  template. The only difference with the Living Manuscript skin on is the
  `data-ms-role` attribute on each entry (and on the streaming reply), which
  `manuscript.css` styles the story by. Off, the markup is byte-identical to
  what it was before the skin.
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

  test "on, the role hook is the only difference from off" do
    stripped = String.replace(story(ui_manuscript: true), ~r/ data-ms-role="\w+"/, "")

    assert stripped == story([])
  end

  test "on, the roll line and the heading text are still there for the skin to style" do
    html = story(ui_manuscript: true)

    assert html =~ "data-roll-line"
    assert html =~ "Insight 40: success"
    assert html =~ "You arrive at Tin Valley"
    assert html =~ "Game Master"
  end
end
