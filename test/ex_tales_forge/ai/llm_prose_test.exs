defmodule TalesForge.AI.LLMProseTest do
  # Spike #915: the prose call asks for text, not JSON.
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.LLM

  test "the mock provider replies a fixed line" do
    assert {:ok, "The moment passes."} = LLM.complete_prose("system", "user")
  end

  test "the xAI call asks for text and replies the content as it is" do
    System.put_env("LLM_PROVIDER", "xai")
    System.put_env("XAI_API_KEY", "test-key")

    on_exit(fn ->
      System.delete_env("LLM_PROVIDER")
      System.delete_env("XAI_API_KEY")
    end)

    test_pid = self()

    Req.Test.stub(TalesForge.AI.LLM, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:request, Jason.decode!(body)})

      Req.Test.json(conn, %{
        "choices" => [%{"message" => %{"role" => "assistant", "content" => "Steam rises."}}],
        "usage" => %{"prompt_tokens" => 10, "completion_tokens" => 3}
      })
    end)

    assert {:ok, "Steam rises."} = LLM.complete_prose("system", "user")
    assert_received {:request, %{"response_format" => %{"type" => "text"}}}
  end
end
