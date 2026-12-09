defmodule TalesForgeWeb.AdminLive.TurnLive.ShowTest do
  @moduledoc """
  Card A1: the admin one-turn view. Turn 1 is an old turn (no turn number on
  its events, no record). Turns 2 and 3 are recorded and share a tick, as
  zero-tick turns do.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.GameCharacter.Rows
  alias TalesForge.GameSessions
  alias TalesForge.Repo

  alias TalesForge.Schemas.{
    AICall,
    CharacterMemory,
    GameCharacter,
    SessionEvent,
    Turn,
    TurnRecord
  }

  setup %{conn: conn} do
    {:ok, session} = GameSessions.create_session(%{name: "Turn View Test"})
    [npc | _] = Rows.list(session.id)
    character = Repo.get_by!(GameCharacter, game_session_id: session.id, slug: npc.npc_id)

    turn(session, 1, "I look around")
    turn(session, 2, "I ask the innkeeper for stew")
    turn(session, 3, "I ask again")
    reasoning(session, 1, 5, nil)
    reasoning(session, 2, 7, 2)
    reasoning(session, 3, 7, 3)

    check_old = event(session, "turn.prose_mismatch", 5, nil, %{"note" => "old check"})
    event(session, "turn.prose_mismatch", 7, 2, %{"note" => "new check"})
    outcome = event(session, "turn.outcome", 7, 2, outcome_record())
    turn3 = event(session, "turn.npc_repeat", 7, 3, %{})

    Repo.insert!(%TurnRecord{
      game_session_id: session.id,
      turn_number: 2,
      gm_prompt: %{
        "messages" => [
          %{"role" => "system", "content" => "You are the GM."},
          %{"role" => "user", "content" => "The player asks for stew."}
        ]
      },
      npc_purses: %{character.slug => %{"location_id" => "inn", "coins" => %{"copper" => 9}}}
    })

    Repo.insert!(%AICall{
      game_session_id: session.id,
      turn_number: 2,
      purpose: "turn.intent",
      model: "jev",
      status: "ok",
      latency_ms: 10,
      call_type: "function",
      meta: %{"band" => "clear", "action" => "talk"}
    })

    memory(character, outcome.id, nil)
    memory(character, turn3.id, nil)
    memory(character, nil, 7)
    memory(character, check_old.id, nil)

    {:ok, conn: log_in_admin(conn), session: session, character: character}
  end

  test "a recorded turn shows every section", %{conn: conn, session: session} do
    {:ok, view, html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns/2")

    assert has_element?(view, "#turn-player", "I ask the innkeeper for stew")
    assert has_element?(view, "#turn-jev", "clear")
    assert has_element?(view, "#turn-rules", "skill")
    assert has_element?(view, "#turn-rules", "turn.prose_mismatch")
    assert has_element?(view, "#turn-moved", "300")
    assert has_element?(view, "#turn-moved", "inn")
    assert has_element?(view, "#turn-output", "The innkeeper sets down a bowl.")
    assert has_element?(view, "#turn-output", "Raw GM reply")
    assert has_element?(view, "#turn-prompt #prompt-message-0", "system")
    assert has_element?(view, "#turn-prompt #prompt-message-1", "The player asks for stew.")
    refute has_element?(view, "#turn-by-tick")
    refute has_element?(view, "#turn-no-record")
    refute html =~ "old check"
  end

  test "the full prompt is plain text for the copy button", %{conn: conn, session: session} do
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns/2")

    assert has_element?(view, "#copy-prompt[type=button][phx-hook]")

    assert view |> element("#prompt-text") |> render() =~
             "[system]\nYou are the GM.\n\n[user]\nThe player asks for stew."
  end

  test "an old turn is read by tick and says so", %{conn: conn, session: session} do
    {:ok, view, html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns/1")

    assert has_element?(view, "#turn-by-tick", "by tick")
    assert has_element?(view, "#turn-no-record")
    assert has_element?(view, "#turn-prompt", "Not stored")
    assert has_element?(view, "#turn-rules", "turn.prose_mismatch")
    assert has_element?(view, "#turn-moved", "No outcome record")
    refute html =~ "new check"
  end

  test "memory counts are exact for events and marked by tick for the rest", %{
    conn: conn,
    session: session,
    character: character
  } do
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns/2")
    row = "#turn-character-#{character.slug}"

    # this turn / total up to it: one memory of an event of turn 2; the GM-written
    # memory (tick 7) and the one of the old event (tick 5) are by tick.
    assert has_element?(view, row, "1 / 1")
    assert has_element?(view, row, "+1 / +2")
    assert has_element?(view, row, "by tick")
    assert has_element?(view, "#{row} a", character.name || character.slug)
  end

  test "the purses come from the record, and the turn's characters link to their page", %{
    conn: conn,
    session: session,
    character: character
  } do
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns/2")
    path = ~p"/admin/play/sessions/#{session.id}/characters/#{character.slug}"

    assert has_element?(view, "#turn-character-#{character.slug}", ~s("copper":9))
    assert has_element?(view, ~s(#turn-characters a[href="#{path}"]))
  end

  test "previous and next move between turns", %{conn: conn, session: session} do
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns/2")

    assert has_element?(view, "#turn-nav a", "Turn 1")
    assert has_element?(view, "#turn-nav a", "Turn 3")

    view |> element("#turn-nav a", "Turn 3") |> render_click()
    assert_patch(view, ~p"/admin/play/sessions/#{session.id}/turns/3")
    assert has_element?(view, "#turn-player", "I ask again")
    refute has_element?(view, "#turn-nav a", "Turn 4")

    {:ok, first, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns/1")
    refute has_element?(first, "#turn-nav a", "Turn 0")
  end

  test "the turns list links to the view", %{conn: conn, session: session} do
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns")
    assert has_element?(view, ~s(a[href="/admin/play/sessions/#{session.id}/turns/2"]))
  end

  test "the page is read only: no form, no submit", %{conn: conn, session: session} do
    for n <- 1..3 do
      {:ok, view, html} = live(conn, ~p"/admin/play/sessions/#{session.id}/turns/#{n}")

      refute html =~ "<form"
      refute html =~ "phx-submit"
      refute has_element?(view, "form")
      refute has_element?(view, "textarea")
    end
  end

  test "a turn that does not exist goes back to the turns list", %{conn: conn, session: session} do
    for n <- ["9", "x"] do
      assert {:error, {:live_redirect, %{to: to, flash: flash}}} =
               live(conn, "/admin/play/sessions/#{session.id}/turns/#{n}")

      assert to == "/admin/play/sessions/#{session.id}/turns"
      assert flash != %{}
    end
  end

  test "signed out, the page redirects to the admin sign-in", %{session: session} do
    path = ~p"/admin/play/sessions/#{session.id}/turns/2"
    assert {:error, {:redirect, %{to: "/admin/login" <> _}}} = live(build_conn(), path)
  end

  test "a signed-in user who is not on the team is refused", %{session: session} do
    conn = log_in_non_member(build_conn())
    path = ~p"/admin/play/sessions/#{session.id}/turns/2"
    assert {:error, {:redirect, %{to: "/admin/login" <> _}}} = live(conn, path)
  end

  defp turn(session, number, action) do
    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: number,
      player_action: action,
      narrative: "The innkeeper sets down a bowl.",
      mechanical_resolution: %{"skill" => "haggling", "roll" => 42, "outcome" => "success"}
    })
  end

  # `tick` for all kinds of events; `turn_number` nil is an old event.
  defp event(session, kind, tick, turn_number, payload) do
    %SessionEvent{}
    |> SessionEvent.changeset(%{
      game_session_id: session.id,
      kind: kind,
      actor: "server",
      tick: tick,
      turn_number: turn_number,
      payload: payload
    })
    |> Repo.insert!()
  end

  # Every turn has a gm_reasoning event, which holds its turn number in the payload.
  defp reasoning(session, number, tick, event_turn) do
    %SessionEvent{}
    |> SessionEvent.changeset(%{
      game_session_id: session.id,
      kind: "gm_reasoning",
      actor: "gm",
      player_aware: false,
      tick: tick,
      turn_number: event_turn,
      payload: %{"turn_number" => number, "gm_reply" => %{"narrative" => "raw reply #{number}"}}
    })
    |> Repo.insert!()
  end

  defp memory(character, event_id, tick) do
    %CharacterMemory{}
    |> CharacterMemory.changeset(%{
      character_id: character.id,
      session_event_id: event_id,
      kind: "memory",
      text: "something happened",
      tick: tick
    })
    |> Repo.insert!()
  end

  defp outcome_record do
    %{
      "actions" => [
        %{"type" => "buy", "target" => "stew", "handler" => "trade", "status" => "ok"}
      ],
      "coins" => %{"before_copper" => 310, "after_copper" => 300, "delta_copper" => -10},
      "items" => %{"gained" => ["stew"], "lost" => []},
      "clock" => %{"tick_before" => 5, "tick_after" => 7, "time" => "evening"},
      "location" => %{"from" => "inn", "to" => "inn"}
    }
  end
end
