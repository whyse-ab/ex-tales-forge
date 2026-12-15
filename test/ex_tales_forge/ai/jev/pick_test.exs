defmodule TalesForge.AI.Jev.PickTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Jev, as: AIJev
  alias TalesForge.Schemas.AICall

  @options ["/look", "/buy stew from brenna"]

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    on_exit(fn -> Application.put_env(:jev, :endpoints, endpoints) end)

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )

    :ok
  end

  defp pick(text, options \\ @options),
    do: AIJev.pick(text, options, question: "Which?", purpose: "chronicle_read")

  test "replies the option of the label that Jev picks" do
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, pick: :o2))
    assert {:ok, "/buy stew from brenna"} = pick("I'll take the stew")
  end

  test "replies :none when Jev picks none" do
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, pick: :none))
    assert :none = pick("Good evening")
  end

  test "replies :none when the call fails" do
    Req.Test.stub(Jev.HTTP, &Jev.Test.error(&1, 500, "down"))
    assert :none = pick("Good evening")
  end

  test "records the failed call with its purpose" do
    Req.Test.stub(Jev.HTTP, &Jev.Test.error(&1, 500, "down"))
    assert :none = pick("Good evening")

    assert [%AICall{purpose: "chronicle_read", call_type: "jev", status: "error"}] =
             Repo.all(AICall)
  end

  test "makes no call for no options" do
    assert :none = pick("Good evening", [])
  end
end
