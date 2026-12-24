defmodule TalesForgeWeb.CreationUnsavedTest do
  @moduledoc """
  A change the player makes on a creation page that is behind a newer row is
  made again on that row, written with its stamp, and tried once more when
  that save is stale too (`TalesForgeWeb.CreationLive.Save`). When it still
  cannot be saved, the player's words go back where they were typed and the
  page says plainly that nothing was saved, never a generic flash over an
  empty box. A second window that keeps saving is `TalesForge.RivalWriter`.
  """
  # The scripted GM keeps its replies in :persistent_term, so not async.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Creation.Parts
  alias TalesForge.Characters.Drafts
  alias TalesForge.CreationGmStub
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.RivalWriter

  setup %{conn: conn} do
    on_exit(fn -> RivalWriter.stop(:test) end)
    {:ok, conn: log_in_admin(conn)}
  end

  defp talk(conn, path) do
    {:ok, view, _html} = live(conn, path)

    if has_element?(view, "#creation-prologue .ms-prologue-skip"),
      do: render_click(element(view, "#creation-prologue .ms-prologue-skip"))

    view
  end

  defp submit(view, text),
    do: view |> form("#creation-form", %{"line" => text}) |> render_submit()

  defp stored(id) do
    {:ok, draft} = Drafts.fetch("tf-tester", id, "tin_valley")
    draft
  end

  defp lines(id), do: for({:player, line} <- stored(id).conversation.turns, do: line)

  # An old page that is behind: another window renamed the character after it loaded.
  defp behind(conn, replies \\ [CreationGmStub.say("First.")], line \\ "A miner.") do
    CreationGmStub.install(replies ++ [CreationGmStub.say("Second.")])
    old = talk(conn, "/new/tin_valley")
    submit(old, line)
    render_async(old)
    "/new/tin_valley/" <> id = assert_patch(old)

    new = talk(conn, "/new/tin_valley/#{id}")
    new |> element("#part-name-edit") |> render_click()
    new |> form("#part-name-form", %{"text" => "Brin"}) |> render_submit()
    {old, id}
  end

  test "a second stale save after the redo is retried once with the latest stamp", %{conn: conn} do
    {old, id} = behind(conn)
    bumps = RivalWriter.start(:test, limit: 1)

    submit(old, "From the old page.")
    render_async(old)
    RivalWriter.stop(:test)

    assert RivalWriter.bumps(bumps) == 1
    assert "From the old page." in lines(id)
    assert Parts.value(stored(id).parts, "name") == "Brin"
    refute render(old) =~ "Not saved"
  end

  test "a line that still cannot be saved stays in the box with a plain 'not saved'", %{
    conn: conn
  } do
    {old, id} = behind(conn)
    RivalWriter.start(:test)

    submit(old, "From the old page.")
    html = render(old)
    RivalWriter.stop(:test)

    refute "From the old page." in lines(id)
    assert html =~ "Not saved: this character sheet changed in another tab"
    assert html =~ "Your words are back in the box."
    refute html =~ "This character sheet changed in another tab"
    assert has_element?(old, ~s(#creation-line[value="From the old page."]))
    refute has_element?(old, "#creation-thinking")

    # The page shows the row as it is, and sending again works once the rival is gone.
    CreationGmStub.install([CreationGmStub.say("Heard.")])
    submit(old, "From the old page.")
    render_async(old)
    assert "From the old page." in lines(id)
    assert has_element?(old, ~s(#creation-line[value=""]))
  end

  test "a part edit that cannot be saved is back in its form", %{conn: conn} do
    {old, id} = behind(conn)
    RivalWriter.start(:test)

    old |> element("#part-name-edit") |> render_click()
    old |> form("#part-name-form", %{"text" => "Tam"}) |> render_submit()
    html = render(old)
    RivalWriter.stop(:test)

    assert Parts.value(stored(id).parts, "name") == "Brin"
    assert html =~ "Not saved: this character sheet changed in another tab"
    assert html =~ "Your words are back in the form."
    assert has_element?(old, ~s(#part-name-form input[name="text"][value="Tam"]))

    # Saving it again, with the rival gone, lands.
    old |> form("#part-name-form", %{"text" => "Tam"}) |> render_submit()
    assert Parts.value(stored(id).parts, "name") == "Tam"
    refute has_element?(old, "#part-name-form")
  end

  test "a tweak that cannot be saved asks for it again; the row keeps its tweaks", %{conn: conn} do
    {old, id} = behind(conn, [CreationGmStub.fill()], "Senn, a human man, a warrior, a miner.")
    before = stored(id).adjustments
    RivalWriter.start(:test)

    old |> element("#sheet-stat-CHA .ms-scale-nudge-down") |> render_click()
    old |> element("#sheet-stat-STR .ms-scale-nudge-up") |> render_click()
    html = render(old)
    RivalWriter.stop(:test)

    assert html =~
             "Not saved: this character sheet changed in another tab, so the page shows the latest. " <>
               "Please make that change again."

    assert stored(id).adjustments == before
    assert Parts.value(stored(id).parts, "name") == "Brin"
    assert has_element?(old, "#part-name-value", "Brin")
  end

  @tag :capture_log
  test "Begin on a row another window keeps saving makes no session; once it stops, it begins",
       %{conn: conn} do
    CreationGmStub.install([CreationGmStub.fill()])
    view = talk(conn, "/new/tin_valley")
    submit(view, "Senn, a human man, a warrior, a miner.")
    render_async(view)
    "/new/tin_valley/" <> id = assert_patch(view)

    bumps = RivalWriter.start(:test)
    # Another window reads the row (and the rival saves it after every read).
    {:ok, _draft} = Drafts.fetch("tf-tester", id, "tin_valley")

    # Begin asks the (stub) fill first, in a task: wait for it before the next click.
    for _ <- 1..2 do
      view |> element("#creation-begin") |> render_click()
      render_async(view)
      refute_redirected(view)
    end

    RivalWriter.stop(:test)
    assert RivalWriter.bumps(bumps) >= 3
    assert Repo.aggregate(GameSession, :count) == 0
    assert {:ok, _row} = Drafts.fetch("tf-tester", id, "tin_valley")
    assert render(view) =~ ~r/begun yet|the page shows the latest/

    # The page last read the row before the rival's final save; that Begin
    # shows the row, and the next one begins.
    view |> element("#creation-begin") |> render_click()
    render_async(view)
    refute_redirected(view)
    view |> element("#creation-begin") |> render_click()
    assert "/play/" <> _ = elem(await_play(view), 0)
    assert Repo.aggregate(GameSession, :count) == 1
    assert Drafts.fetch("tf-tester", id, "tin_valley") == :error
  end
end
