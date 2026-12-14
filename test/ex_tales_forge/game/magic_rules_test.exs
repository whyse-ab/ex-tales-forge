defmodule TalesForge.Game.MagicRulesTest do
  @moduledoc """
  The Merovingia magic frame (`docs/worlds/merovingia/magic.md`, "GM prompt
  block") reaches the Tin Valley GM system prompt through the pack's rules
  folder, and that copy stays equal to the block in the doc.
  """
  use ExUnit.Case, async: true

  alias TalesForge.AI.Prompt.Files

  @doc_path Path.expand("../../../docs/worlds/merovingia/magic.md", __DIR__)

  test "the GM rules for Tin Valley carry the magic block from the doc, word for word" do
    [block] =
      Regex.run(~r/## GM prompt block\n.*?```\n(.*?)```/s, File.read!(@doc_path),
        capture: :all_but_first
      )

    assert block =~ "A scholar studies the arcane."
    assert Files.load_rules("tin_valley") =~ block
  end
end
