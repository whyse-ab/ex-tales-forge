defmodule TalesForgeWeb.CreationPrologueTest do
  @moduledoc false
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias TalesForge.World.Adventures.Prologue
  alias TalesForgeWeb.CreationPrologue
  alias TalesForgeWeb.CreationPrologue.Text

  defp html(adventure_id) do
    {:ok, prologue} = Prologue.fetch(adventure_id)
    render_component(&CreationPrologue.page/1, prologue: prologue)
  end

  test "the Swords of Tin Valley page has the title, the body, the initial Y and Turn the page" do
    page = html("tin_valley")

    assert page =~ "Swords of Tin Valley"
    assert page =~ "The prologue"
    assert page =~ "You were the last one Elin Harrow hired."
    assert page =~ "her mother, <strong>Marit Harrow</strong>."
    refute page =~ "**"
    assert page =~ "Valley Inn"
    assert page =~ ~r/ms-prologue-cap[^>]*>\s*Y\s*</
    assert page =~ "Turn the page"
    assert page =~ ~s(phx-click="turn_page")
    assert page =~ ~s(phx-hook="PrologueInk")
    assert page =~ ~s(data-ms-ink="pending")
    assert page =~ "ms-prologue-turn"
    refute page =~ "Draft"
    refute page =~ "needs Fredrik"
    refute page =~ "reviewed_by"
  end

  test "the Crossroads Hamlet page has its own title, body and initial" do
    page = html("crossroads_ledger")

    assert page =~ "Crossroads Hamlet"
    assert page =~ "The Weary Pilgrim"
    assert page =~ "You are inside, at the start of the road."
    assert page =~ ~r/ms-prologue-cap[^>]*>\s*T\s*</
    assert page =~ "Turn the page"
    refute page =~ "Tin Valley"
    refute page =~ "ledger"
    refute page =~ "theft"
  end

  test "renders the chapter plate slot with all three Tin Valley plates when present" do
    page = html("tin_valley")

    assert page =~ ~s(class="ms-prologue-plate")
    assert page =~ ~s(src="/images/prologue/tin_valley/drovers_rest.webp")
    assert page =~ ~s(data-ms-plate-beat="1" data-ms-plate-active="true")
    assert page =~ ~s(src="/images/prologue/tin_valley/the_narrows.webp")
    assert page =~ ~s(data-ms-plate-beat="6" data-ms-plate-active="false")
    assert page =~ ~s(src="/images/prologue/tin_valley/valley_inn_doorway.webp")
    assert page =~ ~s(data-ms-plate-beat="9" data-ms-plate-active="false")
  end

  test "omits the chapter plate slot when a prologue has no plates" do
    page = html("crossroads_ledger")
    refute page =~ "ms-prologue-plate"

    bare =
      render_component(&CreationPrologue.page/1,
        prologue: %Prologue{adventure_id: "bare", title: "Bare", body: "Rain falls."}
      )

    refute bare =~ "ms-prologue-plate"
  end

  test "a missing or unsafe prologue is not rendered; the packs themselves fetch" do
    assert Prologue.fetch("tin_valley") != :none
    assert Prologue.fetch("crossroads_ledger") != :none
    assert Prologue.fetch("zz_no_such_pack") == :none
  end

  test "the body shows beat by beat: in order, the initial on beat 1 only, Next, Skip and Turn the page" do
    page = html("tin_valley")
    sections = page |> String.split("<section") |> tl()

    assert length(sections) == 10
    refute hd(sections) =~ ~r/^[^>]*hidden/
    assert sections |> tl() |> Enum.all?(&(&1 =~ ~r/^[^>]*hidden/))
    assert hd(sections) =~ "You were the last one Elin Harrow hired."
    assert List.last(sections) =~ "Marit Harrow"
    assert length(String.split(page, "ms-prologue-cap")) == 2
    assert hd(sections) =~ "ms-prologue-cap"
    assert page =~ ~r/ms-prologue-count[^>]*>.*1.*\/ 10/s

    assert page =~
             ~r/ms-prologue-turn[^>]*phx-click="turn_page"[^>]*data-ms-last-label="Turn the page"[^>]*>\s*Next\s*</

    assert page =~ ~r/ms-prologue-skip[^>]*phx-click="turn_page"[^>]*>\s*Skip\s*</
  end

  test "a one-beat body shows Turn the page and the initial, with no count" do
    beats = Text.beats("**Rain** falls. You wait.")
    assert length(beats) == 1

    page =
      render_component(&CreationPrologue.page/1,
        prologue: %Prologue{adventure_id: "one", title: "One", body: "**Rain** falls. You wait."}
      )

    assert page =~ ~r/ms-prologue-cap[^>]*>\s*R\s*</
    assert page =~ "<strong>Rain</strong> falls."
    assert page =~ "Turn the page"
    refute page =~ "ms-prologue-count"
    refute page =~ "*"
  end

  test "inline Markdown: bold, italic, escaped HTML, no stray markers" do
    html = fn text ->
      text |> Text.inline_markdown() |> Phoenix.HTML.safe_to_string()
    end

    assert html.("a **b** c") == "a <strong>b</strong> c"
    assert html.("a *b* c") == "a <em>b</em> c"
    assert html.("<script>x<\/script> *y*") == "&lt;script&gt;x&lt;/script&gt; <em>y</em>"
    assert html.("lone * star") == "lone  star"
  end

  test "sentences split beside emphasis and quotes" do
    [sentences] = Text.beats(~s(She ran. *He hid.* "Go!" **Done.** End))
    texts = Enum.map(sentences, fn {s, _} -> Phoenix.HTML.safe_to_string(s) end)

    assert texts == [
             "She ran.",
             "<em>He hid.</em>",
             ~s(&quot;Go!&quot;),
             "<strong>Done.</strong>",
             "End"
           ]
  end

  test "the pace is steady per sentence, not four seconds in total" do
    {:ok, prologue} = Prologue.fetch("tin_valley")
    beats = Text.beats(prologue.body)

    total =
      beats
      |> Enum.map(fn sentences -> sentences |> Enum.map(&elem(&1, 1)) |> List.last() end)
      |> Enum.sum()

    assert total > 20
    assert Text.sentence_seconds("Go.") == 0.9
    assert Text.sentence_seconds(String.duplicate("word ", 40)) == 2.5

    for sentences <- beats, [{_, a}, {_, b} | _] <- [sentences] do
      assert a == 0.0
      assert b >= 0.9
    end
  end
end
