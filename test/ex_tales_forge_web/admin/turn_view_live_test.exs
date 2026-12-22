defmodule TalesForgeWeb.AdminLive.TurnViewLiveTest do
  @moduledoc """
  Card A1 (#812): the read-only turn view `/admin/play/sessions/:id/turns/:n`.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Characters.People
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Schemas.TurnRecord
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  setup %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "Turn view"})
    [npc | _] = People.list(session.id)
    {:ok, conn: log_in_admin(conn), session: session, npc: npc}
  end

  defp turn_path(session, n), do: "/admin/play/sessions/#{session.id}/turns/#{n}"

  defp turn!(session, number, attrs \\ %{}) do
    Repo.insert!(
      struct!(
        %Turn{
          game_session_id: session.id,
          turn_number: number,
          player_action: "I ask Brenna for stew",
          narrative: "Brenna asks: the stew, or the stew and the bread?",
          mechanical_resolution: %{
            "skill" => "persuasion",
            "roll" => 8,
            "effective_skill" => 6,
            "outcome" => "success"
          }
        },
        attrs
      )
    )
  end

  defp event!(session, kind, attrs) do
    Repo.insert!(
      struct!(
        %SessionEvent{game_session_id: session.id, kind: kind, actor: "server", tick: 7},
        attrs
      )
    )
  end

  defp recorded_turn(session, npc) do
    turn!(session, 3)

    Repo.insert!(%AICall{
      game_session_id: session.id,
      turn_number: 3,
      purpose: "turn.intent",
      call_type: "jev",
      model: "jev",
      status: "ok",
      latency_ms: 5,
      meta: %{
        "band" => "clarify",
        "action" => "buy",
        "target" => "innkeep",
        "top2" => [["buy", 0.55], ["speak", 0.3]],
        "confidence" => 0.55,
        "clarify" => ["the stew", "the stew and the bread"]
      }
    })

    Repo.insert!(%TurnRecord{
      game_session_id: session.id,
      turn_number: 3,
      gm_prompt: %{
        "messages" => [
          %{"role" => "system", "content" => "You are the GM of Tin Valley."},
          %{"role" => "user", "content" => "The player says something unclear."}
        ]
      },
      npc_purses: %{
        npc.npc_id => %{"location_id" => "valley_inn", "coins" => %{"copper" => 12}}
      }
    })

    event!(session, "turn.outcome", %{
      turn_number: 3,
      payload: %{
        "actions" => [
          %{
            "type" => "buy",
            "target" => "innkeep",
            "status" => "rejected",
            "reason" => "Premise check: unclear which goods"
          }
        ],
        "coins" => %{"before_copper" => 300, "after_copper" => 300, "delta_copper" => 0},
        "items" => %{"gained" => [], "lost" => []},
        "clock" => %{"tick_before" => 7, "tick_after" => 7, "time" => nil},
        "location" => %{"from" => "valley_inn", "to" => "valley_inn"}
      }
    })

    event!(session, "gm_reasoning", %{
      turn_number: 3,
      payload: %{"turn_number" => 3, "gm_reply" => %{"narrative" => "Brenna asks back."}}
    })
  end

  test "a recorded turn shows player text, Jev read, GM prompt, what moved and GM reply",
       %{conn: conn, session: session, npc: npc} do
    recorded_turn(session, npc)

    {:ok, view, _html} = live(conn, "/admin/play/sessions/#{session.id}/turns/3")

    assert has_element?(view, "#turn-player-text", "I ask Brenna for stew")

    jev = view |> element("#turn-jev-read") |> render()
    assert jev =~ "clarify"
    assert jev =~ "buy"
    assert jev =~ "innkeep"
    assert jev =~ "speak 0.30"
    assert jev =~ "0.55"
    assert jev =~ "the stew and the bread"

    prompt = view |> element("#turn-gm-prompt") |> render()
    assert prompt =~ "You are the GM of Tin Valley."
    assert prompt =~ "The player says something unclear."
    assert has_element?(view, "#copy-gm-prompt", "Copy full prompt")

    moved = view |> element("#turn-what-moved") |> render()
    assert moved =~ "Rejected: buy (innkeep). Reason: Premise check: unclear which goods"
    assert moved =~ "30 silver → 30 silver"

    reply = view |> element("#turn-gm-reply") |> render()
    assert reply =~ "Brenna asks: the stew, or the stew and the bread?"
    assert reply =~ "Brenna asks back."

    assert has_element?(view, "#turn-roll", "Persuasion: rolled 8, needed 6 or under — success.")
    assert has_element?(view, ~s(#turn-npc-purses [data-purse="#{npc.npc_id}"]))

    assert has_element?(
             view,
             ~s(#turn-place [data-present="#{npc.npc_id}"] a[href="/admin/play/sessions/#{session.id}/characters/#{npc.npc_id}"])
           )

    refute has_element?(view, "[data-missing]")
    refute has_element?(view, "[data-by-tick]")
  end

  test "the page is full width and has three columns from 1440 px", %{
    conn: conn,
    session: session,
    npc: npc
  } do
    recorded_turn(session, npc)
    {:ok, view, _html} = live(conn, "/admin/play/sessions/#{session.id}/turns/3")

    # app.css drops the admin width cap on a page that has this marker.
    assert has_element?(view, "#turn-view-full-width")
    css = File.read!("assets/css/app.css")
    assert css =~ ".admin-shell:has(#turn-view-full-width) .max-w-6xl"
    assert has_element?(view, "#turn-view.min-\\[1440px\\]\\:grid-cols-3")
    assert has_element?(view, "#turn-column-input #turn-player-text")
    assert has_element?(view, "#turn-column-world #turn-what-moved")
    assert has_element?(view, "#turn-column-gm #turn-gm-prompt")
  end

  test "a turn without a record shows the missing marks", %{conn: conn, session: session} do
    turn!(session, 1)

    {:ok, view, _html} = live(conn, turn_path(session, 1))

    assert has_element?(view, "#turn-player-text", "I ask Brenna for stew")
    assert has_element?(view, "#turn-gm-prompt [data-missing]", "Missing: no GM prompt")
    assert has_element?(view, "#turn-npc-purses [data-missing]", "Missing: no turn record")
    assert has_element?(view, "#turn-what-moved [data-missing]", "Missing: no outcome record")
    assert has_element?(view, "#turn-jev-read [data-missing]", "Missing: no Jev read")
    refute has_element?(view, "#copy-gm-prompt")
  end

  test "data tied only to a world tick is marked by tick", %{conn: conn, session: session} do
    turn!(session, 2)
    turn!(session, 3)

    # Since A1b the turn's own reasoning event gives the tick of turns 2 and 3.
    for n <- [2, 3] do
      event!(session, "gm_reasoning", %{
        turn_number: n,
        tick: 9,
        payload: %{"turn_number" => n, "gm_reply" => %{"narrative" => "Reply #{n}"}}
      })
    end

    # An older premise finding has no turn number, only the tick 9.
    event!(session, "player.false_premise", %{
      tick: 9,
      payload: %{
        "claims" => [
          %{"kind" => "item", "claim" => "my sword", "correction" => "you have no sword"}
        ]
      }
    })

    # A finding of another tick is not shown.
    event!(session, "turn.prose_mismatch", %{
      tick: 4,
      payload: %{"mismatches" => [%{"kind" => "coins", "detail" => "three copper"}]}
    })

    # Full view: turn 3 has the same rules as turn 2, so Changes hides them.
    for n <- [2, 3] do
      {:ok, view, _html} = live(conn, turn_path(session, n) <> "?view=full")
      rules = view |> element("#turn-rules-fired") |> render()
      assert rules =~ "Premise findings"
      assert rules =~ "my sword"
      assert rules =~ "by tick"
      refute rules =~ "three copper"
      refute has_element?(view, "#turn-gm-reply [data-by-tick]")
    end
  end

  test "an old gm_reasoning event with its turn number in the payload is keyed by turn",
       %{conn: conn, session: session} do
    turn!(session, 1)

    event!(session, "gm_reasoning", %{
      tick: 3,
      payload: %{"turn_number" => 1, "gm_reply" => %{"narrative" => "Old raw reply"}}
    })

    {:ok, view, _html} = live(conn, turn_path(session, 1))
    assert has_element?(view, "#turn-gm-reply", "Old raw reply")
    refute has_element?(view, "#turn-gm-reply [data-by-tick]")
  end

  test "a turn number with no turn says so", %{conn: conn, session: session} do
    {:ok, view, _html} = live(conn, turn_path(session, 99))
    assert has_element?(view, "#turn-not-found", "This session has no turn 99.")
  end

  test "a signed-out visitor and a non-team member are refused", %{session: session} do
    for conn <- [build_conn(), log_in_non_member(build_conn())] do
      assert redirected_to(get(conn, turn_path(session, 1))) =~ "/admin/login"
    end
  end

  describe "step through turns (A1b-UI, #829)" do
    setup %{session: session} do
      turn!(session, 1)
      turn!(session, 2, %{player_action: "I ask Brenna for bread"})
      turn!(session, 3)
      :ok
    end

    test "previous and next link to turn n-1 and n+1 with the arrow keys", %{
      conn: conn,
      session: session
    } do
      {:ok, view, _html} = live(conn, turn_path(session, 2))

      assert has_element?(view, "#turn-position", "Turn 2 of 3")

      assert has_element?(
               view,
               ~s(a#turn-prev[href="#{turn_path(session, 1)}"][data-turn-key="ArrowLeft"])
             )

      assert has_element?(
               view,
               ~s(a#turn-next[href="#{turn_path(session, 3)}"][data-turn-key="ArrowRight"])
             )

      # The keys follow the links in the browser (colocated hook TurnKeys).
      assert has_element?(view, ~s(#turn-step[phx-hook$="TurnKeys"]))

      view |> element("#turn-next") |> render_click()
      assert_patch(view, turn_path(session, 3))
      assert has_element?(view, "#turn-position", "Turn 3 of 3")
    end

    test "the previous link is disabled on the first turn and the next on the last", %{
      conn: conn,
      session: session
    } do
      {:ok, view, _html} = live(conn, turn_path(session, 1))
      assert has_element?(view, ~s(span#turn-prev[aria-disabled="true"]))
      refute has_element?(view, ~s([data-turn-key="ArrowLeft"]))
      assert has_element?(view, ~s(a#turn-next[data-turn-key="ArrowRight"]))

      {:ok, view, _html} = live(conn, turn_path(session, 3))
      assert has_element?(view, ~s(span#turn-next[aria-disabled="true"]))
      refute has_element?(view, ~s([data-turn-key="ArrowRight"]))
      assert has_element?(view, ~s(a#turn-prev[data-turn-key="ArrowLeft"]))
    end

    test "turn 1 shows plain content with a note", %{conn: conn, session: session} do
      {:ok, view, _html} = live(conn, turn_path(session, 1))

      refute has_element?(view, "[data-diff]")
      assert has_element?(view, "#turn-player-text [data-diff-note]", "no previous turn")
      assert has_element?(view, "#turn-player-text pre", "I ask Brenna for stew")
    end

    test "a changed section shows the changed line marked", %{conn: conn, session: session} do
      {:ok, view, _html} = live(conn, turn_path(session, 2))

      assert has_element?(
               view,
               ~s(#turn-player-text [data-diff-line="del"]),
               "− I ask Brenna for stew"
             )

      assert has_element?(
               view,
               ~s(#turn-player-text [data-diff-line="ins"]),
               "+ I ask Brenna for bread"
             )

      # The roll is equal on both turns, so it is one line.
      assert has_element?(view, "#turn-roll [data-diff-unchanged]", "Roll: unchanged")
      refute has_element?(view, "#turn-roll [data-diff]")
    end

    test "a prompt that differs by one line shows that line with its context only (#837)",
         %{conn: conn, session: session} do
      prompt = fn changed ->
        content =
          Enum.map_join(1..40, "\n", fn
            20 -> changed
            i -> "line #{i}"
          end)

        %{"messages" => [%{"role" => "system", "content" => content}]}
      end

      for {n, line} <- [{1, "line 20"}, {2, "line 20 changed"}] do
        Repo.insert!(%TurnRecord{
          game_session_id: session.id,
          turn_number: n,
          gm_prompt: prompt.(line)
        })
      end

      {:ok, view, _html} = live(conn, turn_path(session, 2))

      hunk = "#turn-gm-prompt [data-diff-hunk]"
      assert has_element?(view, ~s(#{hunk} [data-diff-line="del"]), "− line 20")
      assert has_element?(view, ~s(#{hunk} [data-diff-line="ins"]), "+ line 20 changed")
      assert has_element?(view, hunk, "line 17")
      assert has_element?(view, hunk, "line 23")
      refute has_element?(view, hunk, "line 16")
      refute has_element?(view, hunk, "line 24")

      # The other lines are in two closed rows that open in place.
      assert has_element?(view, "#turn-gm-prompt details summary", "… 17 unchanged lines")
      refute has_element?(view, "#turn-gm-prompt details[open]")
    end

    test "a section that the previous turn does not store shows plain content with a note",
         %{conn: conn, session: session} do
      Repo.insert!(%TurnRecord{
        game_session_id: session.id,
        turn_number: 2,
        gm_prompt: %{"messages" => [%{"role" => "system", "content" => "GM of turn 2."}]}
      })

      {:ok, view, _html} = live(conn, turn_path(session, 2))

      assert has_element?(
               view,
               "#turn-gm-prompt [data-diff-note]",
               "previous turn has no stored data"
             )

      assert has_element?(view, "#gm-prompt-text", "GM of turn 2.")
      refute has_element?(view, "#turn-gm-prompt [data-diff]")
    end

    test "one page-level link pair switches between changes and full", %{
      conn: conn,
      session: session
    } do
      {:ok, view, _html} = live(conn, turn_path(session, 2))
      assert has_element?(view, ~s(#turn-mode-changes[aria-current="page"]))
      assert has_element?(view, "[data-diff]")

      view |> element("#turn-mode-full") |> render_click()
      assert_patch(view, turn_path(session, 2) <> "?view=full")
      assert has_element?(view, ~s(#turn-mode-full[aria-current="page"]))
      refute has_element?(view, "[data-diff]")
      assert has_element?(view, "#turn-player-text pre", "I ask Brenna for bread")

      # Previous and next keep the full view.
      assert has_element?(view, ~s(a#turn-next[href="#{turn_path(session, 3)}?view=full"]))
    end
  end

  test "the page has no form and no write event", %{conn: conn, session: session, npc: npc} do
    recorded_turn(session, npc)
    {:ok, view, html} = live(conn, turn_path(session, 3))

    # The admin shell has its own client-side theme buttons, so check the page
    # body (the turn view inside <main>) and the whole page for forms.
    body = view |> element("#admin-main") |> render()
    refute html =~ "<form"
    refute body =~ "<form"
    refute body =~ "phx-submit"
    refute body =~ "phx-change"
    refute body =~ "phx-click"

    source =
      TalesForgeWeb.AdminLive.TurnLive.Show.module_info(:compile)[:source] |> File.read!()

    refute source =~ "handle_event"
    refute source =~ "pushEvent"
    refute source =~ "phx-click"
  end

  test "coin moves format copper amounts as silver instead of raw copper", %{
    conn: conn,
    session: session
  } do
    turn!(session, 4)

    event!(session, "turn.outcome", %{
      turn_number: 4,
      payload: %{
        "actions" => [%{"type" => "buy", "target" => "room", "status" => "applied"}],
        "coins" => %{"before_copper" => 60, "after_copper" => 30, "delta_copper" => -30},
        "items" => %{"gained" => [], "lost" => []},
        "clock" => %{"tick_before" => 8, "tick_after" => 9, "time" => nil},
        "location" => %{"from" => "valley_inn", "to" => "valley_inn"}
      }
    })

    {:ok, view, _html} = live(conn, "/admin/play/sessions/#{session.id}/turns/4")
    moved = view |> element("#turn-what-moved") |> render()
    assert moved =~ "6 silver → 3 silver"
    refute moved =~ "30 copper"
  end
end
