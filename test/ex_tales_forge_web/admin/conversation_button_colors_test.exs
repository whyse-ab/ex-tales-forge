defmodule TalesForgeWeb.AdminLive.ConversationButtonColorsTest do
  # Regression test for issue #1330: admin Conversations buttons must use
  # paper color variables that the stylesheet defines.
  # async: false - background runs and the LLM stub share state
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import TalesForge.PlaytestHelpers

  alias TalesForge.AdventureIds
  alias TalesForge.Ops.Conversations

  @css_path "assets/css/app.css"
  @min_contrast 4.5

  setup %{conn: conn} do
    on_exit(fn ->
      for pid <- Task.Supervisor.children(TalesForge.Ops.Conversations.Supervisor),
          do: Task.Supervisor.terminate_child(TalesForge.Ops.Conversations.Supervisor, pid)

      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
      Application.delete_env(:ex_tales_forge, :ai_spend_caps)
    end)

    [a, b | _] = AdventureIds.character_ids()
    {:ok, conn: log_in_admin(conn), a: a, b: b}
  end

  defp line(text), do: {:raw, Jason.encode!(%{"narrative" => text, "ends_talk" => true})}

  defp judge(score), do: {:raw, Jason.encode!(%{"score" => score, "reason" => "Natural."})}

  defp judge_call?(user), do: String.starts_with?(user, "Conversation lines:")

  defp start_round(conn, a, b) do
    {:ok, view, _html} = live(conn, ~p"/admin/play/conversations")

    params = %{
      "adventure_id" => AdventureIds.adventure_id(),
      "character_a" => a,
      "character_b" => b,
      "version_a" => "new",
      "version_a_name" => "ColorsA",
      "version_b" => "new",
      "version_b_name" => "ColorsB"
    }

    view |> form("#round-form") |> render_change(%{"round" => params})

    {:error, {:live_redirect, %{to: to}}} =
      view |> form("#round-form") |> render_submit(%{"round" => params})

    "/admin/play/conversations/rounds/" <> id = to

    wait_until(fn ->
      r = Conversations.get_round(id)
      r != nil and r.status != "running"
    end)

    wait_until(fn -> Task.Supervisor.children(TalesForge.Ops.Conversations.Supervisor) == [] end)
    id
  end

  # Returns the class of one rendered element.
  defp class_of(html, selector) do
    [class] =
      html |> LazyHTML.from_document() |> LazyHTML.query(selector) |> LazyHTML.attribute("class")

    class
  end

  # Returns every paper color variable that the rendered elements use.
  defp paper_vars(html) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query("[class]")
    |> LazyHTML.attribute("class")
    |> Enum.flat_map(fn class ->
      ~r/var\((--paper[a-z0-9-]*)\)/ |> Regex.scan(class) |> Enum.map(&Enum.at(&1, 1))
    end)
    |> Enum.uniq()
  end

  # Returns the paper color variables that the stylesheet defines.
  defp defined_vars(css) do
    ~r/(--paper[a-z0-9-]*)\s*:/ |> Regex.scan(css) |> Enum.map(&Enum.at(&1, 1)) |> Enum.uniq()
  end

  # Returns the declarations of the first CSS block with this selector.
  defp block(css, selector) do
    [_, body] = Regex.run(~r/#{Regex.escape(selector)}\s*\{([^}]*)\}/, css)
    body
  end

  defp declarations(body) do
    ~r/(--paper[a-z0-9-]*)\s*:\s*([^;]+);/
    |> Regex.scan(body)
    |> Map.new(fn [_, name, value] -> {name, String.trim(value)} end)
  end

  defp palettes(css) do
    light = declarations(block(css, ":root"))

    dark =
      Map.merge(
        light,
        declarations(block(css, ~s|:root[data-theme="dark"]:has(.paper-themed)|))
      )

    %{"light" => light, "dark admin" => dark}
  end

  # Finds the paper variable in a class for one Tailwind prefix, for example "text-".
  defp var_for(class, prefix) do
    [_, name] = Regex.run(~r/(?:^|\s)#{prefix}\[var\((--paper[a-z0-9-]*)\)\]/, class)
    name
  end

  defp luminance("#" <> hex) do
    [r, g, b] =
      for i <- [0, 2, 4] do
        c = hex |> String.slice(i, 2) |> String.to_integer(16) |> Kernel./(255)
        if c <= 0.04045, do: c / 12.92, else: :math.pow((c + 0.055) / 1.055, 2.4)
      end

    0.2126 * r + 0.7152 * g + 0.0722 * b
  end

  defp contrast(color_a, color_b) do
    [hi, lo] = Enum.sort([luminance(color_a), luminance(color_b)], :desc)
    (hi + 0.05) / (lo + 0.05)
  end

  defp assert_readable(html, selector, palettes) do
    class = class_of(html, selector)
    text = var_for(class, "text-")
    bg = var_for(class, "bg-")
    assert text == "--paper-bg", "#{selector} text uses #{text}"
    assert bg == "--paper-ink", "#{selector} background uses #{bg}"

    for {name, palette} <- palettes do
      ratio = contrast(Map.fetch!(palette, text), Map.fetch!(palette, bg))

      assert ratio >= @min_contrast,
             "#{selector} contrast in #{name} mode is #{Float.round(ratio, 2)}:1"
    end
  end

  test "admin Conversations buttons and labels use defined, readable paper colors", %{
    conn: conn,
    a: a,
    b: b
  } do
    stub_llm(fn _kind, user ->
      if judge_call?(user), do: judge(4), else: line("Hello.")
    end)

    css = File.read!(@css_path)
    defined = defined_vars(css)
    palettes = palettes(css)
    refute "--paper" in defined

    # 1. The Conversations page.
    {:ok, _view, index_html} = live(conn, ~p"/admin/play/conversations")
    assert index_html =~ "Start round"
    assert index_html =~ "Start conversation"

    # 2. A comparison round that is ready.
    round_id = start_round(conn, a, b)
    {:ok, view, ready_html} = live(conn, ~p"/admin/play/conversations/rounds/#{round_id}")
    assert has_element?(view, "#pick-left", "Left is more human and engaging")
    assert has_element?(view, "#pick-right", "Right is more human and engaging")
    both_bad_before = class_of(ready_html, "#pick-both-bad")
    assert both_bad_before =~ "text-[var(--paper-ink)]"

    # 3. The admin picks a winner.
    chosen_html = view |> element("#pick-left") |> render_click()
    assert chosen_html =~ "Winner"
    assert has_element?(view, "#next-round-winner", "Next round with the winner")

    # Every paper color variable on the rendered pages is defined.
    for html <- [index_html, ready_html, chosen_html] do
      used = paper_vars(html)
      assert used != []
      missing = used -- defined
      assert missing == [], "undefined paper color variables: #{inspect(missing)}"
    end

    # The buttons and the Winner label are readable in light and dark mode.
    assert_readable(index_html, "#start-round", palettes)
    assert_readable(index_html, "#start-conversation", palettes)
    assert_readable(ready_html, "#pick-left", palettes)
    assert_readable(ready_html, "#pick-right", palettes)
    assert_readable(chosen_html, "#next-round-winner", palettes)

    winner_classes =
      chosen_html
      |> LazyHTML.from_document()
      |> LazyHTML.query("span")
      |> Enum.filter(&(&1 |> LazyHTML.text() |> String.trim() == "Winner"))
      |> Enum.flat_map(&LazyHTML.attribute(&1, "class"))

    assert [winner_class] = winner_classes
    assert winner_class =~ "text-[var(--paper-bg)]"
    assert winner_class =~ "bg-[var(--paper-ink)]"

    for {_name, palette} <- palettes do
      ratio = contrast(palette["--paper-bg"], palette["--paper-ink"])
      assert ratio >= @min_contrast
    end
  end
end
