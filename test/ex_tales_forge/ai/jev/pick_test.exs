defmodule TalesForge.AI.Jev.PickTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Jev, as: AIJev
  alias TalesForge.Schemas.AICall

  @questions [
    verb: %{
      question: "Which?",
      options: [{"/look", "/look: look around"}, {"/buy", "/buy: buy an item"}],
      none: "None."
    },
    item: %{question: "What item?", options: [{"stew", "stew"}], none: "Nothing."}
  ]

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    on_exit(fn -> Application.put_env(:jev, :endpoints, endpoints) end)

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )

    :ok
  end

  defp pick(text, questions \\ @questions),
    do: AIJev.pick(text, questions, purpose: "chronicle_read")

  test "answers every question in one call: the value of each picked option" do
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, verb: :o2, item: :o1))
    assert {:ok, %{verb: "/buy", item: "stew"}} = pick("I'll take the stew")
  end

  test "answers nil for a question where Jev picks none" do
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, verb: :none, item: :none))
    assert {:ok, %{verb: nil, item: nil}} = pick("Good evening")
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

  test "makes no call for no questions" do
    assert :none = pick("Good evening", [])
  end

  # #964: Jev takes at most 255 options, none included; more raised in the play page.
  test "makes no call and does not raise when a question has more than 254 options" do
    places = Enum.map(1..255, &{"place #{&1}", "place #{&1}"})
    assert :none = pick("Hello", put_in(@questions[:verb].options, places))
  end
end
