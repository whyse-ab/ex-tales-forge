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

  alias TalesForge.CharacterCreation.Parts
  alias TalesForge.CharacterDrafts
  alias TalesForge.CreationGmStub
  alias TalesForge.RivalWriter

  setup %{conn: conn} do
    on_exit(fn -> RivalWriter.stop(:test) end)
    {:ok, conn: log_in_admin(conn)}
  end

  defp talk(conn, path) do
    {:ok, view, _html} = live(conn, path)

    if has_element?(view, "#creation-prologue button"),
      do: render_click(element(view, "#creation-prologue button"))

    view
  end

  defp submit(view, text),
    do: view |> form("#creation-form", %{"line" => text}) |> render_submit()

  defp stored(id) do
    {:ok, draft} = CharacterDrafts.fetch("tf-tester", id, "tin_valley")
    draft
  end

  defp lines(id), do: for({:player, line} <- stored(id).conversation.turns, do: line)

  # An old page that is behind: another window renamed the character after it loaded.
  defp behind(conn) do
    CreationGmStub.install([CreationGmStub.say("First."), CreationGmStub.say("Second.")])
    old = talk(conn, "/new/tin_valley")
    submit(old, "A miner.")
    render_async(old)
    "/new/tin_valley/" <> id = assert_patch(old)

    new = talk(conn, "/new/tin_valley/#{id}")
    new |> element("#part-name-change") |> render_click()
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
    assert html =~ "Not saved: this draft changed in another window"
    assert html =~ "Your words are back in the box."
    refute html =~ "This draft changed in another window"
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

    old |> element("#part-name-change") |> render_click()
    old |> form("#part-name-form", %{"text" => "Tam"}) |> render_submit()
    html = render(old)
    RivalWriter.stop(:test)

    assert Parts.value(stored(id).parts, "name") == "Brin"
    assert html =~ "Not saved: this draft changed in another window"
    assert html =~ "Your words are back in the form."
    assert has_element?(old, ~s(#part-name-form input[name="text"][value="Tam"]))

    # Saving it again, with the rival gone, lands.
    old |> form("#part-name-form", %{"text" => "Tam"}) |> render_submit()
    assert Parts.value(stored(id).parts, "name") == "Tam"
    refute has_element?(old, "#part-name-form")
  end
end
