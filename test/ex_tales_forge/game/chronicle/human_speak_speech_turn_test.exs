defmodule TalesForge.Game.Chronicle.HumanSpeakSpeechTurnTest do
  @moduledoc """
  Issue #1277: bargaining figures and playful banter classified as /say by Jev
  reach a normal turn instead of a /give or /buy clarify prompt.
  """
  # async: false - sets global Application env keys for TalkStub and the LLM stub
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Sessions

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "Human speak", adventure_id: "tin_valley"})

    id = session.id
    _ = Chronicle.run(id, :start)

    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")

      for key <- [:chronicle_talk_pid, :chronicle_talk_reads, :chronicle_talk_lines],
          do: Application.delete_env(:ex_tales_forge, key)
    end)

    stub_llm(fn _kind, _user, _system -> :default end)
    me = Chronicle.Cast.player(id)
    assert Facts.place(Chronicle.load(id), me) == Ids.start_place_id()
    %{id: id, me: me}
  end

  defp turns(id),
    do:
      Repo.aggregate(
        from(t in TalesForge.Game.Schemas.Turn, where: t.game_session_id == ^id),
        :count
      )

  test "bargaining figure and banter reach a normal turn instead of /give or /buy clarify", %{
    id: id,
    me: me
  } do
    keeper = Ids.keeper_id()
    rows_before = Chronicle.load(id)
    purse_before = Chronicle.purse(rows_before, me)
    keeper_purse_before = Chronicle.purse(rows_before, keeper)

    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
      "30 gold" => %{verb: "/say"},
      "I'll work the tap, thank you!" => %{verb: "/say"}
    })

    for {text, expected_turns} <- [{"30 gold", 1}, {"I'll work the tap, thank you!", 2}] do
      assert {:ok, _reply} = Sessions.submit_message(id, text)
      assert turns(id) == expected_turns
    end

    rows_after = Chronicle.load(id)
    assert Chronicle.purse(rows_after, me) == purse_before
    assert Chronicle.purse(rows_after, keeper) == keeper_purse_before
  end

  test "Jev menu offers out as a place option when the current place has a way out", %{
    id: id,
    me: me
  } do
    menu = Allowed.commands(Chronicle.load(id), me)
    assert "out" in menu.slots.place
  end
end
