defmodule TalesForgeWeb.PlayLive.SayTest do
  # #964: the player talks to the people around them with /say. Jev is the
  # stub (`TalesForge.Game.Chronicle.TalkStub`) and the GM is a stubbed LLM.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions

  @reply ~s(Brenna Holt wipes her hands. "Evening, love. What will it be?")

  setup %{conn: conn} do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    {:ok, session} = Sessions.create_session(%{name: "Say", adventure_id: "tin_valley"})
    _ = Chronicle.run(session.id, :start)

    # Since #1001 five more people start in the common room. These tests need
    # Brenna as the only other person there, so the five go out.
    out =
      for slug <- ~w(marit_harrow wil_carrow lem_drury guild_man guild_man_2),
          do: %{
            "fact" => "at",
            "thing" => Session.id(session.id, slug),
            "place" => "market_square"
          }

    _ = Chronicle.run(session.id, {:seed, out})

    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
      "Hello" => "/say to brenna holt"
    })

    on_exit(fn ->
      Application.delete_env(:ex_tales_forge, :chronicle_talk_reads)
      if pid = Instance.whereis(session.id), do: GenServer.stop(pid)
    end)

    test_pid = self()

    stub_llm(fn
      :gm, user, _system ->
        send(test_pid, {:gm_prompt, user})
        %{"narrative" => @reply}

      _kind, _user, _system ->
        :default
    end)

    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    %{view: view, id: session.id}
  end

  defp said(id), do: for(%{payload: %{"fact" => "said"} = f} <- Chronicle.load(id), do: f)

  defp brenna_heard(prompt) do
    [_, npcs] = String.split(prompt, "## Present NPCs (merged definition + runtime)", parts: 2)
    [json | _] = String.split(npcs, "\n## ", parts: 2)

    json
    |> Jason.decode!()
    |> Enum.find(&String.starts_with?(&1["own_name"] || "", "Brenna Holt"))
    |> Map.get("heard")
  end

  for text <- ["Hello", "/say Hello", "'Hello"] do
    test "#{text} books what was said and Brenna answers in the story, with no error",
         %{view: view, id: id} do
      view |> form("#action-form", %{message: unquote(text)}) |> render_submit()
      render(view)

      assert [%{"words" => "Hello"}] = said(id)
      assert_received {:gm_prompt, prompt}
      assert brenna_heard(prompt) =~ ~s("Hello")

      assert has_element?(view, ~s([id$="-player"]), "Hello")
      assert has_element?(view, ~s([id$="-gm"]), "Evening, love.")
      refute has_element?(view, "#flash-error")
    end
  end

  # #1010: the five who start in the common room come back.
  defp full_room(id, brenna_place) do
    back =
      for slug <- ~w(marit_harrow wil_carrow lem_drury guild_man guild_man_2),
          do: %{"fact" => "at", "thing" => Session.id(id, slug), "place" => "valley_inn"}

    brenna = %{"fact" => "at", "thing" => Session.id(id, "innkeep"), "place" => brenna_place}
    _ = Chronicle.run(id, {:seed, back ++ [brenna]})
  end

  test "in the full common room, words to the room start Brenna's turn, with no engine text",
       %{view: view, id: id} do
    full_room(id, "valley_inn")
    view |> form("#action-form", %{message: "'evening! cold night isnt?"}) |> render_submit()
    html = render(view)

    assert [%{"listener" => listener, "words" => "evening! cold night isnt?"}] = said(id)
    assert listener == Session.id(id, "innkeep")
    assert_received {:gm_prompt, prompt}
    assert brenna_heard(prompt) =~ ~s("evening! cold night isnt?")
    refute prompt =~ "## The player speaks to the room"
    assert has_element?(view, ~s([id$="-gm"]), "Evening, love.")
    refute html =~ ~r/engine/i
  end

  test "with no keeper and nobody who spoke to the player, the words fall flat",
       %{view: view, id: id} do
    full_room(id, "market_square")
    view |> form("#action-form", %{message: "'evening! cold night isnt?"}) |> render_submit()
    html = render(view)

    assert [%{"listener" => nil}] = said(id)
    assert_received {:gm_prompt, prompt}
    assert prompt =~ ~s(The player said to the room: "evening! cold night isnt?")
    assert prompt =~ "Nobody answers: the words fall flat."
    refute prompt =~ "group reaction"
    refute html =~ ~r/engine/i
  end
end
