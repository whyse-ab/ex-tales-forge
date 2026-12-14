defmodule TalesForge.Characters.Drafts.TermTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Drafts.Term

  defp draft, do: CC.new("tin_valley", seed_key: "t")

  test "a draft goes through encode and open unchanged" do
    assert {:ok, opened} = Term.open(Term.encode(draft()), "tin_valley")
    assert opened == draft()
  end

  test "a draft of another adventure, or a bad term, is :error" do
    assert Term.open(Term.encode(draft()), "crossroads_ledger") == :error
    assert Term.open("not a term", "tin_valley") == :error
    assert Term.open(:erlang.term_to_binary(%{a: 1}), "tin_valley") == :error
  end
end
