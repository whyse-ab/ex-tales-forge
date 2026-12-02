defmodule TalesForgeWeb.ManuscriptCssTest do
  @moduledoc """
  The Living Manuscript skin must not leak: every rule in
  `assets/css/manuscript.css` starts with `.ui-manuscript` (the class the play
  page gets only when the skin is on), and app.css, which every page loads,
  never mentions the class. A new slice that adds a loose rule, or puts one
  into app.css, fails here.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)
  @manuscript Path.join(@root, "assets/css/manuscript.css")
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
    refute css |> strip_comments() |> String.contains?("ui-manuscript")
  end

  # A small CSS reader: the top-level `prelude { body }` blocks, @media
  # unwrapped, and the selector lists split on commas outside parentheses.

  defp strip_comments(css), do: Regex.replace(~r{/\*.*?\*/}s, css, "")

  defp blocks(css), do: parse(String.trim(css), [])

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
end
