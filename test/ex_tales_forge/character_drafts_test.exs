defmodule TalesForge.CharacterDraftsTest do
  use TalesForge.DataCase, async: true

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterDrafts

  test "put, get and delete one draft for each player and adventure" do
    {:ok, draft} =
      CC.new("tin_valley", seed_key: "s1") |> CC.choose_model("stat_roll", fn 6 -> 5 end)

    assert CharacterDrafts.get("wren", "tin_valley") == nil
    assert :ok = CharacterDrafts.put("wren", draft)
    assert CharacterDrafts.get("wren", "tin_valley") == draft
    assert CharacterDrafts.get("other", "tin_valley") == nil
    assert CharacterDrafts.get("wren", "crossroads_ledger") == nil

    {:ok, rerolled} = CC.reroll_stats(draft, fn 6 -> 2 end)
    assert :ok = CharacterDrafts.put("wren", rerolled)
    assert CharacterDrafts.get("wren", "tin_valley") == rerolled

    assert :ok = CharacterDrafts.delete("wren", "tin_valley")
    assert CharacterDrafts.get("wren", "tin_valley") == nil
  end

  describe "the creation conversation" do
    alias TalesForge.CharacterCreation.Conversation

    test "is kept with the draft and comes back from the store" do
      {:ok, conversation} = Conversation.new("tin_valley") |> Conversation.player_says("A miner.")
      draft = %{CC.new("tin_valley", seed_key: "s2") | conversation: conversation}

      assert :ok = CharacterDrafts.put("wren", draft)
      assert %{conversation: ^conversation} = CharacterDrafts.get("wren", "tin_valley")
    end

    test "a draft saved before the field existed comes back with nil" do
      old =
        CC.new("tin_valley", seed_key: "s3")
        |> Map.from_struct()
        |> Map.delete(:conversation)
        |> Map.put(:__struct__, TalesForge.CharacterCreation.Draft)

      now = DateTime.utc_now()

      TalesForge.Repo.insert!(%TalesForge.CharacterDrafts.StoredDraft{
        owner: "old",
        adventure_id: "tin_valley",
        draft: :erlang.term_to_binary(old),
        inserted_at: now,
        updated_at: now
      })

      assert %{conversation: nil, seed_key: "s3"} = CharacterDrafts.get("old", "tin_valley")
    end
  end

  test "id/2 is the id of the stored row, and nil without one" do
    assert CharacterDrafts.id("wren", "tin_valley") == nil
    :ok = CharacterDrafts.put("wren", CC.new("tin_valley", seed_key: "s4"))
    id = CharacterDrafts.id("wren", "tin_valley")
    assert {:ok, _} = Ecto.UUID.cast(id)
    :ok = CharacterDrafts.put("wren", CC.new("tin_valley", seed_key: "s5"))
    assert CharacterDrafts.id("wren", "tin_valley") == id
    assert CharacterDrafts.id("wren", "crossroads_ledger") == nil
    :ok = CharacterDrafts.delete("wren", "tin_valley")
    assert CharacterDrafts.id("wren", "tin_valley") == nil
  end
end
