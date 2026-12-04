defmodule TalesForgeWeb.CreationSaveTest do
  @moduledoc """
  `TalesForgeWeb.CreationLive.Save.put/3` on its own: what a stale save does
  with the player's change (`redo`) and with a late GM answer (no `redo`).
  """
  use TalesForge.DataCase, async: true

  import ExUnit.CaptureLog

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterDrafts
  alias TalesForgeWeb.CreationLive.Save

  defp draft(seed), do: CC.new("tin_valley", seed_key: seed)

  # A page that saw the first version of the row; another window has since saved "newer".
  defp behind do
    {:ok, id, seen} = CharacterDrafts.put({"wren", nil}, draft("first"), nil)
    {:ok, ^id, _newer} = CharacterDrafts.put({"wren", id}, draft("newer"), seen)
    %{owner: "wren", draft_id: id, saved_at: seen, conversation: nil}
  end

  test "a change that the fresh row refuses is not saved: the page gets the fresh row" do
    page = behind()
    log = capture_log(fn -> send(self(), Save.put(page, draft("mine"), fn _ -> :error end)) end)
    assert_received {:unsaved, shown}

    assert shown[:draft].seed_key == "newer"
    assert shown[:saved_at] != page.saved_at
    assert log =~ "creation save stale draft=#{page.draft_id} redo=true"

    assert {:ok, %{seed_key: "newer"}} =
             CharacterDrafts.fetch("wren", page.draft_id, "tin_valley")
  end

  test "a change is made again on the fresh row and saved over its stamp" do
    page = behind()
    redo = &{:ok, %{&1 | seed_key: &1.seed_key <> "+mine"}}

    capture_log(fn -> send(self(), Save.put(page, draft("mine"), redo)) end)
    assert_received {:saved, shown}

    assert shown[:draft].seed_key == "newer+mine"

    assert {:ok, %{seed_key: "newer+mine"}} =
             CharacterDrafts.fetch("wren", page.draft_id, "tin_valley")
  end

  test "a late GM answer (no redo) is dropped for the fresh row" do
    page = behind()
    capture_log(fn -> send(self(), Save.put(page, draft("late"), nil)) end)
    assert_received {:fresh, shown}
    assert shown[:draft].seed_key == "newer"
  end
end
