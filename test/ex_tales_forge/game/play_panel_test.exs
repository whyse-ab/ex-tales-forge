defmodule TalesForge.Game.PlayPanelTest do
  @moduledoc """
  The Present panel (#1029, #1104): a stranger shows the cue of the
  appearance, the full appearance as the title, no
  occupation and `known?: false`. A known person shows the name, the role
  and `known?: true`.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Game.PlayPanel

  @looks "A stout woman in her forties behind the bar, rolled sleeves dusted with flour."

  defp cast do
    %{
      "innkeep" => %GameCharacter{slug: "innkeep", name: "Brenna Holt", role: "innkeep"},
      "guild_man" => %GameCharacter{slug: "guild_man", name: "Guild man", role: "guild man"}
    }
  end

  defp panel(strangers) do
    PlayPanel.present_npcs(%{"present_npcs" => ["innkeep", "guild_man"]}, cast(), strangers)
  end

  test "a stranger shows the explicit cue first, with the full appearance as the title" do
    strangers = %{
      "innkeep" => %{
        "appearance" => @looks,
        "cue" => "Stout woman in a flour-dusted apron",
        "handle" => "person_8"
      }
    }

    brenna = Enum.find(panel(strangers), &(&1.id == "innkeep"))

    assert %{name: "Stout woman in a flour-dusted apron", title: @looks} = brenna
    assert %{role: nil, known?: false} = brenna
  end

  test "a stranger without an explicit cue falls back to Appearance.cue/1" do
    strangers = %{"innkeep" => %{"appearance" => @looks, "handle" => "person_8"}}
    brenna = Enum.find(panel(strangers), &(&1.id == "innkeep"))

    assert %{name: "A stout woman in her forties behind the bar", title: @looks} = brenna
    assert %{role: nil, known?: false} = brenna
  end

  test "a known person has the name, the role and known? true" do
    people = panel(%{})

    assert %{name: "Brenna Holt", role: "innkeep", known?: true} =
             Enum.find(people, &(&1.id == "innkeep"))

    assert %{name: "Guild man", role: "guild man", known?: true} =
             Enum.find(people, &(&1.id == "guild_man"))
  end
end
