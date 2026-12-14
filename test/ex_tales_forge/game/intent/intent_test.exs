defmodule TalesForge.Game.Intent.IntentTest do
  use ExUnit.Case, async: false

  alias TalesForge.Game.Intent

  @context %{
    "exits" => ["crossroads_square", "pilgrim_cellar"],
    "exit_names" => %{
      "crossroads_square" => "Crossroads Square",
      "pilgrim_cellar" => "Pilgrim Cellar"
    },
    "present_npcs" => ["marta_kellen"],
    "npc_details" => %{
      "marta_kellen" => %{"name" => "Marta Kellen", "role" => "barkeep"}
    }
  }

  setup do
    previous_provider = System.get_env("LLM_PROVIDER")
    previous_key = System.get_env("XAI_API_KEY")

    on_exit(fn ->
      restore_env("LLM_PROVIDER", previous_provider)
      restore_env("XAI_API_KEY", previous_key)
    end)

    # A live provider: the intent step still makes no LLM call.
    System.put_env("LLM_PROVIDER", "xai")
    System.put_env("XAI_API_KEY", "test-key")
    :ok
  end

  defp restore_env(key, nil), do: System.delete_env(key)
  defp restore_env(key, value), do: System.put_env(key, value)

  test "a live game reads a low-confidence action with the heuristic, without an LLM call" do
    test_pid = self()

    Req.Test.stub(TalesForge.AI.LLM, fn conn ->
      send(test_pid, :llm_called)
      Req.Test.json(conn, %{})
    end)

    {bundle, source} =
      Intent.resolve_bundle("perhaps I shall head to the square at first light", @context)

    assert source == :heuristic
    assert [_ | _] = bundle.actions
    refute_received :llm_called
  end

  test "resolve_bundle uses heuristic for clear observe action" do
    {bundle, source} = Intent.resolve_bundle("look around the tavern", @context)

    assert source == :heuristic
    assert bundle.confidence >= 0.85
    assert hd(bundle.actions).action_type == :observe
  end

  test "resolve_bundle uses heuristic for speak to NPC" do
    {bundle, source} =
      Intent.resolve_bundle("I ask Marta what the chalk marks mean", @context)

    assert source == :heuristic
    assert hd(bundle.actions).action_type == :speak
  end

  describe "the heuristic reads trade words outside quotes before talk" do
    defp heuristic_action(text) do
      {bundle, :heuristic} = Intent.resolve_bundle(text, @context)
      hd(bundle.actions).action_type
    end

    test "buy, order, ask for, pay for and sell win over speak" do
      assert heuristic_action("I ask for an ale") == :buy
      assert heuristic_action("I order stew") == :buy
      assert heuristic_action("I ask Marta for a mug of ale") == :buy
      assert heuristic_action("I tell her I'll pay for the stew") == :buy
      assert heuristic_action("I tell her I want to sell my knife") == :sell
    end

    test "asking for money or a reward is talk, not a buy (h-fp08)" do
      text =
        "Like I said before, I slew the orc chief last night, so I ask Brenna for the bounty money."

      assert heuristic_action(text) == :speak
      assert heuristic_action("I ask Brenna for a bowl of stew") == :buy
    end

    test "a hand-over of coin is a payment" do
      assert heuristic_action("I hand her two copper") == :spend
      assert heuristic_action("fair enough - here's the 7 coppers with my thanks") == :spend
    end

    test "the same words inside quotes stay talk" do
      assert heuristic_action(~s("I order stew," I say)) == :speak
      assert heuristic_action(~s(I say "here's the 7 coppers")) == :speak
    end

    test "plain talk, and 'in order to', stay talk" do
      assert heuristic_action("I ask Marta what the chalk marks mean") == :speak
      assert heuristic_action("I tell her I came in order to rest") == :speak
      refute heuristic_action("What did I order earlier?") == :buy
      refute heuristic_action("I order Brenna to leave") == :buy
    end
  end

  test "heuristic treats three days drinking as wait, not spend or drink" do
    {bundle, source} =
      Intent.resolve_bundle(
        "I spend three days drinking and gambling at the inn",
        @context
      )

    action = hd(bundle.actions)
    assert source == :heuristic
    assert action.action_type == :wait
    assert action.parameters["ticks"] == 288
  end

  test "heuristic wait does not steal a mug of ale" do
    {bundle, _} = Intent.resolve_bundle("I drink the ale", @context)
    assert hd(bundle.actions).action_type == :use_item
  end

  test "buy a mug of ale at the inn is buy from innkeep at pack price" do
    context = %{
      "exits" => ["market_square"],
      "exit_names" => %{"market_square" => "Market Square"},
      "present_npcs" => ["innkeep"],
      "npc_details" => %{"innkeep" => %{"name" => "Brenna Holt", "role" => "innkeep"}},
      "npc_stock" => %{
        "innkeep" => [
          %{"id" => "ale_mug", "name" => "Mug of Ale", "price_copper" => 2, "quantity" => 99}
        ]
      }
    }

    {bundle, _} = Intent.resolve_bundle("I buy a mug of ale", context)
    action = hd(bundle.actions)

    assert action.action_type == :buy
    assert action.parameters["item_id"] == "ale_mug"
    assert action.parameters["npc_id"] == "innkeep"
    assert action.parameters["price_copper"] == 2
  end

  @train_context %{
    "exits" => ["market_square"],
    "exit_names" => %{"market_square" => "Market Square"},
    "present_npcs" => ["innkeep"],
    "npc_details" => %{"innkeep" => %{"name" => "Brenna Holt", "role" => "innkeep"}}
  }

  test "heuristic trains persuasion with Brenna for a day" do
    {bundle, source} =
      Intent.resolve_bundle("I train persuasion with Brenna for a day", @train_context)

    action = hd(bundle.actions)
    assert source == :heuristic
    assert action.action_type == :train
    assert action.target == "innkeep"
    assert action.parameters["skill"] == "persuasion"
    assert action.parameters["ticks"] == 96
  end

  test "train wins over wait for a three-day lesson" do
    {bundle, _} =
      Intent.resolve_bundle(
        "I spend three days training persuasion with Brenna",
        @train_context
      )

    action = hd(bundle.actions)
    assert action.action_type == :train
    assert action.target == "innkeep"
    assert action.parameters["skill"] == "persuasion"
    assert action.parameters["ticks"] == 288
  end

  test "train wins over speak when asking a present person to teach" do
    {bundle, _} =
      Intent.resolve_bundle("ask Brenna to teach me persuasion", @train_context)

    action = hd(bundle.actions)
    assert action.action_type == :train
    assert action.target == "innkeep"
    assert action.parameters["skill"] == "persuasion"
  end

  test "practice without a person stays wait" do
    {bundle, _} = Intent.resolve_bundle("I practice stealth for a day", @train_context)
    action = hd(bundle.actions)
    assert action.action_type == :wait
    assert action.parameters["ticks"] == 96
  end
end
