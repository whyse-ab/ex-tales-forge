defmodule TalesForgeWeb.AdminLive.ConversationCompareLiveTest do
  # async: false - background runs and the LLM stub share state
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query
  import TalesForge.PlaytestHelpers

  alias TalesForge.AdventureIds
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Ops.Conversations
  alias TalesForge.Ops.Conversations.Conversation
  alias TalesForge.Ops.Conversations.Round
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

  defp line(text, ends? \\ true),
    do: {:raw, Jason.encode!(%{"narrative" => text, "ends_talk" => ends?})}

  defp judge(score, reason \\ "Natural, human back-and-forth."),
    do: {:raw, Jason.encode!(%{"score" => score, "reason" => reason})}

  defp judge_call?(user), do: String.starts_with?(user, "Conversation lines:")

  defp start_round(conn, a, b, extra) do
    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations")

    base = %{
      "adventure_id" => AdventureIds.adventure_id(),
      "character_a" => a,
      "character_b" => b
    }

    params = Map.merge(base, extra)
    view |> form("#round-form") |> render_change(%{"round" => params})
    result = view |> form("#round-form") |> render_submit(%{"round" => params})
    {view, result}
  end

  defp started_round_id({:error, {:live_redirect, %{to: to}}}) do
    "/admin/play/conversations/rounds/" <> id = to
    id
  end

  defp await_round(id) do
    wait_until(fn ->
      r = Conversations.get_round(id)
      r != nil and r.status != "running"
    end)

    wait_until(fn -> Task.Supervisor.children(TalesForge.Ops.Conversations.Supervisor) == [] end)
    Conversations.get_round(id)
  end

  defp rows(html) do
    html |> LazyHTML.from_document() |> LazyHTML.query("tbody tr") |> LazyHTML.attribute("id")
  end

  test "1. starting a round with two new versions applies direction only to that version and leaves adventure files untouched",
       %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Good evening.")
    end)

    direction = "Speak in clipped, impatient questions."
    adventure_before = AdventureIds.character(a)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "Impatient",
        "version_a_goal_a" => "Get the key fast",
        "version_a_direction_a" => direction,
        "version_a_goal_b" => "Stall for time",
        "version_b" => "new",
        "version_b_name" => "Calm",
        "version_b_goal_a" => "Ask politely for the key",
        "version_b_goal_b" => "Answer plainly"
      })

    round = started_round_id(result) |> await_round()
    convs = [round.left_conversation, round.right_conversation]
    assert length(convs) == 2

    with_dir = Enum.find(convs, &(&1.setup_version.name == "Impatient"))
    without_dir = Enum.find(convs, &(&1.setup_version.name == "Calm"))

    assert with_dir.setups["a"]["direction"] == direction
    assert without_dir.setups["a"]["direction"] == ""

    prompts_a_with = Enum.filter(with_dir.prompts, &(&1["side"] == "a"))
    assert prompts_a_with != []

    assert Enum.all?(prompts_a_with, fn p ->
             Enum.map_join(p["messages"], "\n", & &1["content"]) =~ direction
           end)

    assert Enum.all?(without_dir.prompts, fn p ->
             not (Enum.map_join(p["messages"], "\n", & &1["content"]) =~ direction)
           end)

    assert AdventureIds.character(a) == adventure_before
  end

  test "2. empty goal uses default goal, and a saved setup version can be reused in a later round",
       %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(3), else: line("Well met.")
    end)

    default_a = AdventureIds.character(a)["concerns"] |> hd() |> Map.get("text")
    direction_b = "Keep your voice low and wary."

    {_, result1} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "Wary Variant",
        "version_a_goal_a" => "",
        "version_a_goal_b" => "Test their nerve",
        "version_a_direction_b" => direction_b,
        "version_b" => "authored"
      })

    round1 = started_round_id(result1) |> await_round()

    saved =
      Enum.find([round1.setup_version_a, round1.setup_version_b], &(&1.name == "Wary Variant"))

    assert saved.entries[a]["goal"] == default_a
    assert saved.entries[b]["direction"] == direction_b

    {_, result2} =
      start_round(conn, a, b, %{
        "version_a" => saved.id,
        "version_b" => "new",
        "version_b_name" => "Second Challenger",
        "version_b_goal_a" => "Ask about the road"
      })

    round2 = started_round_id(result2) |> await_round()

    reused_conv =
      Enum.find(
        [round2.left_conversation, round2.right_conversation],
        &(&1.setup_version_id == saved.id)
      )

    assert reused_conv.setups["a"]["goal"] == default_a
    assert reused_conv.setups["b"]["goal"] == "Test their nerve"
    assert reused_conv.setups["b"]["direction"] == direction_b
  end

  test "3. invalid round inputs are refused and store nothing", %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(3), else: line("Hello.")
    end)

    # Same setup version twice ("authored" and "authored")
    {_view, html} =
      start_round(conn, a, b, %{"version_a" => "authored", "version_b" => "authored"})

    assert html =~ "Pick two different setups."
    assert Repo.all(Round) == []
    assert Repo.all(Conversation) == []

    # New version without a name
    {_view, html} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "   ",
        "version_b" => "authored"
      })

    assert html =~ "Give each new setup a name."
    assert Repo.all(Round) == []
    assert Repo.all(Conversation) == []

    # Same character twice
    {_view, html} =
      start_round(conn, a, a, %{
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "Alt"
      })

    assert html =~ "Pick two different characters."
    assert Repo.all(Round) == []
    assert Repo.all(Conversation) == []
  end

  test "4. running round cannot be compared; ready round is blind, stable on reload, and shows rows",
       %{conn: conn, a: a, b: b} do
    parent = self()

    stub_llm(fn _kind, user ->
      if judge_call?(user) do
        judge(4, "Secret judge reason.")
      else
        send(parent, {:call, self()})

        receive do
          :go -> line("Spoken blind line.")
        end
      end
    end)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "HiddenVersionAlpha",
        "version_a_goal_a" => "HiddenGoalAlpha",
        "version_a_direction_a" => "HiddenDirectionAlpha",
        "version_b" => "new",
        "version_b_name" => "HiddenVersionBeta",
        "version_b_goal_a" => "HiddenGoalBeta"
      })

    round_id = started_round_id(result)
    assert_receive {:call, task1}, 5_000
    assert_receive {:call, task2}, 5_000

    # Release only one conversation; the other stays running.
    send(task1, :go)
    {:ok, view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round_id}")
    assert has_element?(view, "#round-running")
    refute has_element?(view, "#choice-form")
    assert html =~ "cannot be compared yet"

    # Now finish the second conversation.
    send(task2, :go)
    round = await_round(round_id)

    {:ok, view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round_id}")
    assert has_element?(view, "#comparison-left-heading", "Left")
    assert has_element?(view, "#comparison-right-heading", "Right")
    assert html =~ "Spoken blind line."

    # Blindness: none of the hidden metadata appears before choice.
    refute html =~ "HiddenVersionAlpha"
    refute html =~ "HiddenVersionBeta"
    refute html =~ "HiddenGoalAlpha"
    refute html =~ "HiddenGoalBeta"
    refute html =~ "HiddenDirectionAlpha"
    refute html =~ "Secret judge reason."
    refute html =~ "4 / 5"
    refute html =~ "Cost (USD)"

    # Each row stacks Left above Right on a phone and shows number, Left and Right on desktop.
    refute has_element?(view, "#comparison-grid")

    row_classes =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#comparison-rows > li")
      |> LazyHTML.attribute("class")

    assert row_classes != []

    for row_class <- row_classes do
      assert row_class =~ "grid-cols-1"
      assert row_class =~ "md:grid-cols-[2rem_minmax(0,1fr)_minmax(0,1fr)_minmax(0,1fr)]"
    end

    assert has_element?(view, "#comparison-row-1-left .md\\:hidden", "Left")
    assert has_element?(view, "#comparison-row-1-right .md\\:hidden", "Right")

    # Reload keeps the same conversation on the left.
    {:ok, _view2, _html2} = live(conn, ~p"/admin/play/conversations/rounds/#{round_id}")
    reloaded = Conversations.get_round(round_id)
    assert reloaded.left_conversation_id == round.left_conversation_id
  end

  test "5. picking Left reveals versions, goals, directions, scores, costs and marks left winner",
       %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, user ->
      if judge_call?(user),
        do: judge(4, "Sharp and grounded dialogue."),
        else: line("We have business to settle.")
    end)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "DirectV1",
        "version_a_goal_a" => "Demand payment",
        "version_a_direction_a" => "Keep sentences short.",
        "version_b" => "new",
        "version_b_name" => "GentleV2",
        "version_b_goal_a" => "Ask gently"
      })

    round = started_round_id(result) |> await_round()

    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
    html = view |> element("#pick-left") |> render_click()

    assert html =~ "DirectV1"
    assert html =~ "GentleV2"
    assert html =~ "Demand payment"
    assert html =~ "Keep sentences short."
    assert html =~ "4 / 5"
    assert html =~ "Sharp and grounded dialogue."
    assert html =~ "Cost (USD)"
    assert has_element?(view, "#comparison-left", "Winner")
    refute has_element?(view, "#comparison-right", "Winner")

    saved = Conversations.get_round(round.id)
    assert saved.choice == "left"
    assert saved.winner_setup_version_id == saved.left_conversation.setup_version_id
  end

  test "6. picking Right and marking Both bad with a note work; both bad gives no winner", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(3), else: line("Same old story.")
    end)

    # Round 1: pick Right
    {_, result1} =
      start_round(conn, a, b, %{
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "RightWinnerTest"
      })

    round1 = started_round_id(result1) |> await_round()
    {:ok, view1, _} = live(conn, ~p"/admin/play/conversations/rounds/#{round1.id}")
    view1 |> element("#pick-right") |> render_click()

    saved1 = Conversations.get_round(round1.id)
    assert saved1.choice == "right"
    assert saved1.winner_setup_version_id == saved1.right_conversation.setup_version_id
    assert has_element?(view1, "#comparison-right", "Winner")

    # Round 2: mark Both bad with note
    {_, result2} =
      start_round(conn, a, b, %{
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "BothBadTest"
      })

    round2 = started_round_id(result2) |> await_round()
    {:ok, view2, _} = live(conn, ~p"/admin/play/conversations/rounds/#{round2.id}")

    view2
    |> form("#choice-form")
    |> render_change(%{"choice" => %{"note" => "Both repeat each other."}})

    html2 = view2 |> element("#pick-both-bad") |> render_click()
    assert html2 =~ "Both repeat each other."
    refute has_element?(view2, "#next-round-winner")

    saved2 = Conversations.get_round(round2.id)
    assert saved2.choice == "both_bad"
    assert saved2.note == "Both repeat each other."
    assert is_nil(saved2.winner_setup_version_id)
  end

  test "7. after a choice, choice buttons are gone and the saved choice cannot be changed", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Fair enough.")
    end)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "ImmutableV"
      })

    round = started_round_id(result) |> await_round()
    {:ok, view, _} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
    view |> element("#pick-left") |> render_click()

    refute has_element?(view, "#choice-form")
    refute has_element?(view, "#pick-left")
    refute has_element?(view, "#pick-right")
    refute has_element?(view, "#pick-both-bad")

    assert {:error, _} = Conversations.choose_round(round.id, "right")
    assert Conversations.get_round(round.id).choice == "left"
  end

  test "8. agreement records agreed, disagreed, tie, and skips both_bad; Index shows counts", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, user ->
      cond do
        judge_call?(user) and user =~ "HighLine" -> judge(4, "Lively.")
        judge_call?(user) and user =~ "LowLine" -> judge(2, "Flat.")
        judge_call?(user) -> judge(3, "Even.")
        user =~ "HighDir" -> line("HighLine.")
        user =~ "LowDir" -> line("LowLine.")
        true -> line("EqualLine.")
      end
    end)

    # Round 1: 4 vs 2, pick the 4 -> agreed
    {_, res1} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "High1",
        "version_a_direction_a" => "HighDir",
        "version_b" => "new",
        "version_b_name" => "Low1",
        "version_b_direction_a" => "LowDir"
      })

    r1 = started_round_id(res1) |> await_round()
    pick_high = if r1.left_conversation.judge_score == 4, do: "#pick-left", else: "#pick-right"
    {:ok, v1, _} = live(conn, ~p"/admin/play/conversations/rounds/#{r1.id}")
    v1 |> element(pick_high) |> render_click()
    assert Conversations.get_round(r1.id).agreement == "agreed"

    # Round 2: 4 vs 2, pick the 2 -> disagreed
    {_, res2} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "High2",
        "version_a_direction_a" => "HighDir",
        "version_b" => "new",
        "version_b_name" => "Low2",
        "version_b_direction_a" => "LowDir"
      })

    r2 = started_round_id(res2) |> await_round()
    pick_low = if r2.left_conversation.judge_score == 2, do: "#pick-left", else: "#pick-right"
    {:ok, v2, _} = live(conn, ~p"/admin/play/conversations/rounds/#{r2.id}")
    v2 |> element(pick_low) |> render_click()
    assert Conversations.get_round(r2.id).agreement == "disagreed"

    # Round 3: 3 vs 3 -> tie
    {_, res3} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "Eq1",
        "version_b" => "new",
        "version_b_name" => "Eq2"
      })

    r3 = started_round_id(res3) |> await_round()
    {:ok, v3, _} = live(conn, ~p"/admin/play/conversations/rounds/#{r3.id}")
    v3 |> element("#pick-left") |> render_click()
    assert Conversations.get_round(r3.id).agreement == "tie"

    # Round 4: 4 vs 2, both_bad -> not counted
    {_, res4} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "High4",
        "version_a_direction_a" => "HighDir",
        "version_b" => "new",
        "version_b_name" => "Low4",
        "version_b_direction_a" => "LowDir"
      })

    r4 = started_round_id(res4) |> await_round()
    {:ok, v4, _} = live(conn, ~p"/admin/play/conversations/rounds/#{r4.id}")
    v4 |> element("#pick-both-bad") |> render_click()
    assert Conversations.get_round(r4.id).agreement == "not_counted"

    {:ok, index_view, _} = live(conn, ~p"/admin/play/conversations")
    assert has_element?(index_view, "#agreement-agreed", "1")
    assert has_element?(index_view, "#agreement-disagreed", "1")
    assert has_element?(index_view, "#agreement-tied", "1")
  end

  test "9. judge prompt contains only lines (no goal, direction or setup) and its cost is included in conversation cost",
       %{conn: conn, a: a, b: b} do
    parent = self()

    stub_llm(fn _kind, user, system ->
      if judge_call?(user) do
        send(parent, {:judge_prompt, system, user})
        judge(5, "Vivid.")
      else
        line("Only spoken words.")
      end
    end)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "PromptCheckA",
        "version_a_goal_a" => "SECRET_GOAL_TEXT",
        "version_a_direction_a" => "SECRET_DIRECTION_TEXT",
        "version_b" => "authored"
      })

    round = started_round_id(result) |> await_round()

    assert_receive {:judge_prompt, sys1, user1}, 2_000
    assert_receive {:judge_prompt, sys2, user2}, 2_000

    for {sys, usr} <- [{sys1, user1}, {sys2, user2}] do
      full = sys <> "\n" <> usr
      assert full =~ "Only spoken words."
      refute full =~ "SECRET_GOAL_TEXT"
      refute full =~ "SECRET_DIRECTION_TEXT"
      refute full =~ "ocean"
      refute full =~ "maslow"
    end

    conv = round.left_conversation

    calls =
      AICall
      |> where([c], fragment("?->>'conversation_id'", c.meta) == ^conv.id)
      |> Repo.all()

    judge_calls = Enum.filter(calls, &(&1.purpose == "conversation_judge"))
    assert length(judge_calls) == 1
    assert Enum.all?(judge_calls, &is_nil(&1.game_session_id))
    assert "conversation_judge" in TalesForge.AI.Calls.bot_purposes()

    total_cost = Enum.reduce(calls, 0, &(&1.cost_micro_usd + &2))
    assert Decimal.equal?(conv.cost_micro_usd, total_cost)
  end

  test "10. when the judge call fails, the conversation has no score, comparison still works, and agreement is not counted",
       %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: {:transport_error, :timeout}, else: line("Still talking.")
    end)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "JudgeFailV"
      })

    round = started_round_id(result) |> await_round()
    assert round.status == "ready"
    assert is_nil(round.left_conversation.judge_score)
    assert is_nil(round.right_conversation.judge_score)

    {:ok, view, _} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
    html = view |> element("#pick-left") |> render_click()
    assert html =~ "No score"
    assert html =~ "Agreement was not counted."

    saved = Conversations.get_round(round.id)
    assert saved.choice == "left"
    assert saved.agreement == "not_counted"
    assert Conversations.agreement_counts() == %{agreed: 0, disagreed: 0, tie: 0}
  end

  test "11. ranking lists setup versions of a pair with wins and comparisons, most wins first", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Rank line.")
    end)

    # Round 1: Champion vs RunnerUp -> Champion wins
    {_, res1} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "Champion",
        "version_b" => "new",
        "version_b_name" => "RunnerUp"
      })

    r1 = started_round_id(res1) |> await_round()
    champ = Enum.find([r1.setup_version_a, r1.setup_version_b], &(&1.name == "Champion"))
    runner = Enum.find([r1.setup_version_a, r1.setup_version_b], &(&1.name == "RunnerUp"))

    pick_champ1 =
      if r1.left_conversation.setup_version_id == champ.id, do: "#pick-left", else: "#pick-right"

    {:ok, v1, _} = live(conn, ~p"/admin/play/conversations/rounds/#{r1.id}")
    v1 |> element(pick_champ1) |> render_click()

    # Round 2: Champion vs Authored -> Champion wins again (2 wins, 2 comparisons)
    {_, res2} =
      start_round(conn, a, b, %{
        "version_a" => champ.id,
        "version_b" => "authored"
      })

    r2 = started_round_id(res2) |> await_round()

    pick_champ2 =
      if r2.left_conversation.setup_version_id == champ.id, do: "#pick-left", else: "#pick-right"

    {:ok, v2, _} = live(conn, ~p"/admin/play/conversations/rounds/#{r2.id}")
    v2 |> element(pick_champ2) |> render_click()

    {:ok, index_view, html} = live(conn, ~p"/admin/play/conversations")
    assert has_element?(index_view, "#ranking")

    row_ids =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#ranking tbody tr")
      |> LazyHTML.attribute("id")

    assert hd(row_ids) == "ranking-version-#{champ.id}"
    assert "ranking-version-#{runner.id}" in row_ids

    champ_row = index_view |> element("#ranking-version-#{champ.id}") |> render()
    assert champ_row =~ "Champion"
    assert champ_row =~ ">2<"
  end

  test "12. Next round with the winner pre-fills winning version, same characters, and empty second version",
       %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Onward.")
    end)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "WinnerV",
        "version_b" => "authored"
      })

    round = started_round_id(result) |> await_round()
    {:ok, view, _} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
    view |> element("#pick-left") |> render_click()

    winner_id = Conversations.get_round(round.id).winner_setup_version_id

    {:ok, next_view, _html} =
      view
      |> element("#next-round-winner")
      |> render_click()
      |> follow_redirect(conn)

    assert has_element?(
             next_view,
             ~s(#round-form select[name="round[character_a]"] option[value="#{a}"][selected])
           )

    assert has_element?(
             next_view,
             ~s(#round-form select[name="round[character_b]"] option[value="#{b}"][selected])
           )

    assert has_element?(
             next_view,
             ~s(#round-form select[name="round[version_a]"] option[value="#{winner_id}"][selected])
           )

    refute has_element?(
             next_view,
             ~s|#round-form select[name="round[version_b]"] option[selected]:not([value=""])|
           )
  end

  test "13. when one conversation of a round fails, the round is shown as failed and cannot be compared",
       %{conn: conn, a: a, b: b} do
    {:ok, counter} = Agent.start_link(fn -> 0 end)

    stub_llm(fn _kind, user ->
      if judge_call?(user) do
        judge(4)
      else
        n = Agent.get_and_update(counter, &{&1, &1 + 1})
        if n == 0, do: line("First succeeds."), else: {:transport_error, :timeout}
      end
    end)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "FailingV"
      })

    round = started_round_id(result) |> await_round()
    assert round.status == "failed"

    {:ok, view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
    assert has_element?(view, "#round-failed")
    assert html =~ "cannot be compared"
    refute has_element?(view, "#choice-form")
    assert {:error, _} = Conversations.choose_round(round.id, "left")
  end

  test "14. starting and comparing rounds creates no game_sessions row and does not change admin games list",
       %{conn: conn, a: a, b: b} do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Isolated talk.")
    end)

    games_before = Repo.aggregate(GameSession, :count)
    {:ok, _sessions, sessions_html} = live(conn, ~p"/admin/play/sessions")

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "IsolatedV"
      })

    round = started_round_id(result) |> await_round()
    {:ok, view, _} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
    view |> element("#pick-left") |> render_click()

    assert Repo.aggregate(GameSession, :count) == games_before
    {:ok, _sessions2, after_html} = live(conn, ~p"/admin/play/sessions")
    assert rows(after_html) == rows(sessions_html)
  end

  test "15. a visitor who is not signed in to admin cannot open the comparison page", %{
    a: a,
    b: b
  } do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Private.")
    end)

    {:ok, round} =
      Conversations.start_round(%{
        "adventure_id" => AdventureIds.adventure_id(),
        "character_a" => a,
        "character_b" => b,
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "AuthCheckV"
      })

    await_round(round.id)

    assert {:error, {:redirect, %{to: "/admin/login" <> _}}} =
             live(build_conn(), ~p"/admin/play/conversations/rounds/#{round.id}")
  end

  # Issue 1332: rounds use the same prompt builder, so strangers stay hidden there too.
  test "rounds: the prompts of both conversations do not reveal a stranger's name", %{conn: conn} do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Good evening. What can I get you?", false)
    end)

    player = AdventureIds.player_id()
    known = AdventureIds.adventure().known_at_start
    stranger = Enum.find(AdventureIds.character_ids(), &(&1 not in known and &1 != player))

    {_, result} =
      start_round(conn, player, stranger, %{
        "version_a" => "new",
        "version_a_name" => "Plain",
        "version_b" => "new",
        "version_b_name" => "Plain too"
      })

    id = started_round_id(result)

    wait_until(fn ->
      r = Conversations.get_round(id)
      r != nil and r.status != "running"
    end)

    round = Conversations.get_round(id)

    for c <- [round.left_conversation, round.right_conversation] do
      assert length(c.prompts) > 2
    end

    for c <- [round.left_conversation, round.right_conversation], prompt <- c.prompts do
      other = if prompt["side"] == "a", do: "b", else: "a"
      text = Enum.map_join(prompt["messages"], "\n", & &1["content"])
      [_, rest] = String.split(text, "The other character, as you see them:", parts: 2)
      checked = rest

      for word <- String.split(c.setups[other]["name"]) do
        refute checked =~ ~r/(?<!\w)#{Regex.escape(word)}(?!\w)/iu
      end
    end
  end

  defp with_git_sha(value) do
    if value, do: System.put_env("GIT_SHA", value), else: System.delete_env("GIT_SHA")
  end

  defp round_conversations(round), do: [round.left_conversation, round.right_conversation]

  test "commit 3. a round stores the commit on both conversations and reveals it after the choice",
       %{conn: conn, a: a, b: b} do
    with_git_sha(@full_sha)

    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Good evening.")
    end)

    for pick <- ["left", "right", "both-bad"] do
      {_, result} =
        start_round(conn, a, b, %{
          "version_a" => "new",
          "version_a_name" => "CommitA",
          "version_b" => "new",
          "version_b_name" => "CommitB"
        })

      round = started_round_id(result) |> await_round()
      assert round.status == "ready"
      assert Enum.map(round_conversations(round), & &1.git_sha) == [@full_sha, @full_sha]

      {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
      blind = view |> element("#comparison") |> render()
      refute blind =~ @full_sha
      refute blind =~ @short_sha
      refute blind =~ "/commit/"
      refute blind =~ "Commit:"

      revealed = view |> element("#pick-#{pick}") |> render_click()
      assert revealed =~ "Code version:"

      for side <- ["left", "right"] do
        assert has_element?(
                 view,
                 ~s(#comparison-#{side}-commit-link[href="#{@commit_href}"]),
                 @short_sha
               )
      end
    end
  end

  test "commit 5. an older compared round with no commit shows unknown in both columns",
       %{conn: conn, a: a, b: b} do
    with_git_sha(@full_sha)

    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Good evening.")
    end)

    {_, result} =
      start_round(conn, a, b, %{
        "version_a" => "new",
        "version_a_name" => "OlderA",
        "version_b" => "new",
        "version_b_name" => "OlderB"
      })

    round = started_round_id(result) |> await_round()
    ids = Enum.map(round_conversations(round), & &1.id)
    Repo.update_all(from(c in Conversation, where: c.id in ^ids), set: [git_sha: nil])

    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
    view |> element("#pick-left") |> render_click()
    assert Conversations.get_round(round.id).status == "compared"

    for side <- ["left", "right"] do
      assert has_element?(view, "#comparison-#{side}-commit", "unknown")
      refute has_element?(view, "#comparison-#{side}-commit-link")
      commit_html = view |> element("#comparison-#{side}-commit") |> render()
      refute commit_html =~ @short_sha
    end
  end

  # Issue 1339: rounds use the shared sheet and the stranger line.
  @stranger_line "The other character is a stranger. Follow your own rules about what you tell strangers."

  defp characters_1339,
    do: TalesForge.Ops.Conversations.Adventures.characters(AdventureIds.adventure_id())

  defp prompt_text_1339(prompt), do: Enum.map_join(prompt["messages"], "\n", & &1["content"])

  defp you_sheet_1339(prompt) do
    [_, rest] = prompt |> prompt_text_1339() |> String.split("You:\n", parts: 2)

    rest
    |> String.split("\n\nYour goal in this conversation:", parts: 2)
    |> hd()
    |> Jason.decode!()
  end

  defp relation_1339(prompt) do
    text = prompt_text_1339(prompt)
    [_, rest] = String.split(text, "The other character, as you see them:", parts: 2)
    rest |> String.split("The place:", parts: 2) |> hd()
  end

  test "1339 5 and 8. a round with a gossip direction: both conversations share the facts and the stranger line",
       %{conn: conn} do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(3), else: line("Good evening. Fine weather today.", false)
    end)

    player = AdventureIds.player_id()
    known = AdventureIds.adventure().known_at_start
    stranger = Enum.find(AdventureIds.character_ids(), &(&1 not in known and &1 != player))
    gossip = "Gossip freely and wander off on tangents."

    {_, result} =
      start_round(conn, player, stranger, %{
        "version_a" => "new",
        "version_a_name" => "Gossip",
        "version_a_direction_a" => gossip,
        "version_b" => "new",
        "version_b_name" => "Plain"
      })

    round = started_round_id(result) |> await_round()

    [left, right] = [
      Conversations.get(round.left_conversation_id),
      Conversations.get(round.right_conversation_id)
    ]

    with_dir = Enum.find([left, right], &(&1.setups["a"]["direction"] == gossip))
    without_dir = Enum.find([left, right], &(&1.setups["a"]["direction"] != gossip))
    assert with_dir && without_dir

    for side <- ["a", "b"] do
      a = Enum.find(with_dir.prompts, &(&1["side"] == side))
      b = Enum.find(without_dir.prompts, &(&1["side"] == side))
      assert you_sheet_1339(a) == you_sheet_1339(b)
      assert relation_1339(a) =~ @stranger_line
      assert relation_1339(b) =~ @stranger_line

      other = if side == "a", do: "b", else: "a"
      other_name = with_dir.setups[other]["name"]

      for word <- String.split(other_name) do
        refute relation_1339(a) =~ ~r/(?<!\w)#{Regex.escape(word)}(?!\w)/iu
      end
    end

    assert prompt_text_1339(hd(with_dir.prompts)) =~ gossip
    refute prompt_text_1339(hd(without_dir.prompts)) =~ gossip
    assert prompt_text_1339(hd(with_dir.prompts)) =~ "Stay consistent with your own facts"

    seller = Enum.find(characters_1339(), &(List.wrap(&1.data["stock"]) != []))

    if seller do
      for c <- [left, right], prompt <- c.prompts, prompt["speaker"] == seller.id do
        assert Enum.any?(you_sheet_1339(prompt)["inventory"], &Map.has_key?(&1, "price"))
      end
    end
  end

  describe "Setup A and Setup B labels and layout" do
    setup do
      stub_llm(fn _kind, user ->
        if judge_call?(user), do: judge(3), else: line("Good evening.")
      end)

      :ok
    end

    test "index separates the characters from Setup A and Setup B", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/admin/play/conversations")

      assert has_element?(view, "#round-form > section#round-characters h4", "1 · Who's talking")

      assert has_element?(
               view,
               "#round-form > section#round-setups h4",
               "2 · What you're testing"
             )

      assert has_element?(view, "#round-characters select[name='round[adventure_id]']")
      assert has_element?(view, "#round-characters select[name='round[character_a]']")
      assert has_element?(view, "#round-characters select[name='round[character_b]']")
      assert has_element?(view, "#round-characters", "The first character speaks first.")

      assert has_element?(
               view,
               "#round-setups",
               "Two setups for this pair, judged blind. Each setup covers both characters."
             )

      assert has_element?(view, "#round-setups #version-slot-a label", "Setup A")
      assert has_element?(view, "#round-setups #version-slot-b label", "Setup B")
      assert has_element?(view, "#round-setup-cards > span", "vs")
      assert has_element?(view, "#version-slot-a option[value='']", "Pick a setup")

      text = layout_text(html) |> String.downcase()

      for old <- ["first setup version", "second setup version", "setup version"] do
        refute String.downcase(html) =~ old
        refute text =~ old
      end
    end

    test "Setup A offers original goals, a new setup and saved setups for the pair",
         %{conn: conn, a: a, b: b} do
      {:ok, initial, _html} = live(conn, ~p"/admin/play/conversations")

      assert has_element?(
               initial,
               "#version-slot-a select[name='round[version_a]'] option",
               "Original adventure goals"
             )

      assert has_element?(
               initial,
               "#version-slot-a select[name='round[version_a]'] option",
               "Write new…"
             )

      params = %{
        "adventure_id" => AdventureIds.adventure_id(),
        "character_a" => a,
        "character_b" => b
      }

      initial
      |> form("#round-form")
      |> render_change(%{"round" => Map.put(params, "version_a", "new")})

      assert has_element?(
               initial,
               "#version-slot-a",
               "What this character wants from the talk. Leave blank to use their usual concern."
             )

      assert has_element?(
               initial,
               "#version-slot-a",
               "How they speak and act, for example: teases, gossips, short answers."
             )

      {_, result} =
        start_round(conn, a, b, %{
          "version_a" => "new",
          "version_a_name" => "Friendly",
          "version_b" => "authored"
        })

      round = started_round_id(result) |> await_round()
      {:ok, view, _html} = live(conn, ~p"/admin/play/conversations")

      view |> form("#round-form") |> render_change(%{"round" => params})

      assert has_element?(
               view,
               ~s(#version-slot-a select[name='round[version_a]'] option[value="#{round.setup_version_a_id}"]),
               "(saved) Friendly"
             )

      assert has_element?(
               view,
               ~s(#version-slot-a select[name='round[version_a]'] option[value="#{round.setup_version_b_id}"]),
               "Original adventure goals"
             )

      assert has_element?(
               view,
               "#version-slot-a select[name='round[version_a]'] option",
               "Write new…"
             )
    end

    test "the same setup in A and B shows an error", %{conn: conn, a: a, b: b} do
      {_view, html} =
        start_round(conn, a, b, %{"version_a" => "authored", "version_b" => "authored"})

      assert layout_text(html) =~ "Pick two different setups."
    end

    test "a new setup requires a name", %{conn: conn, a: a, b: b} do
      for side <- ["a", "b"] do
        other = if side == "a", do: "b", else: "a"

        {_view, html} =
          start_round(conn, a, b, %{
            "version_#{side}" => "new",
            "version_#{side}_name" => "",
            "version_#{other}" => "authored"
          })

        assert layout_text(html) =~ "Give each new setup a name."
      end
    end

    test "rounds table names both setups and ranking names the pair",
         %{conn: conn, a: a, b: b} do
      {_, result} =
        start_round(conn, a, b, %{
          "version_a" => "new",
          "version_a_name" => "Curious",
          "version_b" => "new",
          "version_b_name" => "Playful"
        })

      round = started_round_id(result) |> await_round()
      {:ok, view, _html} = live(conn, ~p"/admin/play/conversations")

      assert has_element?(view, "#rounds thead th", "Setups")
      assert has_element?(view, "#rounds #round-#{round.id} td", "Curious vs Playful")

      first = AdventureIds.character(min(a, b))["name"]
      second = AdventureIds.character(max(a, b))["name"]
      assert has_element?(view, "#ranking h3", "Best setups for #{first} and #{second}")
      assert has_element?(view, "#ranking thead th", "Setup")
    end

    test "compare page shows Setup and Code version after the pick",
         %{conn: conn, a: a, b: b} do
      {_, result} =
        start_round(conn, a, b, %{
          "version_a" => "new",
          "version_a_name" => "Cheerful",
          "version_b" => "authored"
        })

      round = started_round_id(result) |> await_round()
      {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")

      assert has_element?(view, "#choice-form", "Your pick is final and reveals both setups.")
      assert has_element?(view, "#pick-left", "Left is more human and engaging")
      assert has_element?(view, "#pick-right", "Right is more human and engaging")
      refute layout_text(render(view)) =~ ~r/\b(Top|Bottom)\b/
      html = view |> element("#pick-left") |> render_click()
      text = layout_text(html)

      assert text =~ "Setup:"
      assert text =~ "Code version"
      refute text =~ "Setup version:"
      refute text =~ "Commit"
    end

    test "single-conversation form is inside a closed details element", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/admin/play/conversations")

      doc = LazyHTML.from_document(html)
      details = LazyHTML.query(doc, "details#single-conversation")

      assert LazyHTML.attribute(details, "id") == ["single-conversation"]
      assert LazyHTML.attribute(details, "open") == []

      assert has_element?(
               view,
               "details#single-conversation > summary",
               "Run one conversation without scoring"
             )

      assert has_element?(view, "details#single-conversation form#conversation-form")
      assert has_element?(view, "h3", "All conversations")
      refute has_element?(view, "details #conversations")
    end
  end

  @long_left_line "The evening train arrived late at the station. Rain covered every window. The passengers waited under the old roof. Then the clock struck nine."

  defp round_with_lines(conn, left_texts, right_texts, characters \\ nil) do
    stub_llm(fn _kind, user ->
      if judge_call?(user),
        do: judge(4, "Hidden judge reason for rows."),
        else: line("Good evening.")
    end)

    [first, second | _] = characters || AdventureIds.character_ids()

    {_, result} =
      start_round(conn, first, second, %{
        "version_a" => "new",
        "version_a_name" => "RowsSetupAlpha",
        "version_a_goal_a" => "RowsGoalAlpha",
        "version_a_direction_a" => "RowsDirectionAlpha",
        "version_b" => "new",
        "version_b_name" => "RowsSetupBeta",
        "version_b_goal_a" => "RowsGoalBeta",
        "version_b_direction_a" => "RowsDirectionBeta"
      })

    round = started_round_id(result) |> await_round()
    assert round.status == "ready"

    for {conversation, texts} <- [
          {round.left_conversation, left_texts},
          {round.right_conversation, right_texts}
        ] do
      lines =
        texts
        |> Enum.with_index()
        |> Enum.map(fn {text, index} ->
          id = Enum.at([first, second], rem(index, 2))

          %{
            "side" => Enum.at(["a", "b"], rem(index, 2)),
            "speaker" => id,
            "name" => AdventureIds.character(id)["name"],
            "text" => text
          }
        end)

      conversation |> Ecto.Changeset.change(lines: lines) |> Repo.update!()
    end

    Conversations.get_round(round.id)
  end

  defp equal_round(conn) do
    round_with_lines(
      conn,
      ["Left line one.", @long_left_line, "Left line three."],
      ["Right line one.", "Right line two.", "Right line three."]
    )
  end

  defp compare_text(html, selector) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(selector)
    |> LazyHTML.text()
    |> String.trim()
  end

  defp assert_equal_rows(html) do
    ids =
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query("#comparison-rows > li")
      |> LazyHTML.attribute("id")

    assert ids == ["comparison-row-1", "comparison-row-2", "comparison-row-3"]

    expected = [
      {"Left line one.", "Right line one."},
      {@long_left_line, "Right line two."},
      {"Left line three.", "Right line three."}
    ]

    for {{left, right}, n} <- Enum.with_index(expected, 1) do
      row = "#comparison-row-#{n}"
      assert compare_text(html, row <> " > [data-line-number]") == Integer.to_string(n)

      assert html
             |> LazyHTML.from_document()
             |> LazyHTML.query(row <> " > [data-line-number]")
             |> LazyHTML.attribute("class")
             |> length() == 1

      assert compare_text(html, row <> " > #comparison-row-#{n}-left") =~ left
      assert compare_text(html, row <> " > #comparison-row-#{n}-right") =~ right
    end
  end

  describe "issue 1343: compare page lines up conversations by line" do
    test "1. each row pairs the Left and Right lines with the same number", %{conn: conn} do
      round = equal_round(conn)
      {:ok, view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")

      assert_equal_rows(html)
      assert has_element?(view, "#comparison-row-3", "Left line three.")
      assert has_element?(view, "#comparison-row-3", "Right line three.")
    end

    test "2. rows continue to the longer conversation and leave the other cell empty",
         %{conn: conn} do
      round =
        round_with_lines(
          conn,
          ["Alpha first.", "Alpha second.", "Alpha third.", "Alpha fourth."],
          ["Beta first.", "Beta second."]
        )

      {:ok, view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
      doc = LazyHTML.from_document(html)

      assert doc |> LazyHTML.query("#comparison-rows > li") |> LazyHTML.attribute("id") ==
               Enum.map(1..4, &"comparison-row-#{&1}")

      assert has_element?(view, "#comparison-row-3-left", "Alpha third.")
      assert has_element?(view, "#comparison-row-4-left", "Alpha fourth.")

      for n <- 3..4 do
        assert [{"div", _attrs, children}] =
                 doc |> LazyHTML.query("#comparison-row-#{n}-right") |> LazyHTML.to_tree()

        assert Enum.all?(children, &(is_binary(&1) and String.trim(&1) == ""))
      end
    end

    test "3. a ready round uses Left and Right and keeps the setups hidden", %{conn: conn} do
      round = equal_round(conn)
      {:ok, view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
      text = layout_text(html)

      assert has_element?(view, "#comparison-left-heading", "Left")
      assert has_element?(view, "#comparison-right-heading", "Right")
      assert has_element?(view, "#pick-left", "Left is more human and engaging")
      assert has_element?(view, "#pick-right", "Right is more human and engaging")
      refute html =~ ~r/\b(Top|Bottom)\b/

      for hidden <- [
            "RowsSetupAlpha",
            "RowsSetupBeta",
            "RowsGoalAlpha",
            "RowsGoalBeta",
            "RowsDirectionAlpha",
            "RowsDirectionBeta",
            "Hidden judge reason for rows.",
            "Automatic score:",
            "4 / 5",
            "Cost (USD)",
            "Winner",
            "Open full conversation"
          ] do
        refute html =~ hidden
      end

      refute text =~ "Setup:"
      refute has_element?(view, "#comparison-details")
    end

    test "4. picking Left shows both details above the aligned rows", %{conn: conn} do
      round = equal_round(conn)
      {:ok, view, _html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")
      clicked = view |> element("#pick-left") |> render_click()
      assert clicked =~ "RowsSetupAlpha"

      {:ok, compared_view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")

      for {side, conversation} <- [
            {"left", round.left_conversation},
            {"right", round.right_conversation}
          ] do
        details = compare_text(html, "#comparison-details > #comparison-#{side}")
        assert details =~ "Setup: #{conversation.setup_version.name}"
        assert details =~ conversation.setups["a"]["goal"]
        assert details =~ conversation.setups["a"]["direction"]
        assert details =~ "Automatic score: 4 / 5"
        assert details =~ "Cost (USD)"
        assert details =~ "Code version:"

        assert has_element?(
                 view,
                 ~s(#comparison-#{side} a[href="/admin/play/conversations/#{conversation.id}"]),
                 "Open full conversation"
               )
      end

      assert has_element?(compared_view, "#comparison-details #comparison-left", "Winner")
      refute has_element?(compared_view, "#comparison-details #comparison-right", "Winner")

      doc = LazyHTML.from_document(html)

      assert doc
             |> LazyHTML.query("#comparison-details > section")
             |> LazyHTML.attribute("id") == ["comparison-left", "comparison-right"]

      assert doc
             |> LazyHTML.query("#comparison > #comparison-details ~ #comparison-rows")
             |> LazyHTML.attribute("id") == ["comparison-rows"]

      [details_class] =
        doc |> LazyHTML.query("#comparison-details") |> LazyHTML.attribute("class")

      assert details_class =~ "grid-cols-1"
      assert details_class =~ "md:grid-cols-2"

      assert_equal_rows(html)
    end
  end

  @price_words ~w(zero one two three four five six seven eight nine ten eleven twelve
                  thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty)

  describe "issue 1344: compare page flags prices against offers" do
    test "1. row 2 flags the wrong price on Right and accepts the correct price in words on Left",
         %{conn: conn} do
      %{characters: characters, first: first} = fact_check_offers()
      price = first["price_copper"]
      wrong = price + 1

      round =
        round_with_lines(
          conn,
          ["Good evening.", "#{first["name"]} costs #{Enum.at(@price_words, price)} copper."],
          ["Good evening.", "#{first["name"]} costs #{wrong} copper."],
          characters
        )

      {:ok, view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")

      assert doc_ids(html, "#comparison-headings > h3") == [
               "comparison-left-heading",
               "comparison-right-heading",
               "comparison-fact-check-heading"
             ]

      assert doc_ids(html, "#comparison-row-2 > div") == [
               "comparison-row-2-left",
               "comparison-row-2-right",
               "comparison-row-2-fact-check"
             ]

      expected =
        "Right: Says #{String.downcase(first["name"])} costs #{TalesForge.World.money(wrong)}; " <>
          "offer is #{TalesForge.World.money(price)}."

      assert compare_text(html, "#comparison-row-2-fact-check p:not(.md\\:hidden)") == expected
      assert has_element?(view, "#comparison-row-2-fact-check .md\\:hidden", "Fact check")
      refute compare_text(html, "#comparison-row-2-fact-check") =~ "Left:"
      assert_empty_fact_check(html, 1)
    end

    test "2. lines without an amount or without an offer have empty Fact check cells", %{
      conn: conn
    } do
      %{characters: characters} = fact_check_offers()

      round =
        round_with_lines(
          conn,
          ["I'll bring you a bowl.", "Two coppers, friend.", "Good evening."],
          ["Good evening.", "Good evening.", "I'll bring you a bowl."],
          characters
        )

      {:ok, _view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")

      for n <- 1..3, do: assert_empty_fact_check(html, n)
    end

    test "3. one amount for two offers flags only the different price and keeps setups hidden",
         %{conn: conn} do
      %{characters: characters, first: first, second: second} = fact_check_offers()
      price = first["price_copper"]
      sentence = "#{first["name"]} and #{second["name"]} cost #{price} copper."

      round =
        round_with_lines(
          conn,
          [sentence],
          ["Good evening."],
          characters
        )

      {:ok, view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")

      expected =
        "Left: Says #{String.downcase(second["name"])} costs #{TalesForge.World.money(price)}; " <>
          "offer is #{TalesForge.World.money(second["price_copper"])}."

      flags =
        html
        |> LazyHTML.from_document()
        |> LazyHTML.query("#comparison-row-1-fact-check p:not(.md\\:hidden)")
        |> Enum.map(&(LazyHTML.text(&1) |> String.trim()))

      assert flags == [expected]
      assert has_element?(view, "#pick-left")
      refute html =~ "RowsSetupAlpha"
      refute html =~ "RowsSetupBeta"
      refute has_element?(view, "#comparison-details")
    end
  end

  describe "issue 1347: compare page shows Corrected: for guard-replaced prices" do
    test "a wrong price replaced by the guard shows Corrected with the wrong and offer prices",
         %{conn: conn} do
      %{characters: [buyer_id, seller_id], first: offer} = fact_check_offers()
      price = offer["price_copper"]
      wrong = price + 3
      correct_money = TalesForge.World.money(price)
      wrong_money = TalesForge.World.money(wrong)
      wrong_line = "#{offer["name"]} for #{wrong_money}."

      stub_llm(fn _kind, user ->
        cond do
          judge_call?(user) -> judge(4)
          user =~ "RowsSetupWrong" -> line(wrong_line, true)
          true -> line("#{offer["name"]} for #{correct_money}.", true)
        end
      end)

      {_, result} =
        start_round(conn, seller_id, buyer_id, %{
          "version_a" => "new",
          "version_a_name" => "GuardedA",
          "version_a_goal_a" => "RowsSetupWrong",
          "version_a_goal_b" => "Listen",
          "version_b" => "new",
          "version_b_name" => "GuardedB",
          "version_b_goal_a" => "RowsSetupRight",
          "version_b_goal_b" => "Listen"
        })

      round = started_round_id(result) |> await_round()
      assert round.status == "ready"

      guarded =
        Enum.find([round.left_conversation, round.right_conversation], fn c ->
          c.setups["a"]["goal"] == "RowsSetupWrong"
        end)

      assert [stored] = guarded.lines
      assert stored["original"] == wrong_line
      assert stored["text"] =~ correct_money

      {:ok, _view, html} = live(conn, ~p"/admin/play/conversations/rounds/#{round.id}")

      flag = compare_text(html, "#comparison-row-1-fact-check p:not(.md\\:hidden)")
      assert String.starts_with?(flag, "Corrected:")
      assert flag =~ wrong_money
      assert flag =~ correct_money
    end
  end

  defp fact_check_offers do
    characters =
      for id <- AdventureIds.character_ids(),
          character = AdventureIds.character(id),
          do: character

    listener = Enum.find(characters, &(List.wrap(&1["stock"]) == []))

    candidates =
      for merchant <- characters,
          first <- List.wrap(merchant["stock"]),
          second <- List.wrap(merchant["stock"]),
          first["price_copper"] in 1..20,
          first["price_copper"] != second["price_copper"],
          MapSet.disjoint?(offer_words(first), offer_words(second)),
          Enum.all?(merchant["stock"], fn other ->
            other in [first, second] or
              MapSet.disjoint?(
                offer_words(other),
                MapSet.union(offer_words(first), offer_words(second))
              )
          end),
          do: %{characters: [listener["id"], merchant["id"]], first: first, second: second}

    assert [selected | _] = candidates
    selected
  end

  defp offer_words(offer) do
    text = String.downcase("#{offer["name"]} #{offer["id"]}")

    ~r/[\p{L}\p{N}]+/u
    |> Regex.scan(text)
    |> List.flatten()
    |> Enum.reject(&(&1 in ~w(a an the of and)))
    |> MapSet.new()
  end

  defp doc_ids(html, selector) do
    html |> LazyHTML.from_document() |> LazyHTML.query(selector) |> LazyHTML.attribute("id")
  end

  defp assert_empty_fact_check(html, n) do
    assert [{"div", _attrs, children}] =
             html
             |> LazyHTML.from_document()
             |> LazyHTML.query("#comparison-row-#{n} > #comparison-row-#{n}-fact-check")
             |> LazyHTML.to_tree()

    assert Enum.all?(children, &(is_binary(&1) and String.trim(&1) == ""))
  end

  defp layout_text(html) do
    html |> LazyHTML.from_document() |> LazyHTML.text()
  end
end
