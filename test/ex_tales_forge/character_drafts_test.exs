defmodule TalesForge.CharacterDraftsTest do
  use TalesForge.DataCase, async: true

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Adjustments.Net
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterDrafts
  alias TalesForge.CharacterDrafts.StoredDraft
  alias TalesForge.Repo

  defp new_draft(seed), do: CC.new("tin_valley", seed_key: seed)

  defp talking(seed, lines) do
    talk =
      Enum.reduce(lines, Conversation.new("tin_valley"), fn line, talk ->
        {:ok, talk} = Conversation.player_says(talk, line)
        talk
      end)

    %{new_draft(seed) | conversation: talk}
  end

  test "create, fetch, update and delete one draft by id" do
    {:ok, draft} =
      CC.new("tin_valley", seed_key: "s1") |> CC.choose_model("stat_roll", fn 6 -> 5 end)

    {:ok, id} = CharacterDrafts.create("wren", draft)
    assert {:ok, _} = Ecto.UUID.cast(id)
    assert {:ok, ^draft} = CharacterDrafts.fetch("wren", id, "tin_valley")

    {:ok, rerolled} = CC.reroll_stats(draft, fn 6 -> 2 end)
    assert :ok = CharacterDrafts.update("wren", id, rerolled)
    assert {:ok, ^rerolled} = CharacterDrafts.fetch("wren", id, "tin_valley")
    assert Repo.aggregate(StoredDraft, :count) == 1

    assert :ok = CharacterDrafts.delete("wren", id)
    assert CharacterDrafts.fetch("wren", id, "tin_valley") == :error
  end

  describe "save/3" do
    test "makes a row with no id, and updates the row with an id" do
      {:ok, id} = CharacterDrafts.save("wren", nil, new_draft("a"))
      assert {:ok, ^id} = CharacterDrafts.save("wren", id, new_draft("b"))

      assert Repo.aggregate(StoredDraft, :count) == 1
      assert {:ok, %{seed_key: "b"}} = CharacterDrafts.fetch("wren", id, "tin_valley")
    end

    test "falls back to a new row when the row is gone, and returns the new id" do
      {:ok, gone} = CharacterDrafts.create("wren", new_draft("a"))
      :ok = CharacterDrafts.delete("wren", gone)

      assert {:ok, id} = CharacterDrafts.save("wren", gone, new_draft("b"))
      assert id != gone
      assert {:ok, %{seed_key: "b"}} = CharacterDrafts.fetch("wren", id, "tin_valley")
      assert Repo.aggregate(StoredDraft, :count) == 1
    end

    test "an id that is another player's is not written to: the draft gets its own row" do
      {:ok, theirs} = CharacterDrafts.create("other", new_draft("theirs"))

      assert {:ok, id} = CharacterDrafts.save("wren", theirs, new_draft("mine"))
      assert id != theirs
      assert {:ok, %{seed_key: "theirs"}} = CharacterDrafts.fetch("other", theirs, "tin_valley")
      assert {:ok, %{seed_key: "mine"}} = CharacterDrafts.fetch("wren", id, "tin_valley")
    end

    test "no owner keeps nothing" do
      assert {:ok, nil} = CharacterDrafts.save(nil, nil, new_draft("a"))
      assert Repo.aggregate(StoredDraft, :count) == 0
    end
  end

  test "one player may keep several drafts for one adventure" do
    {:ok, first} = CharacterDrafts.create("wren", new_draft("a"))
    {:ok, second} = CharacterDrafts.create("wren", new_draft("b"))

    assert first != second
    assert Repo.aggregate(StoredDraft, :count) == 2
    assert {:ok, %{seed_key: "a"}} = CharacterDrafts.fetch("wren", first, "tin_valley")
    assert {:ok, %{seed_key: "b"}} = CharacterDrafts.fetch("wren", second, "tin_valley")
  end

  test "fetch is owner- and adventure-checked, and a bad id is :error" do
    {:ok, id} = CharacterDrafts.create("wren", new_draft("a"))

    assert CharacterDrafts.fetch("other", id, "tin_valley") == :error
    assert CharacterDrafts.fetch("wren", id, "crossroads_ledger") == :error
    assert CharacterDrafts.fetch("wren", Ecto.UUID.generate(), "tin_valley") == :error
    assert CharacterDrafts.fetch("wren", "not-a-uuid", "tin_valley") == :error
  end

  test "update and delete leave another player's row alone" do
    {:ok, id} = CharacterDrafts.create("wren", new_draft("a"))

    assert :error = CharacterDrafts.update("other", id, new_draft("x"))
    assert :ok = CharacterDrafts.delete("other", id)
    assert {:ok, %{seed_key: "a"}} = CharacterDrafts.fetch("wren", id, "tin_valley")
  end

  test "delete removes only the row of that id" do
    {:ok, first} = CharacterDrafts.create("wren", new_draft("a"))
    {:ok, second} = CharacterDrafts.create("wren", new_draft("b"))

    :ok = CharacterDrafts.delete("wren", first)

    assert Repo.aggregate(StoredDraft, :count) == 1
    assert {:ok, _} = CharacterDrafts.fetch("wren", second, "tin_valley")
  end

  describe "latest/2" do
    test "is nil without a draft, and per player and adventure" do
      assert CharacterDrafts.latest("wren", "tin_valley") == nil
      {:ok, _} = CharacterDrafts.create("wren", new_draft("a"))

      assert CharacterDrafts.latest("other", "tin_valley") == nil
      assert CharacterDrafts.latest("wren", "crossroads_ledger") == nil
      assert {_id, %{seed_key: "a"}} = CharacterDrafts.latest("wren", "tin_valley")
    end

    test "is the most recently saved draft" do
      {:ok, first} = CharacterDrafts.create("wren", new_draft("a"))
      {:ok, second} = CharacterDrafts.create("wren", new_draft("b"))
      assert {^second, _} = CharacterDrafts.latest("wren", "tin_valley")

      Process.sleep(5)
      :ok = CharacterDrafts.update("wren", first, new_draft("a"))
      assert {^first, _} = CharacterDrafts.latest("wren", "tin_valley")
    end

    test "returns the most recent draft even after many lines (there is no line cap)" do
      {:ok, _open} = CharacterDrafts.create("wren", talking("open", ["A miner."]))
      Process.sleep(5)
      lines = for i <- 1..25, do: "line #{i}"
      {:ok, long} = CharacterDrafts.create("wren", talking("long", lines))

      assert {^long, %{seed_key: "long"}} = CharacterDrafts.latest("wren", "tin_valley")
    end
  end

  describe "the creation conversation" do
    test "is kept with the draft and comes back from the store" do
      {:ok, conversation} = Conversation.new("tin_valley") |> Conversation.player_says("A miner.")
      draft = %{CC.new("tin_valley", seed_key: "s2") | conversation: conversation}

      {:ok, id} = CharacterDrafts.create("wren", draft)

      assert {:ok, %{conversation: ^conversation}} =
               CharacterDrafts.fetch("wren", id, "tin_valley")
    end

    test "a draft saved before the field existed comes back with nil" do
      old =
        CC.new("tin_valley", seed_key: "s3")
        |> Map.from_struct()
        |> Map.delete(:conversation)
        |> Map.put(:__struct__, TalesForge.CharacterCreation.Draft)

      now = DateTime.utc_now()

      row =
        Repo.insert!(%StoredDraft{
          owner: "old",
          adventure_id: "tin_valley",
          draft: :erlang.term_to_binary(old),
          inserted_at: now,
          updated_at: now
        })

      assert {:ok, %{conversation: nil, seed_key: "s3"}} =
               CharacterDrafts.fetch("old", row.id, "tin_valley")
    end
  end

  test "a draft saved with the pre-slice-6 list of tweaks comes back with them net" do
    old = %{
      new_draft("s4")
      | adjustments: [{:swap, "CHA", "STR"}, {:swap, "STR", "CHA"}, {:nudge, "openness", :up}]
    }

    now = DateTime.utc_now()

    row =
      Repo.insert!(%StoredDraft{
        owner: "old",
        adventure_id: "tin_valley",
        draft: :erlang.term_to_binary(old),
        inserted_at: now,
        updated_at: now
      })

    assert {:ok, %{adjustments: %Net{stats: %{}, ocean: %{"openness" => 1}}}} =
             CharacterDrafts.fetch("old", row.id, "tin_valley")
  end

  test "a slice 6 row (the net tweaks as a plain map) opens with the struct" do
    old = %{new_draft("s6") | adjustments: %{stats: %{"STR" => 1, "CHA" => -1}, ocean: %{}}}
    {:ok, id} = CharacterDrafts.create("wren", old)

    assert {:ok, %{adjustments: %Net{stats: %{"STR" => 1, "CHA" => -1}}}} =
             CharacterDrafts.fetch("wren", id, "tin_valley")
  end

  describe "claim/2 takes the row for the tale that begins, only over the stamp it saw" do
    test "the row with the stamp is deleted; a newer row is :stale and stays" do
      {:ok, id, first} = CharacterDrafts.put({"wren", nil}, new_draft("a"), nil)
      {:ok, ^id, second} = CharacterDrafts.put({"wren", id}, new_draft("b"), first)

      assert CharacterDrafts.claim({"wren", id}, first) == :stale
      assert {:ok, %{seed_key: "b"}} = CharacterDrafts.fetch("wren", id, "tin_valley")

      assert CharacterDrafts.claim({"other", id}, second) == :ok
      assert {:ok, _} = CharacterDrafts.fetch("wren", id, "tin_valley")

      assert CharacterDrafts.claim({"wren", id}, second) == :ok
      assert CharacterDrafts.fetch("wren", id, "tin_valley") == :error
    end

    test "nothing to take (no owner, no row, a row that is gone) is :ok" do
      {:ok, id, at} = CharacterDrafts.put({"wren", nil}, new_draft("a"), nil)
      :ok = CharacterDrafts.delete("wren", id)

      assert CharacterDrafts.claim({nil, nil}, nil) == :ok
      assert CharacterDrafts.claim({"wren", nil}, nil) == :ok
      assert CharacterDrafts.claim({"wren", id}, at) == :ok
    end
  end

  describe "put/3 saves only over the version the writer saw" do
    test "a writer that is behind gets :stale and the fresh row; nothing is written" do
      {:ok, id, first} = CharacterDrafts.put({"wren", nil}, new_draft("a"), nil)
      assert {:ok, ^id, second} = CharacterDrafts.put({"wren", id}, new_draft("b"), first)

      assert {:stale, %{seed_key: "b"}, ^second} =
               CharacterDrafts.put({"wren", id}, new_draft("old"), first)

      assert {:ok, %{seed_key: "b"}, ^second} =
               CharacterDrafts.fetch_stamped("wren", id, "tin_valley")

      assert {:ok, ^id, _third} = CharacterDrafts.put({"wren", id}, new_draft("c"), second)
    end

    test "a gone row becomes a new row; another player's row is never touched" do
      {:ok, theirs, at} = CharacterDrafts.put({"other", nil}, new_draft("theirs"), nil)
      assert {:ok, mine, _at} = CharacterDrafts.put({"wren", theirs}, new_draft("mine"), at)
      assert mine != theirs
      assert {:ok, %{seed_key: "theirs"}} = CharacterDrafts.fetch("other", theirs, "tin_valley")
      assert {:ok, nil, nil} = CharacterDrafts.put({nil, nil}, new_draft("a"), nil)
      assert CharacterDrafts.fetch_stamped("wren", "not-a-uuid", "tin_valley") == :error
    end
  end
end
