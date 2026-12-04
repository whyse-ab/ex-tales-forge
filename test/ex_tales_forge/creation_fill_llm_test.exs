defmodule TalesForge.CreationFillLLMTest do
  @moduledoc """
  The live fill (`Fill.LLMAdapter`, `LLM.complete_creation_fill/3`) against a
  stubbed HTTP layer (`Req.Test`): no network, no model.
  """
  use TalesForge.DataCase, async: false

  import ExUnit.CaptureLog

  alias TalesForge.AICalls
  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.{Conversation, Draft, Fill}
  alias TalesForge.CharacterCreation.Fill.{LLMAdapter, Prompt}
  alias TalesForge.CharacterCreation.Parts.Part
  alias TalesForge.Schemas.AICall

  setup do
    System.put_env("LLM_PROVIDER", "xai")
    System.put_env("XAI_API_KEY", "test-key")
    System.delete_env("TIER2_MODEL")

    on_exit(fn ->
      System.delete_env("LLM_PROVIDER")
      System.delete_env("XAI_API_KEY")
      Application.delete_env(:ex_tales_forge, :ai_spend_caps)
    end)

    %{id: Ecto.UUID.generate()}
  end

  defp part(value, by), do: %Part{value: value, set_by: by, words: nil, turn: 1}

  defp draft(extra \\ %{}, declined \\ %{}) do
    {:ok, talk} =
      Conversation.player_says(Conversation.new("tin_valley"), "Senn, a human warrior, a miner.")

    parts =
      Map.merge(
        %{
          "name" => part("Senn", :player),
          "people" => part("human", :player),
          "class" => part("warrior", :player),
          "origin" => part("miner", :player)
        },
        extra
      )

    %Draft{CC.new("tin_valley") | parts: parts, declined: declined, conversation: talk}
  end

  defp stub(contents) do
    test_pid = self()
    {:ok, agent} = Agent.start_link(fn -> contents end)

    Req.Test.stub(TalesForge.LLM, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:request, Jason.decode!(body)})

      case Agent.get_and_update(agent, fn [c | rest] -> {c, rest} end) do
        :timeout ->
          Req.Test.transport_error(conn, :timeout)

        content ->
          Req.Test.json(conn, %{
            "choices" => [%{"message" => %{"role" => "assistant", "content" => content}}],
            "usage" => %{"prompt_tokens" => 1000, "completion_tokens" => 200}
          })
      end
    end)
  end

  defp fill(draft, id), do: LLMAdapter.fill(Fill.request(draft), draft_id: id)

  defp rows(id), do: Repo.all(from c in AICall, where: c.draft_id == ^id, order_by: c.inserted_at)

  @reply Jason.encode!(%{
           "pronouns" => "he/him",
           "appearance" => "Broad and weathered.",
           "personality" => "Quiet.",
           "paragraph" => "Senn came off the west road."
         })

  test "one call: tier 2 model, strict creation_fill schema of the blanks, 400 tokens at most", %{
    id: id
  } do
    stub([@reply])

    assert {:ok, %{"appearance" => "Broad and weathered."}} = fill(draft(), id)

    assert_received {:request, request}
    assert request["model"] == "grok-4.20-0309-non-reasoning"
    assert request["max_tokens"] == 400
    assert %{"type" => "json_schema", "json_schema" => format} = request["response_format"]
    assert format["name"] == "creation_fill" and format["strict"] == true
    assert format["schema"]["required"] == ~w(pronouns appearance personality paragraph)
    refute_received {:request, _}
  end

  test "the row: purpose creation_fill, tagged with the draft, cost from the price table", %{
    id: id
  } do
    stub([@reply])
    fill(draft(), id)

    assert [row] = rows(id)
    assert row.purpose == "creation_fill" and row.status == "ok" and row.call_type == "llm"
    assert row.game_session_id == nil and row.draft_id == id
    # 1000 input tokens at 1.25 + 200 output tokens at 2.50 USD per 1M (config :llm_prices).
    assert row.cost_micro_usd == 1_750 and row.cost_source == "price_table"
    assert AICalls.Draft.total_cost(id) == 1_750
  end

  test "an unusable reply is not asked again", %{id: id} do
    stub(["not json at all", @reply])

    assert {:error, :invalid_json} = fill(draft(), id)

    assert_received {:request, _}
    refute_received {:request, _}
    assert [%{status: "ok"}] = rows(id)
  end

  test "a timeout is an error, one request, one error row; the type is `timeout`", %{id: id} do
    stub([:timeout, @reply])

    assert {:error, reason} = fill(draft(), id)
    assert Fill.failure(reason) == {:timeout, nil}

    assert_received {:request, _}
    refute_received {:request, _}
    assert [%{status: "error", purpose: "creation_fill"}] = rows(id)
  end

  test "an HTTP error gives its status and never the body into the type", %{id: id} do
    Req.Test.stub(TalesForge.LLM, fn conn ->
      conn |> Plug.Conn.put_status(503) |> Req.Test.json(%{"error" => "PLAYER WORDS HERE"})
    end)

    assert {:error, reason} = fill(draft(), id)
    assert Fill.failure(reason) == {:server_error, 503}
    refute inspect(Fill.failure(reason)) =~ "PLAYER"
  end

  describe "the spend caps" do
    test "the draft cap stops the call: no request, a capped row", %{id: id} do
      stub([@reply, @reply])
      fill(draft(), id)
      assert_received {:request, _}

      Application.put_env(:ex_tales_forge, :ai_spend_caps, session_micro_usd: 1_750)

      log = capture_log(fn -> send(self(), {:done, fill(draft(), id)}) end)

      refute_received {:request, _}
      assert log =~ "llm spend cap hit cap=draft"
      assert_received {:done, {:error, {:spend_cap, :draft}}}
      assert [%{status: "ok"}, %{status: "capped", purpose: "creation_fill"}] = rows(id)
    end

    test "the day cap stops it too", %{id: id} do
      stub([@reply])
      Application.put_env(:ex_tales_forge, :ai_spend_caps, day_micro_usd: 1)

      :ok =
        AICalls.record(%{
          purpose: "gm",
          model: "grok-4.3",
          status: "ok",
          latency_ms: 1,
          usage: %{cost_ticks: 10_000_000}
        })

      capture_log(fn -> assert {:error, {:spend_cap, :day}} = fill(draft(), id) end)
      refute_received {:request, _}
    end
  end

  test "with no model configured it fills nothing and writes no row", %{id: id} do
    System.delete_env("LLM_PROVIDER")
    System.delete_env("XAI_API_KEY")

    assert {:ok, %{}} = fill(draft(), id)
    assert rows(id) == []
  end

  describe "the prompt" do
    test "a system message with the adventure, the recent talk, and a note last" do
      d = draft(%{"look" => part("A scar.", :player)}, %{"carry" => ["Wary"]})
      [system | rest] = Prompt.messages(Fill.request(d))

      assert system.role == "system"
      assert system.content =~ "You are the Game Master"
      assert system.content =~ "The adventure: "
      refute system.content =~ "Allowed peoples"

      note = List.last(rest)
      assert note.role == "user"
      assert note.content =~ "Table note (from the game, not the player)"
      assert note.content =~ "Write these parts, and only these: pronouns, carry, paragraph."
      assert note.content =~ ~s|Declined by the player (never send these again): carry "Wary"|
      assert note.content =~ ~s(appearance "A scar.")

      assert %{role: "user", content: "Senn, a human warrior, a miner."} in rest
    end

    test "the player's words never join the system message or the note" do
      [system | rest] = Prompt.messages(Fill.request(draft()))
      note = List.last(rest)

      refute system.content =~ "Senn, a human warrior"
      refute note.content =~ "Senn, a human warrior"
    end

    test "the size stays small: the whole call is a few thousand characters" do
      chars = Fill.request(draft()) |> Prompt.messages() |> Enum.map(&String.length(&1.content))
      assert Enum.sum(chars) < 4_000
    end
  end
end
