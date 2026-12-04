defmodule TalesForgeWeb.CreationLiveTest do
  # The scripted GM keeps its replies in :persistent_term, so not async.
  use TalesForgeWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterDrafts
  alias TalesForge.CharacterDrafts.StoredDraft
  alias TalesForge.CreationGmStub
  alias TalesForge.Repo
  alias TalesForgeWeb.CreateCharacterLive
  alias TalesForgeWeb.CreationLive

  @path "/new/tin_valley"

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp talk(conn) do
    {:ok, view, _html} = live(conn, @path)
    render_click(element(view, "#creation-prologue button"))
    view
  end

  defp say(view, text) do
    view |> form("#creation-form", %{"line" => text}) |> render_submit()
    render_async(view)
  end

  describe "the prologue" do
    test "a new player reads it first, with Turn the page", %{conn: conn} do
      {:ok, view, html} = live(conn, @path)
      assert html =~ "This is a tale of tin country"
      assert has_element?(view, "#creation-prologue.ms-prologue")
      assert has_element?(view, "#creation-prologue button", "Turn the page")
      refute has_element?(view, "#creation-form")
    end

    test "Turn the page opens the conversation on the fixed opening line", %{conn: conn} do
      view = talk(conn)
      refute has_element?(view, "#creation-prologue")
      assert has_element?(view, ~s([data-ms-role="gm"]), "Here begins a tale. Who will you be?")
      assert has_element?(view, "#creation-form")
    end

    test "Crossroads has its own prologue", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/new/crossroads_ledger")
      assert html =~ "Crossroads Hamlet"
      assert html =~ "The Weary Pilgrim"
    end
  end

  describe "the slip" do
    test "starts not yet named, with a question mark seal, closed on a phone", %{conn: conn} do
      view = talk(conn)
      assert has_element?(view, "#creation-slip[data-open=false]")
      assert has_element?(view, "#creation-slip-strip", "Not yet named")
      assert has_element?(view, "#creation-slip-strip .ms-slip-seal", "?")
      assert has_element?(view, "#slip-name[data-empty=true]", "Not yet named")
      assert has_element?(view, "#slip-origin", "Not yet chosen")
    end

    test "the strip opens and closes the sheet", %{conn: conn} do
      view = talk(conn)
      render_click(element(view, "#creation-slip-strip"))
      assert has_element?(view, "#creation-slip[data-open=true]")
      assert has_element?(view, ~s(#creation-slip-strip[aria-expanded="true"]))
      render_click(element(view, "#creation-slip-strip"))
      assert has_element?(view, "#creation-slip[data-open=false]")
    end

    test "fills in when the GM agrees", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.ask(), CreationGmStub.accept()])
      view = talk(conn)
      say(view, "I am Senn.")
      assert has_element?(view, "#slip-name", "Not yet named")
      say(view, "A miner off the west road.")

      assert has_element?(view, "#slip-name[data-empty=false]", "Senn")
      assert has_element?(view, "#creation-slip-strip .ms-slip-seal", "S")
      assert has_element?(view, "#slip-origin", "Miner")
      assert has_element?(view, "#slip-line", "A quiet hand off the west road.")
    end
  end

  describe "the conversation" do
    test "the player's line and the GM's answer join the story", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.ask("Which road did you come by?")])
      view = talk(conn)
      say(view, "I am a <b>miner</b>.")

      assert has_element?(view, ~s([data-ms-role="player"]), "You said")
      assert render(view) =~ "I am a &lt;b&gt;miner&lt;/b&gt;."
      refute has_element?(view, "#creation-story b")
      assert has_element?(view, ~s([data-ms-role="gm"]), "Which road did you come by?")
      refute has_element?(view, "#creation-thinking")
    end

    test "an accepted tale shows the paragraph and keeps the quill open", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.accept()])
      view = talk(conn)
      say(view, "Senn, a miner.")

      assert has_element?(view, "#creation-agreed", "Senn came off the west road")
      assert has_element?(view, "#creation-begin")
      refute has_element?(view, "#creation-line[disabled]")
      refute has_element?(view, "#creation-write[disabled]")
      refute has_element?(view, "#creation-full")
    end

    test "an empty line does nothing and asks nothing", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.ask()])
      view = talk(conn)
      say(view, "   ")
      refute_received {:creation_gm_request, _}
      assert length(:binary.matches(render(view), "data-ms-role")) == 1
    end

    test "the GM is asked with the draft id, not a made-up string", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.ask()])
      view = talk(conn)
      say(view, "Hello")

      assert_received {:creation_gm_request, %{draft_id: draft_id}}
      assert {:ok, _} = Ecto.UUID.cast(draft_id)
      assert {^draft_id, _draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert_patch(view, "#{@path}/#{draft_id}")
    end

    test "two bad replies give the apology and the player's line stays", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.accept(%{"people" => "dragon"}), %{"move" => "ask"}])
      view = talk(conn)

      log = capture_log(fn -> say(view, "A dragon.") end)

      assert log =~ "reason=unknown_id:people"
      assert log =~ "reason=missing_say"
      assert has_element?(view, ~s([data-ms-role="player"]), "A dragon.")
      assert has_element?(view, ~s([data-ms-role="gm"]), "The thread slipped")
      assert has_element?(view, "#slip-name", "Not yet named")
      refute has_element?(view, "#creation-line[disabled]")
    end

    test "a 25th line is still taken: the quill stays open and there is no full-page note", %{
      conn: conn
    } do
      CreationGmStub.install(List.duplicate(CreationGmStub.ask(), 25))
      view = talk(conn)
      for i <- 1..25, do: say(view, "line #{i}")

      assert has_element?(view, ~s([data-ms-role="player"]), "line 25")
      refute has_element?(view, "#creation-closed")
      refute has_element?(view, "#creation-full")
      refute has_element?(view, "#creation-line[disabled]")
      refute has_element?(view, "#creation-write[disabled]")
    end
  end

  describe "the draft" do
    test "is saved with the first line, before the GM answers", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.ask()])
      view = talk(conn)
      refute CharacterDrafts.latest("tf-tester", "tin_valley")

      view |> form("#creation-form", %{"line" => "Hello there"}) |> render_submit()

      assert {_id, %{conversation: %Conversation{turns: turns}}} =
               CharacterDrafts.latest("tf-tester", "tin_valley")

      assert {:player, "Hello there"} in turns
      render_async(view)
    end

    test "a visit alone makes no row, not even after the prologue", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)
      render_click(element(view, "#creation-prologue button"))
      {:ok, _again, _html} = live(conn, @path)

      assert Repo.aggregate(StoredDraft, :count) == 0
    end

    test "the first line makes one row and moves to its id URL; later lines update it", %{
      conn: conn
    } do
      CreationGmStub.install([CreationGmStub.ask("Which road?"), CreationGmStub.ask("Why?")])
      view = talk(conn)
      say(view, "Hello there")

      assert {id, _draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert_patch(view, "#{@path}/#{id}")

      say(view, "The west road.")
      assert [%StoredDraft{id: ^id}] = Repo.all(StoredDraft)

      assert {^id, %{conversation: %Conversation{player_turns: 2}}} =
               CharacterDrafts.latest("tf-tester", "tin_valley")
    end

    test "a reload on the id URL resumes the talk without the prologue", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.ask("Which road?")])
      view = talk(conn)
      say(view, "Hello there")
      path = assert_patch(view)

      {:ok, view2, _html} = live(conn, path)
      refute has_element?(view2, "#creation-prologue")
      assert has_element?(view2, ~s([data-ms-role="player"]), "Hello there")
      assert has_element?(view2, ~s([data-ms-role="gm"]), "Which road?")
      refute has_element?(view2, "#creation-continue")
    end
  end

  describe "New character with an unfinished draft" do
    setup %{conn: conn} do
      CreationGmStub.install([CreationGmStub.ask("Which road?")])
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

      render_click(element(view, "#creation-prologue button"))
      assert length(:binary.matches(render(view), "data-ms-role")) == 1
      refute has_element?(view, ~s([data-ms-role="player"]))
      assert has_element?(view, "#slip-name", "Not yet named")
      assert has_element?(view, "#creation-continue")
      assert Repo.aggregate(StoredDraft, :count) == 1
    end

    test "the first line of the fresh draft makes a second row with its own spend cap", ctx do
      CreationGmStub.install([CreationGmStub.ask()])
      {:ok, view, _html} = live(ctx.conn, @path)
      render_click(element(view, "#creation-prologue button"))
      say(view, "Another hero")

      assert {new_id, _} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert new_id != ctx.old_id
      assert_received {:creation_gm_request, %{draft_id: ^new_id}}
      assert Repo.aggregate(StoredDraft, :count) == 2
      assert_patch(view, "#{@path}/#{new_id}")
      refute has_element?(view, "#creation-continue")

      assert {:ok, %{conversation: %{player_turns: 1}}} =
               CharacterDrafts.fetch("tf-tester", ctx.old_id, "tin_valley")
    end

    test "the link resumes the old conversation", ctx do
      {:ok, view, _html} = live(ctx.conn, @path)

      {:ok, old, html} =
        view |> element("#creation-continue") |> render_click() |> follow_redirect(ctx.conn)

      assert html =~ "Hello there, I am broke."
      refute has_element?(old, "#creation-prologue")
      assert has_element?(old, ~s([data-ms-role="gm"]), "Which road?")
      refute has_element?(old, "#creation-continue")
    end
  end

  describe "the id URL" do
    test "another player's draft is a 404, and so is a missing or malformed id", %{conn: conn} do
      {:ok, id} = CharacterDrafts.create("someone-else", CC.new("tin_valley"))

      for path <- [
            "#{@path}/#{id}",
            "#{@path}/#{Ecto.UUID.generate()}",
            "#{@path}/not-a-uuid"
          ] do
        assert_error_sent 404, fn -> get(conn, path) end
      end

      assert {:ok, _} = CharacterDrafts.fetch("someone-else", id, "tin_valley")
    end

    test "a draft of another adventure is a 404", %{conn: conn} do
      {:ok, id} = CharacterDrafts.create("tf-tester", CC.new("crossroads_ledger"))
      assert_error_sent 404, fn -> get(conn, "#{@path}/#{id}") end
    end

    test "a draft of the player's own loads", %{conn: conn} do
      {:ok, id} = CharacterDrafts.create("tf-tester", CC.new("tin_valley"))
      assert {:ok, _view, _html} = live(conn, "#{@path}/#{id}")
    end
  end

  test "an unknown adventure goes home with a flash", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/", flash: _}}} = live(conn, "/new/zz_none")
  end

  test "the page needs a signed-in team member" do
    conn = Phoenix.ConnTest.build_conn() |> Phoenix.ConnTest.get(@path)
    assert redirected_to(conn) =~ "/admin/login"
  end

  describe "the routes" do
    test "/new/:adventure is the new conversation; the old form is the dev route" do
      assert %{phoenix_live_view: {CreationLive, _, _, _}} =
               Phoenix.Router.route_info(TalesForgeWeb.Router, "GET", "/new/tin_valley", "")

      assert %{phoenix_live_view: {CreationLive, _, _, _}, path_params: %{"draft_id" => "d1"}} =
               Phoenix.Router.route_info(TalesForgeWeb.Router, "GET", "/new/tin_valley/d1", "")

      assert %{phoenix_live_view: {CreateCharacterLive, _, _, _}} =
               Phoenix.Router.route_info(
                 TalesForgeWeb.Router,
                 "GET",
                 "/dev/classic/new/tin_valley",
                 ""
               )
    end

    test "the old form's route is compiled only where config turns it on (dev and test)" do
      root = Path.expand("../..", __DIR__)

      configs =
        for file <- Path.wildcard(Path.join(root, "config/*.exs")),
            File.read!(file) =~ "classic_creation_routes",
            do: Path.basename(file)

      assert Enum.sort(configs) == ["dev.exs", "test.exs"]

      router = File.read!(Path.join(root, "lib/ex_tales_forge_web/router.ex"))

      assert router =~
               "if Application.compile_env(:ex_tales_forge, :classic_creation_routes, false) do"

      refute router =~ "creation_preview_routes"
    end
  end
end
