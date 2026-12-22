defmodule TalesForge.Characters.TinValleyVisualPromptTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.{VisualPrompt, Visuals}

  @npc_dir Path.join(:code.priv_dir(:ex_tales_forge), "adventures/tin_valley/npcs")

  @npc_ids @npc_dir
           |> File.ls!()
           |> Enum.filter(&String.ends_with?(&1, ".json"))
           |> Enum.map(&Path.rootname/1)
           |> Enum.sort()

  test "Tin Valley has 11 NPCs, Old Rook included" do
    assert length(@npc_ids) == 11
    assert "old_rook" in @npc_ids
  end

  for id <- @npc_ids do
    test "#{id} gives a complete turnaround prompt" do
      assert {:ok, %{character: character}} = Visuals.find(unquote(id), "tin_valley")
      assert {:ok, prompt} = VisualPrompt.turnaround(character)
      assert prompt =~ "Demeanor:"
    end
  end
end
