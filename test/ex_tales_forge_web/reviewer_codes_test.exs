defmodule TalesForgeWeb.ReviewerCodesTest do
  # async: false - the test changes the global :reviewer_access application env
  use TalesForgeWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias TalesForge.Accounts.PlayerAuth
  alias TalesForge.Accounts.ReviewerCodes
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @shared_code "shared-reviewer-code-test"
  @anna_code "anna-reviewer-code-test-1"
  @erik_code "erik-reviewer-code-test-2"
  @short_code "short-code-test"
  @until Date.to_iso8601(Date.add(Date.utc_today(), 1))

  setup do
    saved = Application.get_env(:ex_tales_forge, :reviewer_access)
    on_exit(fn -> Application.put_env(:ex_tales_forge, :reviewer_access, saved) end)
    :ok
  end

  defp configure(opts) do
    Application.put_env(:ex_tales_forge, :reviewer_access, Keyword.put_new(opts, :until, @until))
  end

  defp sign_in(code) do
    post(build_conn(), ~p"/sign-in/reviewer", %{"code" => code})
  end

  defp owner(conn), do: PlayerAuth.viewer(conn).owner

  defp start_game(conn) do
    {:ok, tale} = Sessions.create_session(%{adventure_id: "tin_valley", owner: owner(conn)})
    tale
  end

  defp sees_game?(conn, tale) do
    {:ok, view, _html} = live(recycle(conn), ~p"/")
    has_element?(view, ~s(#resume-tale[href="/play/#{tale.id}"]))
  end

  test "1: two logins with the same named code share one owner and its games" do
    configure(codes: [{"anna", @anna_code}])

    phone = sign_in(@anna_code)
    laptop = sign_in(@anna_code)
    assert redirected_to(phone) == "/"
    assert redirected_to(laptop) == "/"
    assert owner(phone) == "reviewer:label:anna"
    assert owner(laptop) == "reviewer:label:anna"

    tale = start_game(phone)
    assert sees_game?(laptop, tale)
    assert {:ok, _view, _html} = live(recycle(laptop), ~p"/play/#{tale.id}")

    assert laptop |> recycle() |> get(~p"/") |> html_response(200) =~ "anna"
    assert PlayerAuth.viewer(laptop).label == "anna"
  end

  test "2: two named reviewers have different owners and cannot see each other's games" do
    configure(codes: [{"anna", @anna_code}, {"erik", @erik_code}])

    anna = sign_in(@anna_code)
    erik = sign_in(@erik_code)
    assert owner(anna) == "reviewer:label:anna"
    assert owner(erik) == "reviewer:label:erik"

    anna_tale = start_game(anna)
    erik_tale = start_game(erik)

    refute sees_game?(erik, anna_tale)
    refute sees_game?(anna, erik_tale)
    assert_error_sent 404, fn -> get(recycle(erik), ~p"/play/#{anna_tale.id}") end
    assert_error_sent 404, fn -> get(recycle(anna), ~p"/play/#{erik_tale.id}") end
  end

  test "3: the shared code still gives each login its own random owner" do
    configure(code: @shared_code)

    conn1 = sign_in(@shared_code)
    conn2 = sign_in(@shared_code)
    assert redirected_to(conn1) == "/"
    assert owner(conn1) != owner(conn2)
    refute String.starts_with?(owner(conn1), "reviewer:label:")
    assert PlayerAuth.viewer(conn1).label == "Reviewer"

    tale = start_game(conn1)
    refute sees_game?(conn2, tale)
    assert_error_sent 404, fn -> get(recycle(conn2), ~p"/play/#{tale.id}") end
  end

  test "4: a wrong code is refused, and a past end date refuses every code and ends sessions" do
    configure(code: @shared_code, codes: [{"anna", @anna_code}])

    wrong = sign_in("wrong-reviewer-code-test")
    assert redirected_to(wrong) == "/sign-in"
    assert Phoenix.Flash.get(wrong.assigns.flash, :error) =~ "That code didn't open the door."

    anna = sign_in(@anna_code)
    assert redirected_to(anna) == "/"

    configure(
      code: @shared_code,
      codes: [{"anna", @anna_code}],
      until: Date.to_iso8601(Date.add(Date.utc_today(), -1))
    )

    assert redirected_to(sign_in(@anna_code)) == "/sign-in"
    assert redirected_to(sign_in(@shared_code)) == "/sign-in"
    assert anna |> recycle() |> get(~p"/new/tin_valley") |> redirected_to() =~ "/sign-in"
  end

  test "4: named codes alone turn the reviewer login on" do
    configure(code: nil, codes: [{"anna", @anna_code}])
    assert TalesForge.Accounts.ReviewerAuth.enabled?()
    assert redirected_to(sign_in(@anna_code)) == "/"
    assert build_conn() |> get(~p"/sign-in") |> html_response(200) =~ "Reviewer access code"
  end

  test "5: a named entry with a short code is ignored, and the warning names the label only" do
    log =
      capture_log(fn ->
        codes = ReviewerCodes.named_codes("anna:#{@anna_code}, bob:#{@short_code}")
        assert codes == [{"anna", @anna_code}]
        configure(codes: codes)
      end)

    assert log =~ "bob"
    assert log =~ "shorter than 20"
    refute log =~ @short_code
    refute log =~ @anna_code

    refused = sign_in(@short_code)
    assert redirected_to(refused) == "/sign-in"
    assert redirected_to(sign_in(@anna_code)) == "/"
  end

  test "5: bad labels and a repeated code are dropped, with warnings by label only" do
    log =
      capture_log(fn ->
        codes =
          ReviewerCodes.named_codes(
            " anna : #{@anna_code} ,Erik:#{@erik_code},:#{@erik_code},bad label:#{@erik_code},copy:#{@anna_code}"
          )

        assert codes == [{"anna", @anna_code}]
      end)

    assert log =~ "Erik"
    assert log =~ "bad label"
    assert log =~ "copy"
    refute log =~ @anna_code
    refute log =~ @erik_code
    assert ReviewerCodes.named_codes(nil) == []
  end

  test "6: the admin games list shows the player of each game" do
    configure(codes: [{"anna", @anna_code}])
    anna_tale = start_game(sign_in(@anna_code))

    configure(code: @shared_code)
    shared_tale = start_game(sign_in(@shared_code))

    {:ok, team_tale} = Sessions.create_session(%{adventure_id: "tin_valley", owner: "tf-tester"})

    for tale <- [anna_tale, shared_tale, team_tale] do
      Repo.insert!(%Turn{game_session_id: tale.id, turn_number: 1, player_action: "I look"})
    end

    {:ok, view, html} = live(log_in_admin(build_conn()), ~p"/admin/play/sessions")
    assert html =~ "Player"
    assert has_element?(view, "tr", "anna")
    assert has_element?(view, "tr", "Reviewer")
    assert has_element?(view, "tr", "tf-tester")
    assert TalesForge.Accounts.player_name(nil) == "Team"
  end

  test "7: request logs of a named-code sign-in do not contain the code" do
    configure(codes: [{"anna", @anna_code}])
    prev = Logger.level()

    log =
      capture_log(fn ->
        Logger.configure(level: :debug)

        try do
          conn = sign_in(@anna_code)
          assert redirected_to(conn) == "/"
        after
          Logger.configure(level: prev)
        end
      end)

    refute log =~ @anna_code
  end
end
