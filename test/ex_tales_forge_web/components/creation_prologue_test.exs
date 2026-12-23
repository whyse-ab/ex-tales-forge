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

  test "the Swords of Tin Valley page has the title, the body, no boxed initial and Turn the page" do
    page = html("tin_valley")

    assert page =~ "Swords of Tin Valley"
    assert page =~ "The prologue"
    assert page =~ "You were the last one Elin Harrow hired."
    assert page =~ "her mother, <strong>Marit Harrow</strong>."
    refute page =~ "**"
    assert page =~ "Valley Inn"
    refute page =~ "ms-prologue-cap"
    assert page =~ "Turn the page"
    assert page =~ ~s(phx-click="turn_page")
    assert page =~ ~s(phx-hook="PrologueInk")
    refute page =~ "data-ms-ink"
    refute page =~ "--ms-ink-delay"
    assert page =~ "ms-prologue-turn"
    refute page =~ "Draft"
    refute page =~ "needs Fredrik"
    refute page =~ "reviewed_by"
  end

  test "the Crossroads Hamlet page has its own title and body" do
    page = html("crossroads_ledger")

    assert page =~ "Crossroads Hamlet"
    assert page =~ "The Weary Pilgrim"
    assert page =~ "You are inside, at the start of the road."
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

  test "the body shows beat by beat: in order, no boxed initial, Next, Skip and Turn the page" do
    page = html("tin_valley")
    sections = page |> String.split("<section") |> tl()

    assert length(sections) == 10
    refute hd(sections) =~ ~r/^[^>]*hidden/
    assert sections |> tl() |> Enum.all?(&(&1 =~ ~r/^[^>]*hidden/))
    assert hd(sections) =~ "You were the last one Elin Harrow hired."
    assert List.last(sections) =~ "Marit Harrow"
    refute page =~ "ms-prologue-cap"
    assert hd(sections) =~ ~r/ms-prologue-copy">\s*You were the last/
    assert page =~ ~r/ms-prologue-count[^>]*>.*1.*\/ 10/s

    assert page =~
             ~r/ms-prologue-turn[^>]*phx-click="turn_page"[^>]*data-ms-last-label="Turn the page"[^>]*>\s*Next\s*</

    assert page =~ ~r/ms-prologue-skip[^>]*phx-click="turn_page"[^>]*>\s*Skip\s*</
  end

  test "a one-beat body shows Turn the page, with no count" do
    beats = Text.beats("**Rain** falls. You wait.")
    assert length(beats) == 1

    page =
      render_component(&CreationPrologue.page/1,
        prologue: %Prologue{adventure_id: "one", title: "One", body: "**Rain** falls. You wait."}
      )

    refute page =~ "ms-prologue-cap"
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

  test "a five-beat prologue: each beat is one section, and shared plates sit outside the beats" do
    body = Enum.map_join(1..5, "\n\n", &"Beat **#{&1}** text.")

    plates = [
      %{beat: 1, url: "/images/prologue/tin_valley/drovers_rest.webp"},
      %{beat: 3, url: "/images/prologue/tin_valley/the_narrows.webp"},
      %{beat: 5, url: "/images/prologue/tin_valley/valley_inn_doorway.webp"}
    ]

    page =
      render_component(&CreationPrologue.page/1,
        prologue: %Prologue{adventure_id: "five", title: "Five", body: body, plates: plates}
      )

    [before_beats | sections] = String.split(page, "<section")

    assert length(sections) == 5
    assert page =~ ~r/ms-prologue-count[^>]*>.*1.*\/ 5/s
    assert before_beats =~ ~s(data-ms-plate-beat="1" data-ms-plate-active="true")
    assert before_beats =~ ~s(data-ms-plate-beat="3" data-ms-plate-active="false")
    refute Enum.any?(sections, &(&1 =~ "ms-prologue-plate"))

    for {section, n} <- Enum.with_index(sections, 1) do
      assert section =~ "Beat <strong>#{n}</strong> text."
    end

    assert length(Regex.scan(~r/<img/, page)) == 3
  end
end
