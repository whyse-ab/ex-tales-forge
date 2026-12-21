defmodule TalesForgeWeb.PlayLive.SayTest do
  # #964: the player talks to the people around them with /say. Jev is the
  # stub (`TalesForge.Game.Chronicle.TalkStub`), and the GM and the NPC Actor
  # (decision 0068) are a stubbed LLM.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Names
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
      kind, user, _system when kind in [:gm, :npc_actor] ->
        send(test_pid, {:prompt, kind, user})
        %{"narrative" => @reply}

      _kind, _user, _system ->
        :default
    end)

    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    %{view: view, id: session.id}
  end

  defp said(id), do: for(%{payload: %{"fact" => "said"} = f} <- Chronicle.load(id), do: f)

  # What Brenna hears this turn in her NPC Actor prompt (decision 0068).
  defp brenna_heard(prompt) do
    assert prompt =~ ~s("name": "Brenna Holt")
    [_, heard] = String.split(prompt, "## This turn\n", parts: 2)
    heard
  end

  for text <- ["Hello", "/say Hello", "'Hello"] do
    test "#{text} books what was said and Brenna answers in the story, with no error",
         %{view: view, id: id} do
      view |> form("#action-form", %{message: unquote(text)}) |> render_submit()
      render(view)

      assert [%{"words" => "Hello"}] = said(id)
      assert_received {:prompt, :npc_actor, prompt}
      assert brenna_heard(prompt) =~ "<<player_text>>Hello<</player_text>>"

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
    assert_received {:prompt, :npc_actor, prompt}
    assert brenna_heard(prompt) =~ "evening! cold night isnt?"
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
    assert_received {:prompt, :gm, prompt}
    assert prompt =~ ~s(The player said to the room: "evening! cold night isnt?")
    assert prompt =~ "Nobody answers: the words fall flat."
    refute prompt =~ "group reaction"
    refute html =~ ~r/engine/i
  end

  test "after talk with the guild man, /say to brenna holt: ... goes to Brenna (#1041)",
       %{conn: conn, view: view, id: id} do
    full_room(id, "valley_inn")
    guild = Session.id(id, "guild_man")
    brenna = Session.id(id, "innkeep")

    view
    |> form("#action-form", %{message: "/say good evening to guild man with the ledger"})
    |> render_submit()

    render(view)
    assert [%{"listener" => ^guild}] = said(id)
    assert_received {:prompt, :npc_actor, _}

    # In tests Oban runs inline, so `turn_processing` arrives after
    # `turn_completed` and the input stays off. A new page load turns it on.
    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{id}")

    view
    |> form("#action-form", %{message: "/say to brenna holt: who sells ale here?"})
    |> render_submit()

    render(view)
    assert [_, %{"listener" => ^brenna, "words" => "who sells ale here?"}] = said(id)
    assert_received {:prompt, :npc_actor, prompt}
    assert brenna_heard(prompt) =~ "who sells ale here?"
    refute has_element?(view, "#flash-error")
  end

  test "free-text speech to an unknown stranger keeps player prose in YOU SAID and hides the canonical name (#1141)",
       %{view: view, id: id} do
    brenna = Session.id(id, "innkeep")
    player = Cast.player(id)
    refute Names.knows?(Chronicle.load(id), player, brenna)

    prose = "Good evening, any hot stew left?"

    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
      prose => "/say to brenna holt"
    })

    view |> form("#action-form", %{message: prose}) |> render_submit()
    render(view)

    assert [%{"listener" => ^brenna, "words" => ^prose}] = said(id)
    assert_received {:prompt, :npc_actor, prompt}
    assert brenna_heard(prompt) =~ "<<player_text>>#{prose}<</player_text>>"

    player_html = view |> element(~s([id$="-player"])) |> render()
    assert player_html =~ prose
    refute player_html =~ "/say"
    refute String.downcase(player_html) =~ "brenna"
  end

  test "free-text speech to a known character keeps player prose in YOU SAID with no /say prefix (#1141)",
       %{view: view, id: id} do
    brenna = Session.id(id, "innkeep")
    player = Cast.player(id)
    _ = Chronicle.run(id, {:seed, [%{"fact" => "knows", "who" => player, "person" => brenna}]})
    assert Names.knows?(Chronicle.load(id), player, brenna)

    prose = "Evening, Brenna! Pour me an ale?"

    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
      prose => "/say to brenna holt"
    })

    view |> form("#action-form", %{message: prose}) |> render_submit()
    render(view)

    assert [%{"listener" => ^brenna, "words" => ^prose}] = said(id)
    assert_received {:prompt, :npc_actor, prompt}
    assert brenna_heard(prompt) =~ "<<player_text>>#{prose}<</player_text>>"

    player_html = view |> element(~s([id$="-player"])) |> render()
    assert player_html =~ prose
    refute player_html =~ "/say"
    refute player_html =~ "to brenna holt"
  end

  test "explicit /say slash command keeps its typed syntax in YOU SAID (#1141)",
       %{view: view, id: id} do
    brenna = Session.id(id, "innkeep")
    typed = "/say Good evening to brenna"

    view |> form("#action-form", %{message: typed}) |> render_submit()
    render(view)

    assert [%{"listener" => ^brenna, "words" => "Good evening"}] = said(id)
    assert_received {:prompt, :npc_actor, prompt}
    assert brenna_heard(prompt) =~ "<<player_text>>Good evening<</player_text>>"

    player_html = view |> element(~s([id$="-player"])) |> render()
    assert player_html =~ typed
  end
end
