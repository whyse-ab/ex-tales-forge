defmodule TalesForgeWeb.CreationLiveTest do
  # The scripted GM keeps its replies in :persistent_term, so not async.
  use TalesForgeWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.Conversation
  alias TalesForge.Characters.Drafts
  alias TalesForge.Characters.Drafts.StoredDraft
  alias TalesForge.CreationGmStub
  alias TalesForge.Repo
  alias TalesForgeWeb.CreationLive

  @path "/new/tin_valley"

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp talk(conn) do
    {:ok, view, _html} = live(conn, @path)
    render_click(element(view, "#creation-prologue .ms-prologue-skip"))
    view
  end

  defp say(view, text) do
    view |> form("#creation-form", %{"line" => text}) |> render_submit()
    render_async(view)
  end

  describe "the prologue" do
    test "a new player reads it first, with Turn the page", %{conn: conn} do
      {:ok, view, html} = live(conn, @path)
      assert html =~ "You were the last one Elin Harrow hired."
      assert has_element?(view, "#creation-prologue.ms-prologue")
      assert has_element?(view, "#creation-prologue .ms-prologue-turn[phx-click=turn_page]")
      refute has_element?(view, "#creation-form")
    end

    test "a patch keeps the beat: the page is phx-update=ignore, and Turn the page opens the talk (#1168)",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(
               view,
               ~s(#creation-prologue[phx-update="ignore"][phx-hook="PrologueInk"])
             )

      view |> element("#creation-prologue .ms-prologue-turn") |> render_click()
      assert_push_event(view, "prologue_done", %{})
      refute has_element?(view, "#creation-prologue")
      assert has_element?(view, "#creation-form")
    end

    test "Turn the page opens the conversation on the fixed opening line", %{conn: conn} do
      view = talk(conn)
      refute has_element?(view, "#creation-prologue")
      assert has_element?(view, ~s([data-turn="gm"]), "Here begins a tale. Who will you be?")
      assert has_element?(view, "#creation-form")
    end
  end

  describe "the page" do
    test "starts not yet named, with a question mark seal and nine empty parts in order", %{
      conn: conn
    } do
      view = talk(conn)
      assert has_element?(view, ~s(#part-title[data-unnamed="true"]), "Not yet named")
      assert has_element?(view, "#creation-parts .ms-parts-seal", "?")
      refute has_element?(view, ~s(#part-origin [aria-checked="true"]))

      ids =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#creation-parts > section")
        |> LazyHTML.attribute("id")

      assert ids ==
               ~w(part-name part-sex part-people part-class part-origin part-sheet part-carry part-look part-story)
    end

    test "fills in when the GM fills the parts, marked as the GM's", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.say(), CreationGmStub.fill()])
      view = talk(conn)
      say(view, "I am a quiet sort.")
      assert has_element?(view, "#part-title", "Not yet named")
      say(view, "A miner off the west road.")

      assert has_element?(view, ~s(#part-title[data-unnamed="false"]), "Senn")
      assert has_element?(view, "#creation-parts .ms-parts-seal", "S")
      assert has_element?(view, ~s(#part-origin [aria-checked="true"]), "Miner")
      assert has_element?(view, "#part-name-by", "GM's suggestion")
      assert has_element?(view, ~s(#part-name[data-fresh="true"]))
      assert has_element?(view, "#part-story-value", "Senn came off the west road")
    end
  end

  describe "the conversation" do
    test "the player's line and the GM's answer join the story", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.say("Which road did you come by?")])
      view = talk(conn)
      say(view, "I am a <b>miner</b>.")

      assert has_element?(view, ~s([data-turn="player"]), "You said")
      assert render(view) =~ "I am a &lt;b&gt;miner&lt;/b&gt;."
      refute has_element?(view, "#creation-story b")
      assert has_element?(view, ~s([data-turn="gm"]), "Which road did you come by?")
      refute has_element?(view, "#creation-thinking")
    end

    test "a GM fill shows the paragraph and keeps the quill open", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.fill()])
      view = talk(conn)
      say(view, "Senn, a human man, a warrior, a miner.")

      assert has_element?(view, "#part-story-value", "Senn came off the west road")
      assert has_element?(view, "#creation-begin:not([disabled])")
      refute has_element?(view, "#creation-line[disabled]")
      refute has_element?(view, "#creation-write[disabled]")
      refute has_element?(view, "#creation-full")
    end

    test "an empty line does nothing and asks nothing", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.say()])
      view = talk(conn)
      say(view, "   ")
      refute_received {:creation_gm_request, _}
      assert length(:binary.matches(render(view), "data-turn")) == 1
    end

    test "the GM is asked with the draft id, not a made-up string", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.say()])
      view = talk(conn)
      say(view, "Hello")

      assert_received {:creation_gm_request, %{draft_id: draft_id}}
      assert {:ok, _} = Ecto.UUID.cast(draft_id)
      assert {^draft_id, _draft} = Drafts.latest("tf-tester", "tin_valley")
      assert_patch(view, "#{@path}/#{draft_id}")
    end

    test "two bad replies give the apology and the player's line stays", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.fill(%{"move" => "settle"}), %{"say" => "  "}])
      view = talk(conn)

      log = capture_log(fn -> say(view, "A dragon.") end)

      assert log =~ "reason=unknown_key:move"
      assert log =~ "reason=missing_say"
      assert has_element?(view, ~s([data-turn="player"]), "A dragon.")
      assert has_element?(view, ~s([data-turn="gm"]), "The thread slipped")
      assert has_element?(view, "#part-title", "Not yet named")
      refute has_element?(view, "#creation-line[disabled]")
    end

    test "a 25th line is still taken: the quill stays open and there is no full-page note", %{
      conn: conn
    } do
      CreationGmStub.install(List.duplicate(CreationGmStub.say(), 25))
      view = talk(conn)
      for i <- 1..25, do: say(view, "line #{i}")

      assert has_element?(view, ~s([data-turn="player"]), "line 25")
      refute has_element?(view, "#creation-closed")
      refute has_element?(view, "#creation-full")
      refute has_element?(view, "#creation-line[disabled]")
      refute has_element?(view, "#creation-write[disabled]")
    end
  end

  describe "the draft" do
    test "is saved with the first line, before the GM answers", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.say()])
      view = talk(conn)
      refute Drafts.latest("tf-tester", "tin_valley")

      view |> form("#creation-form", %{"line" => "Hello there"}) |> render_submit()

      assert {_id, %{conversation: %Conversation{turns: turns}}} =
               Drafts.latest("tf-tester", "tin_valley")

      assert {:player, "Hello there"} in turns
      render_async(view)
    end

    test "a visit alone makes no row, not even after the prologue", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)
      render_click(element(view, "#creation-prologue .ms-prologue-skip"))
      {:ok, _again, _html} = live(conn, @path)

      assert Repo.aggregate(StoredDraft, :count) == 0
    end

    test "the first line makes one row and moves to its id URL; later lines update it", %{
      conn: conn
    } do
      CreationGmStub.install([CreationGmStub.say("Which road?"), CreationGmStub.say("Why?")])
      view = talk(conn)
      say(view, "Hello there")

      assert {id, _draft} = Drafts.latest("tf-tester", "tin_valley")
      assert_patch(view, "#{@path}/#{id}")

      say(view, "The west road.")
      assert [%StoredDraft{id: ^id}] = Repo.all(StoredDraft)

      assert {^id, %{conversation: %Conversation{player_turns: 2}}} =
               Drafts.latest("tf-tester", "tin_valley")
    end

    test "a reload on the id URL resumes the talk without the prologue", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.say("Which road?")])
      view = talk(conn)
      say(view, "Hello there")
      path = assert_patch(view)

      {:ok, view2, _html} = live(conn, path)
      refute has_element?(view2, "#creation-prologue")
      assert has_element?(view2, ~s([data-turn="player"]), "Hello there")
      assert has_element?(view2, ~s([data-turn="gm"]), "Which road?")
      refute has_element?(view2, "#creation-continue")
    end
  end

  describe "New character with an unfinished draft" do
    setup %{conn: conn} do
      CreationGmStub.install([CreationGmStub.say("Which road?")])
      view = talk(conn)
      say(view, "Hello there, I am broke.")
      old_path = assert_patch(view)
      {:ok, old_path: old_path, old_id: Path.basename(old_path)}
    end

    test "starts a fresh, empty draft and offers a link to the old one", ctx do
      {:ok, view, html} = live(ctx.conn, @path)

      assert has_element?(view, "#creation-prologue")
      refute html =~ "Hello there, I am broke."
      assert has_element?(view, "#creation-continue", "Continue where you left off")
      assert has_element?(view, ~s(#creation-continue[href="#{ctx.old_path}"]))
      assert has_element?(view, ".ms-prologue-header a#creation-continue.ms-creation-continue")

      render_click(element(view, "#creation-prologue .ms-prologue-skip"))
      assert length(:binary.matches(render(view), "data-turn")) == 1
      refute has_element?(view, ~s([data-turn="player"]))
      assert has_element?(view, "#part-title", "Not yet named")
      assert has_element?(view, ".ms-creation-bar a#creation-continue.ms-creation-continue")
      assert Repo.aggregate(StoredDraft, :count) == 1
    end

    test "the first line of the fresh draft makes a second row with its own spend cap", ctx do
      CreationGmStub.install([CreationGmStub.say()])
      {:ok, view, _html} = live(ctx.conn, @path)
      render_click(element(view, "#creation-prologue .ms-prologue-skip"))
      say(view, "Another hero")

      assert {new_id, _} = Drafts.latest("tf-tester", "tin_valley")
      assert new_id != ctx.old_id
      assert_received {:creation_gm_request, %{draft_id: ^new_id}}
      assert Repo.aggregate(StoredDraft, :count) == 2
      assert_patch(view, "#{@path}/#{new_id}")
      refute has_element?(view, "#creation-continue")

      assert {:ok, %{conversation: %{player_turns: 1}}} =
               Drafts.fetch("tf-tester", ctx.old_id, "tin_valley")
    end

    test "the link resumes the old conversation", ctx do
      {:ok, view, _html} = live(ctx.conn, @path)

      {:ok, old, html} =
        view |> element("#creation-continue") |> render_click() |> follow_redirect(ctx.conn)

      assert html =~ "Hello there, I am broke."
      refute has_element?(old, "#creation-prologue")
      assert has_element?(old, ~s([data-turn="gm"]), "Which road?")
      refute has_element?(old, "#creation-continue")
    end
  end

  describe "the id URL" do
    test "another player's draft is a 404, and so is a missing or malformed id", %{conn: conn} do
      {:ok, id} = Drafts.create("someone-else", CC.new("tin_valley"))

      for path <- [
            "#{@path}/#{id}",
            "#{@path}/#{Ecto.UUID.generate()}",
            "#{@path}/not-a-uuid"
          ] do
        assert_error_sent 404, fn -> get(conn, path) end
      end

      assert {:ok, _} = Drafts.fetch("someone-else", id, "tin_valley")
    end

    test "a draft of another adventure is a 404", %{conn: conn} do
      {:ok, id} = Drafts.create("tf-tester", CC.new("crossroads_ledger"))
      assert_error_sent 404, fn -> get(conn, "#{@path}/#{id}") end
    end

    test "a draft of the player's own loads", %{conn: conn} do
      {:ok, id} = Drafts.create("tf-tester", CC.new("tin_valley"))
      assert {:ok, _view, _html} = live(conn, "#{@path}/#{id}")
    end
  end

  test "an unknown adventure goes home with a flash", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/", flash: _}}} = live(conn, "/new/zz_none")
  end

  test "the page needs a signed-in team member" do
    conn = Phoenix.ConnTest.build_conn() |> Phoenix.ConnTest.get(@path)
    assert redirected_to(conn) =~ "/sign-in"
  end

  describe "the routes" do
    test "/new/:adventure is the new conversation; the old step-by-step form is gone" do
      assert %{phoenix_live_view: {CreationLive, _, _, _}} =
               Phoenix.Router.route_info(TalesForgeWeb.Router, "GET", "/new/tin_valley", "")

      assert %{phoenix_live_view: {CreationLive, _, _, _}, path_params: %{"draft_id" => "d1"}} =
               Phoenix.Router.route_info(TalesForgeWeb.Router, "GET", "/new/tin_valley/d1", "")

      refute Code.ensure_loaded?(Module.concat(TalesForgeWeb, "CreateCharacterLive"))

      refute match?(
               %{phoenix_live_view: _},
               Phoenix.Router.route_info(
                 TalesForgeWeb.Router,
                 "GET",
                 "/dev/classic/new/tin_valley",
                 ""
               )
             )
    end
  end
end
