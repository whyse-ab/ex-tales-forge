defmodule TalesForgeWeb.ManuscriptCssTest do
  @moduledoc """
  The Living Manuscript skin must not leak: every rule in
  `assets/css/manuscript.css`, `creation_page.css`, `home.css` and `error_page.css` starts with
  `.ui-manuscript` (the class the play page gets only when the skin is on),
  and app.css, which every page loads, never mentions the class. A new slice
  that adds a loose rule, or puts one into app.css, fails here.

  It also holds the creation page's layout contract for a phone (390x844)
  and a laptop (1280): the forced dark room, the 44px controls, the dock
  sticky in the flow with a GM line of at most three lines, and the page with
  the sticky GM column from 64rem.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)
  @manuscript Path.join(@root, "assets/css/manuscript.css")
  @creation Path.join(@root, "assets/css/creation_page.css")
  @home Path.join(@root, "assets/css/home.css")
  @error Path.join(@root, "assets/css/error_page.css")
  @app Path.join(@root, "assets/css/app.css")
  @fonts Path.join(@root, "priv/static/fonts")

  test "every selector in manuscript.css starts with .ui-manuscript" do
    selectors = @manuscript |> File.read!() |> strip_comments() |> blocks() |> selectors()

    # Guards the reader itself: an empty result would pass the check below.
    assert ".ui-manuscript .play-panel" in selectors
    assert ".ui-manuscript:where([data-theme=\"dark\"] *)" in selectors

    loose = Enum.reject(selectors, &String.starts_with?(&1, ".ui-manuscript"))
    assert loose == [], "rules outside .ui-manuscript: #{inspect(loose)}"
  end

  test "every selector in creation_page.css starts with .ui-manuscript" do
    selectors = @creation |> File.read!() |> strip_comments() |> blocks() |> selectors()

    assert ".ui-manuscript .ms-creation-foot" in selectors

    loose = Enum.reject(selectors, &String.starts_with?(&1, ".ui-manuscript"))
    assert loose == [], "rules outside .ui-manuscript: #{inspect(loose)}"
  end

  test "every selector in home.css starts with .ui-manuscript" do
    selectors = @home |> File.read!() |> strip_comments() |> blocks() |> selectors()

    assert ".ui-manuscript .ms-home-folio" in selectors

    loose = Enum.reject(selectors, &String.starts_with?(&1, ".ui-manuscript"))
    assert loose == [], "rules outside .ui-manuscript: #{inspect(loose)}"
  end

  test "every selector in error_page.css starts with .ui-manuscript" do
    selectors = @error |> File.read!() |> strip_comments() |> blocks() |> selectors()

    assert ".ui-manuscript .ms-error-card" in selectors

    loose = Enum.reject(selectors, &String.starts_with?(&1, ".ui-manuscript"))
    assert loose == [], "rules outside .ui-manuscript: #{inspect(loose)}"
  end

  describe "the creation page layout (390x844 phone, 1280 laptop)" do
    @laptop "@media (width >= 64rem)"

    @phone "@media (width < 64rem)"

    test "a phone: one scrolling column in the dark room, and a sticky dock" do
      # One scroller, the play shell: the page is not a second one (#749 live
      # check: a nested scroller let the foot float over the page on iOS).
      page = rule(@creation, ".ui-manuscript .ms-creation-page")
      assert page["flex-direction"] == "column" and page["overflow-y"] == nil
      assert rule(@creation, ".ui-manuscript .ms-creation")["flex"] == "1 0 auto"

      # Always the dark room, whatever the browser prefers (like the front door).
      room = rule(@creation, ".ui-manuscript.ms-creation-room")
      assert room["--ms-room-ink"] == "#e9e1cf" and room["--ms-room-gold"] == "#d4b06a"

      # Abspos descendants stay in the shell, so the document is not a
      # second scroller (#749, the 390x508 keyboard probe).
      assert rule(@creation, ".ui-manuscript.ms-creation-room.play-shell")["position"] ==
               "relative"

      # Opaque, clear of the home bar, and sticky in the flow (not fixed), so it
      # takes its own room and the keyboard pushes it up with the input.
      foot = rule(@creation, ".ui-manuscript .ms-creation-foot")
      assert foot["position"] == "sticky" and foot["bottom"] == "0"
      assert foot["background"] == "#0c0f14"
      assert foot["padding"] =~ "env(safe-area-inset-bottom)"

      # The latest GM line once (in the dock), at most three lines.
      assert rule(@creation, ".ui-manuscript .ms-creation-story [data-latest]", @phone) == %{
               "display" => "none"
             }

      assert rule(@creation, ".ui-manuscript .ms-creation-latest-line")["-webkit-line-clamp"] ==
               "3"

      # At least 16px, so iOS Safari does not zoom in on the input.
      assert rule(@creation, ~s(.ui-manuscript .ms-creation-quill input[name="line"]))[
               "font-size"
             ] == "max(1rem, 16px)"

      # Nothing outside the laptop query is wider than a 390px phone.
      for {prelude, body} <- top_level(@creation),
          {prop, value} <- body,
          prop in ["width", "min-width"],
          [_, rem] <- [Regex.run(~r/^([\d.]+)rem$/, value)] do
        assert elem(Float.parse(rem), 0) <= 24.375, "#{prelude} is wider than a phone"
      end
    end

    test "every creation control is at least 44px (--ms-tap)" do
      for selector <- [
            ".ui-manuscript .ms-part-button",
            ".ui-manuscript .ms-part-edit",
            ".ui-manuscript .ms-word",
            ".ui-manuscript .ms-row"
          ] do
        rule = rule(@creation, selector)
        assert rule["min-height"] == "var(--ms-tap)", selector
        assert rule["min-width"] == "var(--ms-tap)" or rule["width"] == "100%", selector
      end

      assert rule(@creation, ".ui-manuscript .ms-needed a")["min-height"] == "var(--ms-tap)"

      send = rule(@creation, ".ui-manuscript .ms-creation-send")
      assert send["width"] == "var(--ms-tap)" and send["height"] == "var(--ms-tap)"

      fields = rule(@creation, ".ui-manuscript .ms-edit-field :is(input, textarea)")
      assert fields["min-height"] == "var(--ms-tap)"

      cross = rule(@creation, ".ui-manuscript .ms-edit-cancel")
      assert cross["width"] == "var(--ms-tap)" and cross["height"] == "var(--ms-tap)"

      assert rule(@creation, ".ui-manuscript .ms-creation-begin")["min-height"] == "3rem"

      assert rule(@creation, ~s(.ui-manuscript .ms-creation-quill input[name="line"]))[
               "min-height"
             ] == "var(--ms-tap)"
    end

    test "the sheet's slider: a 44px thumb and 44px - and +, and only the thumb stops page scroll" do
      for selector <- [".ui-manuscript .ms-slider-thumb", ".ui-manuscript .ms-scale-nudge"] do
        rule = rule(@manuscript, selector)
        assert rule["width"] == "var(--ms-tap)" and rule["height"] == "var(--ms-tap)", selector
      end

      assert rule(@manuscript, ".ui-manuscript .ms-slider-track")["height"] == "var(--ms-tap)"
      assert rule(@manuscript, ".ui-manuscript .ms-slider-thumb")["touch-action"] == "none"
      assert rule(@manuscript, ".ui-manuscript .ms-slider-track")["touch-action"] == nil
    end

    test "a laptop: the page, with the talk and the dock in a sticky GM column" do
      page = rule(@creation, ".ui-manuscript .ms-creation-page", @laptop)
      assert page["display"] == "grid"
      assert page["grid-template-columns"] == "minmax(0, 1fr) 22rem"

      assert rule(@creation, ".ui-manuscript .ms-creation-side", @laptop)["position"] == "sticky"

      assert rule(@creation, ".ui-manuscript .ms-creation-foot", @laptop)["position"] == "static"

      assert rule(@creation, ".ui-manuscript .ms-creation-latest-line", @laptop)["display"] ==
               "none"
    end
  end

  test "a laptop: the two book pages share one width, and the book is in the centre (#1019)" do
    laptop = "@media (width >= 64rem)"
    book = rule(@manuscript, ".ui-manuscript #play-book", laptop)
    assert book["--ms-page"] == "84ch"
    assert book["padding"] == "1rem 3.5rem"

    for page <- [".ui-manuscript #story-column", ".ui-manuscript #play-sheet"] do
      rule = rule(@manuscript, page, laptop)
      assert rule["flex"] == "0 1 var(--ms-page)", page
      assert rule["max-width"] == "var(--ms-page)", page
    end
  end

  test "the reader sees a loose rule, a loose list item and a bare at-rule" do
    css =
      ".ui-manuscript a, :is(b, c) { color: red } @media (min-width: 1px) { p { x: y } } @keyframes spin { to { x: y } }"

    assert css |> blocks() |> selectors() == [
             ".ui-manuscript a",
             ":is(b, c)",
             "p",
             "@keyframes spin"
           ]
  end

  test "the reader unwraps @layer the same way it unwraps @media" do
    css = "@layer base { .ui-manuscript a { color: red } p { x: y } }"

    assert css |> blocks() |> selectors() == [
             ".ui-manuscript a",
             "p"
           ]
  end

  test "every font is self-hosted, swaps and exists" do
    css = @manuscript |> File.read!() |> strip_comments()

    refute css =~ ~r{https?://}
    refute css =~ "googleapis"

    faces = for {"@font-face", body} <- blocks(css), do: body
    assert length(faces) == 3

    for body <- faces do
      assert body =~ "font-display: swap"
      [_, file] = Regex.run(~r{url\("/fonts/([^"/]+\.woff2)"\)}, body)
      assert File.regular?(Path.join(@fonts, file))
    end

    for licence <- ["OFL-EBGaramond.txt", "OFL-CormorantSC.txt"] do
      assert File.read!(Path.join(@fonts, licence)) =~ "SIL OPEN FONT LICENSE"
    end
  end

  test "app.css imports the skin and never names its class" do
    css = File.read!(@app)

    assert css =~ ~s(@import "./manuscript.css";)
    assert css =~ ~s(@import "./creation_page.css";)
    assert css =~ ~s(@import "./home.css";)
    assert css =~ ~s(@import "./error_page.css";)
    refute css |> strip_comments() |> String.contains?("ui-manuscript")
  end

  # A small CSS reader: the top-level `prelude { body }` blocks, @media
  # unwrapped, and the selector lists split on commas outside parentheses.

  defp strip_comments(css), do: Regex.replace(~r{/\*.*?\*/}s, css, "")

  defp blocks(css), do: parse(String.trim(css), [])

  # The declarations of the block whose selector list has `selector`, at the
  # top level or inside the `media` block.
  defp rule(file, selector, media \\ nil) do
    css = file |> File.read!() |> strip_comments()
    scope = if media, do: css |> blocks() |> List.keyfind!(media, 0) |> elem(1), else: css

    Enum.find_value(declared(scope), fn {prelude, body} ->
      selector in split_list(prelude, 0, "", []) && body
    end) || flunk("no rule for #{selector} #{media}")
  end

  defp top_level(file),
    do: file |> File.read!() |> strip_comments() |> declared()

  defp declared(css) do
    for {prelude, body} <- blocks(css),
        not String.starts_with?(prelude, "@"),
        do: {prelude, declarations(body)}
  end

  defp declarations(body) do
    for decl <- String.split(body, ";"),
        [prop, value] <- [String.split(decl, ":", parts: 2)],
        into: %{},
        do: {String.trim(prop), String.trim(value)}
  end

  defp parse("", acc), do: Enum.reverse(acc)

  defp parse(css, acc) do
    [prelude, rest] = String.split(css, "{", parts: 2)
    {body, rest} = take_body(rest, 1, "")
    parse(String.trim(rest), [{String.trim(prelude), body} | acc])
  end

  defp take_body(<<"{", rest::binary>>, depth, acc), do: take_body(rest, depth + 1, acc <> "{")
  defp take_body(<<"}", rest::binary>>, 1, acc), do: {acc, rest}
  defp take_body(<<"}", rest::binary>>, depth, acc), do: take_body(rest, depth - 1, acc <> "}")

  defp take_body(<<char::utf8, rest::binary>>, depth, acc),
    do: take_body(rest, depth, acc <> <<char::utf8>>)

  defp selectors(blocks) do
    Enum.flat_map(blocks, fn
      {"@font-face", _body} -> []
      {"@keyframes ms-" <> _name, _body} -> []
      {"@media" <> _query, body} -> body |> blocks() |> selectors()
      {"@layer" <> _name, body} -> body |> blocks() |> selectors()
      {prelude, _body} -> split_list(prelude, 0, "", [])
    end)
  end

  defp split_list("", _depth, current, acc), do: Enum.reverse([String.trim(current) | acc])

  defp split_list(<<",", rest::binary>>, 0, current, acc),
    do: split_list(rest, 0, "", [String.trim(current) | acc])

  defp split_list(<<char::utf8, rest::binary>>, depth, current, acc) do
    depth =
      case char do
        ?( -> depth + 1
        ?) -> depth - 1
        _ -> depth
      end

    split_list(rest, depth, current <> <<char::utf8>>, acc)
  end

  test "the laptop book spread has printed-book margins and one text column (#1183)" do
    laptop = "@media (width >= 64rem)"
    phone = "@media (width < 64rem)"
    book = rule(@manuscript, ".ui-manuscript #play-book", laptop)

    assert book["--ms-page"] == "84ch"
    assert book["--ms-outer"] == "clamp(2.5rem, 15%, 4.5rem)"
    assert book["--ms-gutter"] == "clamp(1.5rem, 10%, 3rem)"
    assert book["--ms-top"] == "3.25rem"
    assert book["--ms-bottom"] == "3.75rem"

    assert rule(@manuscript, ".ui-manuscript #story-column > .play-panel", laptop)["padding"] ==
             "var(--ms-top) var(--ms-gutter) var(--ms-bottom) var(--ms-outer)"

    assert File.read!(@manuscript) =~
             "padding: var(--ms-top) var(--ms-outer) var(--ms-bottom) var(--ms-gutter);"

    for selector <- [
          ".ui-manuscript #story-column > .play-panel > div",
          ".ui-manuscript #story-scroll"
        ] do
      assert rule(@manuscript, selector, laptop)["padding-inline"] == "0", selector

      assert rule(@manuscript, selector, phone)["padding-inline"] ==
               "clamp(0.75rem, 3vw, 1.5rem)",
             selector
    end
  end
end
