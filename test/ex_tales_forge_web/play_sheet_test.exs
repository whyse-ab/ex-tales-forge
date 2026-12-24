defmodule TalesForgeWeb.PlaySheetTest do
  @moduledoc """
  `PlaySheet.play_sheet/1` is the Living Manuscript right page of the open
  book and the phone bottom sheet. Tabs come from the `:tab` slot, so a later slice adds
  one entry. It is only rendered with the skin on.
  """
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest, only: [rendered_to_string: 1, render_component: 2]

  alias TalesForgeWeb.PlaySheet

  defp sheet do
    assigns = %{}

    rendered_to_string(~H"""
    <PlaySheet.play_sheet>
      <:tab id="scene" label="Scene">
        <p id="in-scene">scene</p>
      </:tab>
      <:tab id="character" label="Character">
        <p id="in-character">sheet</p>
      </:tab>
    </PlaySheet.play_sheet>
    """)
  end

  test "the tablist is Scene, then Character, and the first tab is selected" do
    html = sheet()

    assert html =~ ~s(role="tablist")
    assert html =~ ~s(aria-orientation="horizontal")
    tabs = ~r/role="tab"[^>]*data-tab="(\w+)"/ |> Regex.scan(html) |> Enum.map(&List.last/1)
    assert tabs == ["scene", "character"]
    assert html =~ ~s(id="play-sheet-tab-scene")
    assert html =~ ~s(aria-controls="play-sheet-panel-scene")
    assert html =~ ~s(aria-selected="true")
    assert html =~ ~s(aria-selected="false")
    assert html =~ ~s(id="play-sheet-panel-scene")
    assert html =~ ~s(aria-labelledby="play-sheet-tab-scene")
    refute html =~ "Memories"
    refute html =~ "Bookmarks"
  end

  test "the scene panel is shown and the character panel is hidden" do
    html = sheet()

    assert html =~ ~s(id="in-character")
    assert html =~ ~s(id="in-scene")
    assert html =~ ~r/id="play-sheet-panel-character"[^>]*hidden/
    refute html =~ ~r/id="play-sheet-panel-scene"[^>]*hidden/
  end

  test "a LiveView patch keeps an open sheet open" do
    html = sheet()

    # is-open lives on the hook element (#play-sheet). The server always
    # renders that element without the class; hook.updated() calls apply(),
    # which puts is-open back from this.open after a morph.
    assert html =~ ~r/id="play-sheet"[^>]*phx-hook="[^"]*SheetTabs"/
    refute html =~ ~r/id="play-sheet-tabs"[^>]*phx-hook/
    refute html =~ "is-open"
  end
end

defmodule TalesForgeWeb.StatePanelManuscriptTest do
  @moduledoc "The character panel shows the six stats and a lesson-pending mark."
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias TalesForgeWeb.PlayComponents

  @character %{
    "name" => "Elara Voss",
    "race" => "human",
    "wounds" => 0,
    "wound_max" => 3,
    "stats" => %{"STR" => 12, "DEX" => 14, "CON" => 11, "INT" => 13, "WIS" => 12, "CHA" => 14},
    "skills" => %{"insight" => 10, "stealth" => 10},
    "learning_failures" => %{"insight" => 2, "stealth" => 0},
    "coins" => %{"gold" => 2, "silver" => 10, "copper" => 0},
    "inventory" => []
  }

  test "the six stats and a lesson mark on a failed skill are there" do
    html = render_component(&PlayComponents.state_panel/1, character: @character)

    assert html =~ ~s(id="character-stats")
    for stat <- ~w(STR DEX CON INT WIS CHA), do: assert(html =~ stat)
    assert html =~ "14"
    assert html =~ "still practicing"
    # stealth has a zero count, so no mark on that row
    refute html =~ ~r/Stealth[^<]*still practicing/
  end
end
