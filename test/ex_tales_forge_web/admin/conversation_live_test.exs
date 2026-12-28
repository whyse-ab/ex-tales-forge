defmodule TalesForgeWeb.AdminLive.ConversationLiveTest do
  # async: false - the background run and the LLM stub share state
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query
  import TalesForge.PlaytestHelpers

  alias TalesForge.AdventureIds
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Ops.Conversations
  alias TalesForge.Ops.Conversations.Conversation
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @full_sha "abcdef1234567890abcdef1234567890abcdef12"
  @short_sha "abcdef1"
  @commit_href "https://github.com/whyse-ab/ex-tales-forge/commit/" <> @full_sha

  setup %{conn: conn} do
    on_exit(fn ->
      for pid <- Task.Supervisor.children(TalesForge.Ops.Conversations.Supervisor),
          do: Task.Supervisor.terminate_child(TalesForge.Ops.Conversations.Supervisor, pid)

      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
      Application.delete_env(:ex_tales_forge, :ai_spend_caps)
    end)

    saved_sha = System.get_env("GIT_SHA")

    on_exit(fn ->
      if saved_sha,
        do: System.put_env("GIT_SHA", saved_sha),
        else: System.delete_env("GIT_SHA")
    end)

    [a, b | _] = AdventureIds.character_ids()
    {:ok, conn: log_in_admin(conn), a: a, b: b}
  end

  defp line(text, ends? \\ false),
    do: {:raw, Jason.encode!(%{"narrative" => text, "ends_talk" => ends?})}

  defp start(conn, a, b, goals \\ %{}) do
    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations")

    params =
      Map.merge(
        %{"adventure_id" => AdventureIds.adventure_id(), "character_a" => a, "character_b" => b},
        goals
      )

    view |> form("#conversation-form") |> render_change(%{"conversation" => params})
    result = view |> form("#conversation-form") |> render_submit(%{"conversation" => params})
    {view, result}
  end

  defp started_id({:error, {:live_redirect, %{to: to}}}) do
    "/admin/play/conversations/" <> id = to
    id
  end

  defp await_done(id) do
    wait_until(fn -> Conversations.get(id).status != "running" end)
    wait_until(fn -> Task.Supervisor.children(TalesForge.Ops.Conversations.Supervisor) == [] end)
    Conversations.get(id)
  end

  defp conversations, do: Repo.all(Conversation)

  defp rows(html) do
    html |> LazyHTML.from_document() |> LazyHTML.query("tbody tr") |> LazyHTML.attribute("id")
  end

  test "1. the admin opens the Conversations page, linked under Play and test, newest first", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, _user -> line("Hello.") end)
    {_, result} = start(conn, a, b)
    first = started_id(result) |> await_done()
    {_, result} = start(conn, b, a)
    second = started_id(result) |> await_done()

    Repo.update_all(from(c in Conversation, where: c.id == ^first.id),
      set: [inserted_at: ~U[2026-12-01 10:00:00Z]]
    )

    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations")
    assert has_element?(view, ~s(a[href="/admin/play/conversations"]), "Conversations")

    ids =
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#conversations tbody tr")
      |> LazyHTML.attribute("id")

    assert ids == ["conversation-#{second.id}", "conversation-#{first.id}"]
  end

  test "2. a run starts in the background and the page shows the lines in turn", %{
    conn: conn,
    a: a,
    b: b
  } do
    parent = self()

    stub_llm(fn _kind, _user ->
      send(parent, {:call, self()})

      receive do
        :go -> line("A line.")
      end
    end)

    {_, result} = start(conn, a, b)
    id = started_id(result)
    assert_receive {:call, task}, 5_000

    {:ok, view, html} = live(conn, ~p"/admin/play/conversations/#{id}")
    assert html =~ "running"

    # Release each call, then wait for the next one.
    for _ <- 1..11 do
      send(task, :go)
      assert_receive {:call, ^task}, 5_000
    end

    send(task, :go)
    conversation = await_done(id)
    assert length(conversation.lines) == 12

    html = render(view)
    sides = Enum.map(conversation.lines, & &1["side"])
    assert sides == List.flatten(List.duplicate(["a", "b"], 6))
    assert Enum.count(sides, &(&1 == "a")) <= 6
    assert has_element?(view, "#conversation-lines li", "A line.")
    assert html =~ "line limit"
  end

  test "3. the stored conversation holds scenario, setups, prompts, lines and cost", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, _user -> line("Well met.") end)
    {_, result} = start(conn, a, b)
    c = started_id(result) |> await_done()

    assert c.scenario["id"] == "meet_and_talk"
    assert c.setups["a"]["id"] == a
    assert c.setups["b"]["id"] == b
    assert c.setups["a"]["data"]["id"] == a
    assert length(c.prompts) == length(c.lines)
    assert Enum.all?(c.lines, &(&1["speaker"] in [a, b] and &1["text"] == "Well met."))

    sum =
      AICall
      |> where([x], fragment("?->>'conversation_id'", x.meta) == ^c.id)
      |> Repo.aggregate(:sum, :cost_micro_usd)

    assert sum > 0
    assert c.cost_micro_usd == sum

    {:ok, view, html} = live(conn, ~p"/admin/play/conversations/#{c.id}")
    assert has_element?(view, "#setup-a")
    assert has_element?(view, "#setup-b")
    assert has_element?(view, "#prompt-1")
    assert html =~ "Well met."
  end

  test "4. each prompt has its own setup, its goal and the lines so far; an edited goal is used",
       %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, _user -> line("Spoken words.") end)
    goal = "Find out who took the cart"
    {_, result} = start(conn, a, b, %{"goal_a" => goal})
    c = started_id(result) |> await_done()

    assert c.setups["a"]["goal"] == goal
    default_b = AdventureIds.character(b)["concerns"] |> hd() |> Map.get("text")
    assert c.setups["b"]["goal"] == default_b

    [first, second | _] = c.prompts
    text_a = prompt_text(first)
    text_b = prompt_text(second)

    assert first["speaker"] == a
    assert text_a =~ goal
    assert text_a =~ c.setups["a"]["name"]
    assert text_b =~ default_b
    assert text_b =~ "Spoken words."
    assert hd(first["messages"])["content"] =~ "You play one person of the world"
  end

  defp prompt_text(prompt), do: Enum.map_join(prompt["messages"], "\n", & &1["content"])

  test "5. a character that ends the talk stops the run early", %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, user ->
      if user =~ "Your turn:" and user =~ "Spoken once.",
        do: line("Goodbye.", true),
        else: line("Spoken once.")
    end)

    {_, result} = start(conn, a, b)
    c = started_id(result) |> await_done()

    assert c.status == "finished"
    assert c.stop_reason == "talk_ended"
    assert length(c.lines) == 2

    {:ok, _view, html} = live(conn, ~p"/admin/play/conversations/#{c.id}")
    assert html =~ "A character ended the talk."
  end

  test "6. without an end, the run stops at 6 lines per character", %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, _user -> line("Go on.") end)
    {_, result} = start(conn, a, b)
    c = started_id(result) |> await_done()

    assert c.stop_reason == "line_limit"
    assert Enum.count(c.lines, &(&1["side"] == "a")) == 6
    assert Enum.count(c.lines, &(&1["side"] == "b")) == 6

    {:ok, _view, html} = live(conn, ~p"/admin/play/conversations/#{c.id}")
    assert html =~ "The line limit was reached."
  end

  test "7. a failed call marks the conversation failed and keeps the lines before it", %{
    conn: conn,
    a: a,
    b: b
  } do
    {:ok, counter} = Agent.start_link(fn -> 0 end)

    stub_llm(fn _kind, _user ->
      n = Agent.get_and_update(counter, &{&1, &1 + 1})
      if n < 3, do: line("Before the failure."), else: {:transport_error, :timeout}
    end)

    {_, result} = start(conn, a, b)
    c = started_id(result) |> await_done()

    assert c.status == "failed"
    assert c.stop_reason == "error"
    assert length(c.lines) == 3

    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/#{c.id}")
    assert has_element?(view, "#status", "failed")
    assert view |> element("#conversation-lines") |> render() =~ "Before the failure."
  end

  test "8. a conversation creates no game and its calls are bot calls with no game", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, _user -> line("Hello.") end)
    games_before = Repo.aggregate(GameSession, :count)
    {:ok, sessions, sessions_html} = live(conn, ~p"/admin/play/sessions")

    {_, result} = start(conn, a, b)
    c = started_id(result) |> await_done()

    assert Repo.aggregate(GameSession, :count) == games_before
    {:ok, _sessions, after_html} = live(conn, ~p"/admin/play/sessions")
    _ = sessions
    assert rows(after_html) == rows(sessions_html)

    calls = Repo.all(from(x in AICall, where: fragment("?->>'conversation_id'", x.meta) == ^c.id))
    assert calls != []
    assert Enum.all?(calls, &(&1.purpose == "conversation" and is_nil(&1.game_session_id)))
    assert "conversation" in TalesForge.AI.Calls.bot_purposes()
    assert TalesForge.AI.Calls.bucket("conversation") == "conversation"
  end

  test "9. the same character twice, or no character, is refused and stores nothing", %{
    conn: conn,
    a: a
  } do
    stub_llm(fn _kind, _user -> line("Hello.") end)

    {view, html} = start(conn, a, a)
    assert html =~ "Pick two different characters."
    assert conversations() == []

    html =
      view
      |> form("#conversation-form")
      |> render_submit(%{
        "conversation" => %{
          "adventure_id" => AdventureIds.adventure_id(),
          "character_a" => a,
          "character_b" => ""
        }
      })

    assert html =~ "Pick two characters of the adventure."
    assert conversations() == []
  end

  test "10. a visitor who is not signed in to admin cannot open the pages", %{a: a, b: b} do
    stub_llm(fn _kind, _user -> line("Hello.") end)

    {:ok, conversation} =
      Conversations.start(%{
        "adventure_id" => AdventureIds.adventure_id(),
        "character_a" => a,
        "character_b" => b
      })

    conn = build_conn()

    assert {:error, {:redirect, %{to: "/admin/login" <> _}}} =
             live(conn, ~p"/admin/play/conversations")

    assert {:error, {:redirect, %{to: "/admin/login" <> _}}} =
             live(conn, ~p"/admin/play/conversations/#{conversation.id}")
  end

  # Issue 1332: strangers learn names only by introduction.
  defp player, do: AdventureIds.player_id()

  defp stranger_id do
    known = AdventureIds.adventure().known_at_start
    Enum.find(AdventureIds.character_ids(), &(&1 not in known and &1 != player()))
  end

  defp known_id, do: hd(AdventureIds.adventure().known_at_start)

  defp character(id) do
    Enum.find(
      TalesForge.Ops.Conversations.Adventures.characters(AdventureIds.adventure_id()),
      &(&1.id == id)
    )
  end

  defp character_name(id), do: character(id).name

  defp name_parts(id), do: id |> character_name() |> String.split()

  defp role_of(id) do
    Enum.find(
      TalesForge.Ops.Conversations.Adventures.characters(AdventureIds.adventure_id()),
      &(&1.id == id)
    ).data["role"]
  end

  defp section(text, from, to) do
    [_, rest] = String.split(text, from, parts: 2)
    rest |> String.split(to, parts: 2) |> hd()
  end

  defp seen_section(text),
    do: section(text, "The other character, as you see them:", "The place:")

  defp so_far_section(text), do: section(text, "The conversation so far:", "Your turn:")

  defp turn_section(text), do: section(text, "Your turn:", "You may end the talk.")

  defp prompts_of(c, side), do: Enum.filter(c.prompts, &(&1["side"] == side))

  defp side_of(c, id), do: if(c.setups["a"]["id"] == id, do: "a", else: "b")

  defp refute_revealed(prompt, other_id) do
    text = prompt_text(prompt)

    for part <- [seen_section(text), so_far_section(text), turn_section(text)],
        word <- name_parts(other_id) do
      refute part =~ ~r/(?<!\w)#{Regex.escape(word)}(?!\w)/iu
    end

    role = role_of(other_id)
    if is_binary(role) and role != "", do: refute(seen_section(text) =~ role)
  end

  test "11. two strangers: the first prompts do not reveal the other name or role", %{
    conn: conn
  } do
    stub_llm(fn _kind, _user -> line("Good evening. What can I get you?") end)
    {_, result} = start(conn, player(), stranger_id())
    c = started_id(result) |> await_done()

    for side <- ["a", "b"] do
      first = hd(prompts_of(c, side))
      other = other_side(side)
      refute_revealed(first, c.setups[other]["id"])
      assert prompt_text(first) =~ c.setups[side]["name"]
    end
  end

  defp other_side("a"), do: "b"
  defp other_side("b"), do: "a"

  test "12. introduction: quoted speech with the own first name teaches the listener", %{
    conn: conn
  } do
    stranger = stranger_id()
    stranger_side_name = hd(String.split(character_name(stranger)))

    stub_llm(fn _kind, user ->
      if user =~ "(nothing yet: you speak first)",
        do: line("Good evening. What can I get you?"),
        else: line("Welcome. \"Call me #{stranger_side_name}.\"")
    end)

    {_, result} = start(conn, player(), stranger)
    c = started_id(result) |> await_done()

    p_side = side_of(c, player())
    s_side = other_side(p_side)

    # The stranger speaks second, so the player's second prompt comes after the introduction.
    next = Enum.at(prompts_of(c, p_side), 1)
    text = prompt_text(next)
    assert seen_section(text) =~ character_name(stranger)
    assert so_far_section(text) =~ "#{character_name(stranger)}:"
    assert turn_section(text) =~ "Say your next line to #{character_name(stranger)}"

    for prompt <- prompts_of(c, s_side) do
      refute_revealed(prompt, player())
    end
  end

  test "13. narration outside quotes is not an introduction and hides the name", %{conn: conn} do
    stranger = stranger_id()
    first_name = hd(String.split(character_name(stranger)))

    stub_llm(fn _kind, user ->
      if user =~ "(nothing yet: you speak first)",
        do: line("Good evening."),
        else: line("#{first_name} looks up from the bar. \"Good evening.\"")
    end)

    {_, result} = start(conn, player(), stranger)
    c = started_id(result) |> await_done()

    p_side = side_of(c, player())
    next = Enum.at(prompts_of(c, p_side), 1)
    refute_revealed(next, stranger)
    assert so_far_section(prompt_text(next)) =~ "looks up from the bar"

    # Stored lines keep the real text.
    assert Enum.any?(c.lines, &(&1["text"] =~ "#{first_name} looks up from the bar."))
  end

  test "14. known characters: both first prompts contain the other name", %{conn: conn} do
    stub_llm(fn _kind, _user -> line("Good evening.") end)
    {_, result} = start(conn, player(), known_id())
    c = started_id(result) |> await_done()

    for side <- ["a", "b"] do
      first = hd(prompts_of(c, side))
      assert seen_section(prompt_text(first)) =~ c.setups[other_side(side)]["name"]
    end
  end

  test "16. the admin conversation page shows the real names", %{conn: conn} do
    stub_llm(fn _kind, _user -> line("Good evening.") end)
    {_, result} = start(conn, player(), stranger_id())
    c = started_id(result) |> await_done()

    {:ok, view, html} = live(conn, ~p"/admin/play/conversations/#{c.id}")
    assert html =~ c.setups["a"]["name"]
    assert html =~ c.setups["b"]["name"]

    lines_html = view |> element("#conversation-lines") |> render()
    for l <- c.lines, do: assert(lines_html =~ l["name"])
  end

  defp with_git_sha(value) do
    if value, do: System.put_env("GIT_SHA", value), else: System.delete_env("GIT_SHA")
  end

  test "commit 1. a single conversation stores the known commit and links its short form", %{
    conn: conn,
    a: a,
    b: b
  } do
    with_git_sha(@full_sha)
    stub_llm(fn _kind, _user -> line("Good evening.") end)

    {_, result} = start(conn, a, b)
    c = started_id(result) |> await_done()
    assert c.git_sha == @full_sha

    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/#{c.id}")
    assert has_element?(view, "#conversation-status", "Commit")
    assert has_element?(view, ~s(#commit-link[href="#{@commit_href}"]), @short_sha)
  end

  test "commit 2. a single conversation with an unknown commit stores nil and shows unknown", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, _user -> line("Good evening.") end)

    for value <- [nil, "unknown"] do
      with_git_sha(value)
      {_, result} = start(conn, a, b)
      c = started_id(result) |> await_done()
      assert is_nil(c.git_sha)

      {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/#{c.id}")
      assert has_element?(view, "#commit", "unknown")
      refute has_element?(view, "#commit-link")
      refute has_element?(view, ~s(#commit a[href*="/commit/"]))
    end
  end

  test "commit 4. an older conversation with no commit shows unknown", %{conn: conn, a: a, b: b} do
    with_git_sha(@full_sha)

    older =
      %Conversation{}
      |> Conversation.changeset(%{
        adventure_id: AdventureIds.adventure_id(),
        scenario: %{"text" => "An older talk."},
        setups: %{
          "a" => %{"id" => a, "name" => "A", "goal" => "Talk"},
          "b" => %{"id" => b, "name" => "B", "goal" => "Talk"}
        },
        status: "finished"
      })
      |> Repo.insert!()

    assert is_nil(older.git_sha)

    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/#{older.id}")
    assert has_element?(view, "#commit", "unknown")
    refute has_element?(view, "#commit-link")
    commit_html = view |> element("#commit") |> render()
    refute commit_html =~ @short_sha
    refute commit_html =~ @full_sha
  end
end
