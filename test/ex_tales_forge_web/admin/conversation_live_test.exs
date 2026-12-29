defmodule TalesForgeWeb.AdminLive.ConversationLiveTest do
  # async: false - the background run and the LLM stub share state
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query
  import TalesForge.PlaytestHelpers

  alias TalesForge.AdventureIds
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.CharacterTalk.Capture
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Turn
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
    assert has_element?(view, "#conversation-status", "Code version")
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

  # Issue 1339: conversations share the character sheet and know who is a stranger.
  @stranger_line "The other character is a stranger. Follow your own rules about what you tell strangers."
  @introduced_line "You now know the other character's name, but you only just met. Learning a name does not make them trusted."
  @known_line "You know the other character."
  @consistent_line "Stay consistent with your own facts and use your listed prices"

  defp characters,
    do: TalesForge.Ops.Conversations.Adventures.characters(AdventureIds.adventure_id())

  defp data(id), do: Enum.find(characters(), &(&1.id == id)).data

  defp find_character(fun), do: Enum.find(characters(), &fun.(&1.data))

  defp seller,
    do:
      find_character(
        &(List.wrap(&1["inventory"]) != [] and List.wrap(&1["stock"]) != [] and
            List.wrap(&1["hooks"]) != [])
      )

  defp you_sheet(prompt) do
    prompt
    |> prompt_text()
    |> section("You:\n", "\n\nYour goal in this conversation:")
    |> Jason.decode!()
  end

  defp carried_of(d) do
    for item <- List.wrap(d["inventory"]),
        do: %{"name" => item["name"] || item["id"], "quantity" => item["quantity"] || 1}
  end

  defp offers_of(d) do
    for item <- List.wrap(d["stock"]) do
      %{
        "id" => item["id"],
        "name" => item["name"] || item["id"],
        "quantity" => item["quantity"] || 1,
        "price" => TalesForge.World.money(item["price_copper"])
      }
    end
  end

  defp hook_texts(d), do: for(hook <- List.wrap(d["hooks"]), do: hook["text"] || hook)

  defp first_prompt(c, id), do: c |> prompts_of(side_of(c, id)) |> hd()

  test "1339 1. seller's facts: carried items, offers with prices, hooks, backstory and psyche",
       %{
         conn: conn
       } do
    stub_llm(fn _kind, _user -> line("Good evening.") end)
    seller = seller()
    other = Enum.find(characters(), &(&1.id != seller.id))
    {_, result} = start(conn, seller.id, other.id)
    c = started_id(result) |> await_done()

    prompt = first_prompt(c, seller.id)
    sheet = you_sheet(prompt)
    d = seller.data

    assert carried_of(d) != []
    assert offers_of(d) != []
    assert Enum.any?(offers_of(d), &(&1["price"] =~ "silver"))
    assert sheet["inventory"] == carried_of(d) ++ offers_of(d)
    assert hook_texts(d) != []
    assert sheet["hooks"] == hook_texts(d)
    refute prompt_text(prompt) =~ "price_copper"

    assert sheet["name"] == d["name"]
    assert sheet["backstory"] == d["backstory"]
    expected = d["ocean"] || get_in(d, ["motivations", "personality_traits"])
    assert sheet["ocean"] == expected
    assert sheet["maslow"] == d["maslow"]
    assert sheet["concerns"] == Enum.map(d["concerns"], & &1["text"])
    assert prompt_text(prompt) =~ @consistent_line
  end

  test "1339 2. private facts stay with their owner", %{conn: conn} do
    stub_llm(fn _kind, _user -> line("Good evening.") end)
    owner = find_character(&is_binary(&1["secret"]))

    other =
      find_character(
        &(&1["id"] != owner.id and List.wrap(&1["hooks"]) != [] and List.wrap(&1["stock"]) != [])
      )

    {_, result} = start(conn, owner.id, other.id)
    c = started_id(result) |> await_done()

    own = you_sheet(first_prompt(c, owner.id))
    theirs = you_sheet(first_prompt(c, other.id))
    own_text = Jason.encode!(own)
    theirs_text = Jason.encode!(theirs)

    assert own["secret"] == owner.data["secret"]
    assert own["inventory"] == carried_of(owner.data) ++ offers_of(owner.data)
    assert List.wrap(own["hooks"]) == hook_texts(owner.data)
    refute Map.has_key?(theirs, "secret")
    refute theirs_text =~ Jason.encode!(owner.data["secret"]) |> String.trim("\"")

    assert theirs["hooks"] == hook_texts(other.data)
    assert theirs["inventory"] == carried_of(other.data) ++ offers_of(other.data)

    for text <- hook_texts(other.data),
        do: refute(own_text =~ Jason.encode!(text) |> String.trim("\""))

    for offer <- offers_of(other.data) do
      refute Enum.any?(own["inventory"], &(&1["id"] == offer["id"]))
    end
  end

  test "1339 4. the player character and a character with no offers and no secret", %{conn: conn} do
    stub_llm(fn _kind, _user -> line("Good evening.") end)
    games_before = Repo.aggregate(GameSession, :count)
    player = player()

    plain =
      find_character(
        &(&1["id"] != player and List.wrap(&1["stock"]) == [] and !is_binary(&1["secret"]))
      )

    {_, result} = start(conn, player, plain.id)
    c = started_id(result) |> await_done()

    assert c.status == "finished"
    assert Repo.aggregate(GameSession, :count) == games_before

    p = you_sheet(first_prompt(c, player))
    pd = data(player)
    assert carried_of(pd) != []
    assert p["inventory"] == carried_of(pd)
    assert p["demeanor"] == pd["demeanor"]
    assert p["skills"] == pd["skills"]
    assert p["stats"] == pd["stats"]

    o = you_sheet(first_prompt(c, plain.id))
    assert o["inventory"] == carried_of(plain.data)
    refute Enum.any?(o["inventory"], &Map.has_key?(&1, "price"))
    refute Map.has_key?(o, "secret")
  end

  test "1339 5. strangers: both first prompts say the other is a stranger and reveal no name", %{
    conn: conn
  } do
    stub_llm(fn _kind, _user -> line("Good evening. Fine weather today.") end)
    {_, result} = start(conn, player(), stranger_id())
    c = started_id(result) |> await_done()

    for side <- ["a", "b"] do
      first = hd(prompts_of(c, side))
      text = prompt_text(first)
      assert text =~ @stranger_line
      refute text =~ @introduced_line
      refute text =~ @known_line
      refute_revealed(first, c.setups[other_side(side)]["id"])
    end
  end

  test "1339 6. introduction: the listener learns the name but not trust", %{conn: conn} do
    stranger = stranger_id()
    first_name = hd(String.split(character_name(stranger)))

    stub_llm(fn _kind, user ->
      if user =~ "(nothing yet: you speak first)",
        do: line("Good evening."),
        else: line("Welcome. \"Call me #{first_name}.\"")
    end)

    {_, result} = start(conn, player(), stranger)
    c = started_id(result) |> await_done()

    p_side = side_of(c, player())
    s_side = other_side(p_side)

    assert prompt_text(hd(prompts_of(c, p_side))) =~ @stranger_line
    next = Enum.at(prompts_of(c, p_side), 1)
    assert prompt_text(next) =~ @introduced_line
    refute prompt_text(next) =~ @stranger_line

    for prompt <- prompts_of(c, s_side) do
      assert prompt_text(prompt) =~ @stranger_line
      refute prompt_text(prompt) =~ @introduced_line
      refute_revealed(prompt, player())
    end
  end

  test "1339 7. known characters: both first prompts say the speaker knows the other", %{
    conn: conn
  } do
    stub_llm(fn _kind, _user -> line("Good evening.") end)
    {_, result} = start(conn, player(), known_id())
    c = started_id(result) |> await_done()

    for side <- ["a", "b"] do
      text = c |> prompts_of(side) |> hd() |> prompt_text()
      assert text =~ @known_line
      refute text =~ @stranger_line
      refute text =~ "make them trusted"
    end
  end

  test "1339 3. in-game parity: the game prompt and the conversation prompt share the static sheet",
       %{
         conn: conn
       } do
    stub_llm(fn _kind, _user -> line("Good evening.") end)
    seller = seller()
    other = Enum.find(characters(), &(&1.id != seller.id and &1.id != player()))

    {:ok, game_id} = GameTalk.open(AdventureIds.adventure_id())
    on_exit(fn -> GameTalk.close(game_id) end)
    game_sheet = in_game_sheet(game_id, seller)

    {_, result} = start(conn, seller.id, other.id)
    c = started_id(result) |> await_done()
    conv_sheet = you_sheet(first_prompt(c, seller.id))

    shared =
      ~w(id name role appearance personality backstory ocean maslow concerns inventory hooks secret tells when_pressed)

    assert Map.take(game_sheet, shared) == Map.take(conv_sheet, shared)
    assert game_sheet["inventory"] == carried_of(seller.data) ++ offers_of(seller.data)

    assert Map.has_key?(game_sheet, "memories")
    assert Map.has_key?(game_sheet, "meeting")

    for key <- ~w(memories meeting), do: refute(Map.has_key?(conv_sheet, key))

    for key <- ~w(demeanor motivations skills stats), do: refute(Map.has_key?(game_sheet, key))

    # The seller tells one hook: the in-game sheet follows the Chronicle hook view.
    npc = Session.id(game_id, seller.id)
    me = Cast.player(game_id)
    [hook | _] = Hooks.known(Chronicle.load(game_id), npc)
    told = Hooks.hook(Chronicle.load(game_id), hook).text
    assert {:ok, _} = Chronicle.run(game_id, {:offer_lead, npc, me, hook})

    later = in_game_sheet(game_id, seller)
    refute told in List.wrap(later["hooks"])
    assert told in conv_sheet["hooks"]
  end

  defp in_game_sheet(game_id, seller) do
    words = "/say What do you sell? to #{seller.name}"
    player = Cast.player(game_id)
    said = Talk.player(game_id, player, words)
    assert {:said, _} = said.outcome

    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: "What do you sell?",
        action: %SingleAction{action_type: :talk}
      })

    {:ok, _} =
      Turn.run(game_id, {words, action}, said: true, adapters: Capture.adapters(true, nil))

    {messages, _} = Capture.drain()
    user = List.last(messages).content
    [_, json] = String.split(user, "## You\n", parts: 2)
    json |> String.split("\n\n", parts: 2) |> hd() |> Jason.decode!()
  end

  describe "issue 1347: admin conversations guard prices with the game's price guard" do
    test "1. seller line with the offer's correct price is stored unchanged", %{conn: conn} do
      seller = seller()
      buyer = find_character(&(List.wrap(&1["stock"]) == []))
      [offer | _] = seller.data["stock"]
      spoken = "#{offer["name"]} for #{TalesForge.World.money(offer["price_copper"])}."

      stub_llm(fn _kind, _user -> line(spoken, true) end)
      {_, result} = start(conn, seller.id, buyer.id)
      c = started_id(result) |> await_done()

      assert [stored] = c.lines
      assert stored["text"] == spoken
      refute Map.has_key?(stored, "original")
    end

    test "2. seller line with a wrong price is replaced with the guard's line and keeps original",
         %{conn: conn} do
      seller = seller()
      buyer = find_character(&(List.wrap(&1["stock"]) == []))
      [offer | _] = seller.data["stock"]
      correct = TalesForge.World.money(offer["price_copper"])
      wrong = TalesForge.World.money(offer["price_copper"] + 3)
      spoken = "#{offer["name"]} for #{wrong}."

      stub_llm(fn _kind, _user -> line(spoken, true) end)
      {_, result} = start(conn, seller.id, buyer.id)
      c = started_id(result) |> await_done()

      assert [stored] = c.lines
      assert stored["original"] == spoken
      assert stored["text"] =~ seller.name
      assert stored["text"] =~ correct
      refute stored["text"] == spoken
    end

    test "3. coin mention without a price for an offer is stored unchanged", %{conn: conn} do
      seller = seller()
      buyer = find_character(&(List.wrap(&1["stock"]) == []))
      spoken = "The only thing worth a copper."

      stub_llm(fn _kind, _user -> line(spoken, true) end)
      {_, result} = start(conn, seller.id, buyer.id)
      c = started_id(result) |> await_done()

      assert [stored] = c.lines
      assert stored["text"] == spoken
      refute Map.has_key?(stored, "original")
    end

    test "4. character without offers gets the buyer price rule, and the seller does not", %{
      conn: conn
    } do
      seller = seller()
      buyer = find_character(&(List.wrap(&1["stock"]) == []))
      rule = "Don't name a price you haven't heard from the seller."

      stub_llm(fn _kind, _user -> line("Good evening.", false) end)
      {_, result} = start(conn, seller.id, buyer.id)
      c = started_id(result) |> await_done()

      assert prompt_text(first_prompt(c, buyer.id)) =~ rule
      refute prompt_text(first_prompt(c, seller.id)) =~ rule
    end
  end
end
