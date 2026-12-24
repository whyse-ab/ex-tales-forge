defmodule TalesForgeWeb.PlayLive.PlainProseTest do
  @moduledoc """
  Issue #1214: full paths for chronicle pickup and turn reply strip Markdown
  emphasis marks before storage and display on the play page.
  """
  # async: false - sets Application env (:chronicle_talk_lines) and LLM stub
  use TalesForgeWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Story
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Schemas.{SessionEvent, Turn}
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  setup %{conn: conn} do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
      Application.delete_env(:ex_tales_forge, :chronicle_talk_lines)
    end)

    %{conn: log_in_admin(conn)}
  end

  test "chronicle pickup strips ** from stored story entry and play page", %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Plain Pickup", adventure_id: "tin_valley"})

    _ = Chronicle.run(session.id, :start)
    actor = Chronicle.Cast.player(session.id)

    Instance.chronicle(
      session.id,
      {:seed, [%{"fact" => "at", "thing" => actor, "place" => "old_adit"}]}
    )

    on_exit(fn ->
      if pid = Instance.whereis(session.id), do: GenServer.stop(pid)
    end)

    Application.put_env(:ex_tales_forge, :chronicle_talk_lines, [
      "**Why** does this tally slip sit alone on the cold stone?"
    ])

    said = Talk.player(session.id, actor, "/pick up guild tally slip")
    assert said.prose == "Why does this tally slip sit alone on the cold stone?"

    [stored] =
      Repo.all(
        from e in SessionEvent,
          where: e.game_session_id == ^session.id and e.kind == ^Story.kind()
      )

    assert stored.payload["prose"] == "Why does this tally slip sit alone on the cold stone?"
    refute stored.payload["prose"] =~ "**"

    {:ok, _view, html} = live(conn, ~p"/play/#{session.id}")
    assert html =~ "Why does this tally slip sit alone on the cold stone?"
    refute html =~ "**Why**"
  end

  test "turn reply strips ** and __ from stored turn narrative and play page", %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Plain Turn", adventure_id: "tin_valley"})

    on_exit(fn ->
      if pid = Instance.whereis(session.id), do: GenServer.stop(pid)
    end)

    stub_llm(fn
      kind, _user, _system when kind in [:gm, :character_voice] ->
        %{"narrative" => "Brenna sets a **heavy** mug down and whispers __softly__."}

      _kind, _user, _system ->
        :default
    end)

    assert {:ok, %{status: :processing}} =
             Sessions.submit_message(session.id, "search the inn")

    turn =
      Repo.one!(
        from t in Turn,
          where: t.game_session_id == ^session.id
      )

    assert turn.narrative == "Brenna sets a heavy mug down and whispers softly."
    refute turn.narrative =~ "**"
    refute turn.narrative =~ "__"

    {:ok, _view, html} = live(conn, ~p"/play/#{session.id}")
    assert html =~ "Brenna sets a heavy mug down and whispers softly."
    refute html =~ "**heavy**"
    refute html =~ "__softly__"
  end
end
