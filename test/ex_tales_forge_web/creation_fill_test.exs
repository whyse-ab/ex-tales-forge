defmodule TalesForgeWeb.CreationFillTest do
  @moduledoc """
  The fill on "Begin the tale" (`TalesForgeWeb.CreationLive.FillOnBegin`): the
  first click fills the blank text parts once and shows them as the GM's; the
  next click begins. A failed, slow or capped call keeps the defaults and the
  player's text, and the next click begins. A change made during the fill (the
  player's own, or another window's) drops it.
  """
  # The scripted GM and fill keep their replies in :persistent_term, so not async.
  use TalesForgeWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Creation.Parts
  alias TalesForge.Characters.Drafts
  alias TalesForge.CreationFillStub, as: FillStub
  alias TalesForge.CreationGmStub
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

  @line "Senn, a human man, a warrior, a miner."

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp talk(conn, path) do
    {:ok, view, _html} = live(conn, path)

    if has_element?(view, "#creation-prologue .ms-prologue-skip"),
      do: render_click(element(view, "#creation-prologue .ms-prologue-skip"))

    view
  end

  defp submit(view, text),
    do: view |> form("#creation-form", %{"line" => text}) |> render_submit()

  # A page whose tale can begin: a name, sex, people, calling and past. Look and
  # carry are blank. `gm` are the scripted GM replies after the first.
  defp ready(conn, gm \\ []) do
    CreationGmStub.install([CreationGmStub.fill() | gm])
    view = talk(conn, "/new/tin_valley")
    submit(view, @line)
    render_async(view)
    "/new/tin_valley/" <> id = assert_patch(view)
    {view, id}
  end

  defp begin_click(view), do: view |> element("#creation-begin") |> render_click()

  defp stored(id) do
    {:ok, draft} = Drafts.fetch("tf-tester", id, "tin_valley")
    draft
  end

  # The fill calls the test process has been told about since the last look.
  defp requests(count \\ 0) do
    receive do
      {:creation_fill_request, _request, _opts} -> requests(count + 1)
    after
      0 -> count
    end
  end

  defp note(view), do: view |> element("#creation-begin-note") |> render()

  defp fill_note(view) do
    state = :sys.get_state(view.pid)
    socket = Map.get(state, :socket, state)
    socket.assigns.fill_note
  end

  test "the first click fills the blanks as the GM's parts; the next click begins", %{conn: conn} do
    {view, id} = ready(conn)
    FillStub.install([FillStub.reply()])

    begin_click(view)
    render_async(view)

    assert_received {:creation_fill_request, request, opts}
    assert request.blanks == ~w(look carry)
    assert opts[:draft_id] == id

    refute_redirected(view)
    assert Repo.aggregate(GameSession, :count) == 0

    for key <- ~w(look carry) do
      assert %{set_by: :gm} = stored(id).parts[key]
    end

    assert Parts.value(stored(id).parts, "look") =~ "grey cloak"
    assert render(view) =~ "GM&#39;s suggestion"
    assert element(view, "#part-look") |> render() =~ "GM&#39;s suggestion"
    assert note(view) =~ "The GM filled in the look and how they carry themselves"
    refute has_element?(view, "#creation-begin[disabled]")

    begin_click(view)
    assert "/play/" <> _ = elem(await_play(view), 0)
    assert Repo.aggregate(GameSession, :count) == 1
    assert requests() == 0
  end

  test "Begin needs only the name, sex, people, calling and past; the fill writes bearing, look and story",
       %{conn: conn} do
    view = talk(conn, "/new/tin_valley")
    view |> element("#part-name-edit") |> render_click()
    view |> form("#part-name-form", %{"text" => "Senn"}) |> render_submit()

    for {key, id} <- [
          {"sex", "male"},
          {"people", "human"},
          {"class", "warrior"},
          {"origin", "miner"}
        ] do
      refute has_element?(view, "#creation-begin")
      view |> element("#part-#{key}-pick-#{id}") |> render_click()
    end

    "/new/tin_valley/" <> id = assert_patch(view)
    parts = stored(id).parts
    assert Parts.ready?(parts)
    assert Enum.all?(~w(carry look paragraph), &(Parts.value(parts, &1) == nil))
    refute has_element?(view, "#creation-needed")

    FillStub.install([FillStub.reply()])
    begin_click(view)
    render_async(view)

    assert_received {:creation_fill_request, request, _opts}
    assert Enum.sort(request.blanks) == ~w(carry look paragraph)
    refute_redirected(view)
  end

  test "without a sex the tale cannot begin, nothing is filled, and the fill never picks one",
       %{conn: conn} do
    CreationGmStub.install([CreationGmStub.fill()])
    view = talk(conn, "/new/tin_valley")
    submit(view, "Senn, a human warrior, a miner.")
    render_async(view)
    "/new/tin_valley/" <> id = assert_patch(view)
    FillStub.install([FillStub.reply(%{"sex" => "female"})])

    refute has_element?(view, "#creation-begin")
    assert has_element?(view, ~s(#creation-needed a[href="#part-sex"]), "a sex")

    render_click(view, "begin", %{})
    render_async(view)
    refute_received {:creation_fill_request, _request, _opts}
    refute_redirected(view)
    assert Repo.aggregate(GameSession, :count) == 0
    refute Map.has_key?(stored(id).parts, "sex")

    view |> element("#part-sex-pick-male") |> render_click()
    begin_click(view)
    render_async(view)

    assert_received {:creation_fill_request, request, _opts}
    assert request.blanks == ~w(look carry)
    assert %{set_by: :player, value: "male"} = stored(id).parts["sex"]
  end

  test "while it runs the button is busy and disabled, and a second click starts no second fill",
       %{conn: conn} do
    {view, _id} = ready(conn)
    FillStub.install([{:hold, FillStub.reply()}])

    begin_click(view)
    assert_receive {:creation_fill_held, pid}
    assert requests() == 1

    assert has_element?(
             view,
             "#creation-begin[disabled][aria-busy=true]",
             "Writing the rest"
           )

    assert note(view) =~ "The GM is writing the rest…"

    # A click that gets through anyway (a stale button, a second tab of events) is ignored.
    render_click(view, "begin", %{})
    refute_receive {:creation_fill_request, _, _}, 50
    refute_redirected(view)
    assert requests() == 0

    send(pid, :release)
    render_async(view)
    assert has_element?(view, "#creation-begin[aria-busy=false]")
    refute has_element?(view, "#creation-begin[disabled]")
    assert requests() == 0
  end

  test "the fill never writes a part the player set, and never asks for it", %{conn: conn} do
    {view, id} = ready(conn)
    view |> element("#part-look-edit") |> render_click()
    view |> form("#part-look-form", %{"text" => "A scar over the left brow."}) |> render_submit()
    FillStub.install([FillStub.reply(%{"appearance" => "Smooth-faced and neat."})])

    begin_click(view)
    render_async(view)

    assert_received {:creation_fill_request, request, _opts}
    assert request.blanks == ~w(carry)

    parts = stored(id).parts
    assert %{set_by: :player, value: "A scar over the left brow."} = parts["look"]
    assert %{set_by: :gm} = parts["carry"]
  end

  test "a filled part is cleared or replaced like any GM line, and is not written again", %{
    conn: conn
  } do
    {view, id} = ready(conn)
    FillStub.install([FillStub.reply()])
    begin_click(view)
    render_async(view)
    gm_look = Parts.value(stored(id).parts, "look")

    view |> element("#part-look-edit") |> render_click()
    view |> form("#part-look-form", %{"text" => "Bald, and proud of it."}) |> render_submit()
    assert %{set_by: :player} = stored(id).parts["look"]
    assert gm_look in stored(id).declined["look"]

    view |> element("#part-carry-edit") |> render_click()
    view |> form("#part-carry-form", %{"text" => ""}) |> render_submit()
    refute Map.has_key?(stored(id).parts, "carry")
    assert stored(id).declined["carry"] != []

    # The fill is shown once: Begin now begins, with the carry blank.
    begin_click(view)
    assert "/play/" <> _ = elem(await_play(view), 0)
    assert requests() == 1
  end

  describe "a call that fails keeps the defaults and the player's text, and Begin goes ahead" do
    test "an error is logged by status and error_type only", %{conn: conn} do
      {view, id} = ready(conn)
      before = stored(id)
      FillStub.install([{:error, {:api_error, 503, "SECRET BODY with the player's words"}}])

      log =
        capture_log(fn ->
          begin_click(view)
          render_async(view)
        end)

      assert log =~ "creation fill status=error error_type=server_error http_status=503"
      refute log =~ "SECRET BODY"
      refute log =~ "player's words"

      assert note(view) =~ "could not fill in the blanks, so the page shows the defaults"
      assert %{stored(id) | filled_at: nil} == before
      assert stored(id).filled_at
      refute_redirected(view)

      begin_click(view)
      assert "/play/" <> _ = elem(await_play(view), 0)
      assert requests() == 1
    end

    test "a call that takes too long is stopped", %{conn: conn} do
      {view, id} = ready(conn)
      before = stored(id)
      Application.put_env(:ex_tales_forge, :creation_fill_timeout_ms, 50)
      FillStub.install([{:hold, FillStub.reply()}])

      log =
        capture_log(fn ->
          begin_click(view)
          render_async(view)
        end)

      assert log =~ "creation fill status=error error_type=timeout"
      assert note(view) =~ "could not fill in the blanks"
      assert %{stored(id) | filled_at: nil} == before
      assert stored(id).filled_at

      begin_click(view)
      assert "/play/" <> _ = elem(await_play(view), 0)
    end

    test "a spend cap is the same", %{conn: conn} do
      {view, id} = ready(conn)
      before = stored(id)
      FillStub.install([{:error, {:spend_cap, :draft}}])

      log =
        capture_log(fn ->
          begin_click(view)
          render_async(view)
        end)

      assert log =~ "creation fill status=error error_type=spend_cap http_status=none"
      assert note(view) =~ "could not fill in the blanks"
      assert %{stored(id) | filled_at: nil} == before
      assert stored(id).filled_at

      begin_click(view)
      assert "/play/" <> _ = elem(await_play(view), 0)
    end

    test "a reply with nothing usable begins at once", %{conn: conn} do
      {view, _id} = ready(conn)
      FillStub.install([%{"sex" => "female", "appearance" => "  ", "extra" => "x"}])

      begin_click(view)

      assert "/play/" <> _ = elem(await_play(view), 0)
    end
  end

  describe "a change during the fill drops it and writes nothing" do
    test "the player types a line", %{conn: conn} do
      {view, id} = ready(conn, [CreationGmStub.say("A grey cloak, then.")])
      FillStub.install([{:hold, FillStub.reply()}, FillStub.reply()])

      begin_click(view)
      assert_receive {:creation_fill_held, pid}

      submit(view, "I wear a grey cloak.")
      send(pid, :release)
      render_async(view)

      html = render(view)
      assert html =~ "nothing was added"
      assert html =~ "I wear a grey cloak."
      row = stored(id)
      refute Map.has_key?(row.parts, "look")
      refute Map.has_key?(row.parts, "carry")
      assert {:player, "I wear a grey cloak."} in row.conversation.turns
      refute has_element?(view, "#creation-begin[disabled]")
      refute_redirected(view)
      assert fill_note(view) == nil

      # Nothing was shown, so the next click fills again, and the one after begins.
      begin_click(view)
      render_async(view)
      assert %{set_by: :gm} = stored(id).parts["look"]
      begin_click(view)
      assert "/play/" <> _ = elem(await_play(view), 0)
    end

    test "the player changes a part", %{conn: conn} do
      {view, id} = ready(conn)
      FillStub.install([{:hold, FillStub.reply()}])

      begin_click(view)
      assert_receive {:creation_fill_held, pid}
      view |> element("#part-name-edit") |> render_click()
      view |> form("#part-name-form", %{"text" => "Brin"}) |> render_submit()
      send(pid, :release)
      render_async(view)

      assert render(view) =~ "nothing was added"
      row = stored(id)
      assert Parts.value(row.parts, "name") == "Brin"
      refute Map.has_key?(row.parts, "look")
    end

    test "another window saves", %{conn: conn} do
      {view, id} = ready(conn)
      FillStub.install([{:hold, FillStub.reply()}])

      begin_click(view)
      assert_receive {:creation_fill_held, pid}

      other = talk(conn, "/new/tin_valley/#{id}")
      other |> element("#part-name-edit") |> render_click()
      other |> form("#part-name-form", %{"text" => "Brin"}) |> render_submit()

      send(pid, :release)
      render_async(view)

      html = render(view)
      assert html =~ "nothing was added"
      assert html =~ "Brin"
      refute Map.has_key?(stored(id).parts, "look")
      refute_redirected(view)
    end
  end

  test "a part the player cleared, or declined, is not refilled on Begin", %{conn: conn} do
    {view, id} = ready(conn)
    view |> element("#part-look-edit") |> render_click()
    view |> form("#part-look-form", %{"text" => "A scar over the left brow."}) |> render_submit()
    view |> element("#part-look-edit") |> render_click()
    view |> form("#part-look-form", %{"text" => ""}) |> render_submit()
    refute Map.has_key?(stored(id).parts, "look")
    assert "look" in stored(id).cleared

    FillStub.install([FillStub.reply()])
    begin_click(view)
    render_async(view)

    assert_received {:creation_fill_request, request, _opts}
    refute "look" in request.blanks
    refute Map.has_key?(stored(id).parts, "look")
    assert %{set_by: :gm} = stored(id).parts["carry"]
  end

  test "a reload does not fill again: filled_at keeps the shown-once state", %{conn: conn} do
    {view, id} = ready(conn)
    FillStub.install([FillStub.reply()])
    begin_click(view)
    render_async(view)
    assert stored(id).filled_at
    assert requests() == 1

    view = talk(conn, "/new/tin_valley/" <> id)
    begin_click(view)
    assert "/play/" <> _ = elem(await_play(view), 0)
    assert requests() == 0
  end

  test "a reload after a failed fill does not fill again", %{conn: conn} do
    {view, id} = ready(conn)
    FillStub.install([{:error, {:api_error, 503, "x"}}])

    capture_log(fn ->
      begin_click(view)
      render_async(view)
    end)

    assert stored(id).filled_at
    assert requests() == 1

    view = talk(conn, "/new/tin_valley/" <> id)
    begin_click(view)
    assert "/play/" <> _ = elem(await_play(view), 0)
    assert requests() == 0
  end

  test "a blank save while the GM is thinking is not refilled on Begin", %{conn: conn} do
    {view, id} = ready(conn, [{:hold, CreationGmStub.say("A grey cloak, then.")}])
    view |> element("#part-look-edit") |> render_click()
    view |> form("#part-look-form", %{"text" => "A scar over the left brow."}) |> render_submit()

    submit(view, "I wear a cloak.")
    assert_receive {:creation_gm_held, gm}

    view |> element("#part-look-edit") |> render_click()
    view |> form("#part-look-form", %{"text" => ""}) |> render_submit()
    assert "look" in stored(id).cleared
    refute Map.has_key?(stored(id).parts, "look")

    send(gm, :release)
    render_async(view)

    assert "look" in stored(id).cleared
    refute Map.has_key?(stored(id).parts, "look")

    FillStub.install([FillStub.reply()])
    begin_click(view)
    render_async(view)

    assert_received {:creation_fill_request, request, _opts}
    refute "look" in request.blanks
    refute Map.has_key?(stored(id).parts, "look")
  end

  test "a late GM line after a fill keeps filled_at, so a reload does not fill again", %{
    conn: conn
  } do
    {view, id} = ready(conn, [CreationGmStub.say("A grey cloak, then.")])
    FillStub.install([FillStub.reply()])
    begin_click(view)
    render_async(view)
    at = stored(id).filled_at
    assert at
    assert requests() == 1

    submit(view, "I wear a cloak.")
    render_async(view)
    assert stored(id).filled_at == at

    view = talk(conn, "/new/tin_valley/" <> id)
    begin_click(view)
    assert "/play/" <> _ = elem(await_play(view), 0)
    assert requests() == 0
  end
end
