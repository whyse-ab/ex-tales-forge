defmodule TalesForgeWeb.CreationPrologueTest do
  @moduledoc false
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias TalesForge.World.Adventures.Prologue
  alias TalesForgeWeb.CreationPrologue

  defp html(adventure_id) do
    {:ok, prologue} = Prologue.fetch(adventure_id)
    render_component(&CreationPrologue.page/1, prologue: prologue)
  end

  test "the Swords of Tin Valley page has the title, the body, the initial Y and Turn the page" do
    page = html("tin_valley")

    assert page =~ "Swords of Tin Valley"
    assert page =~ "The prologue"
    assert page =~ "You were the last one Elin Harrow hired."
    assert page =~ "her mother, **Marit Harrow**."
    assert page =~ "Valley Inn"
    assert page =~ ">Y</p>"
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
    assert page =~ ">T</p>"
    assert page =~ "Turn the page"
    refute page =~ "Tin Valley"
    refute page =~ "ledger"
    refute page =~ "theft"
  end

  test "a missing or unsafe prologue is not rendered; the packs themselves fetch" do
    assert Prologue.fetch("tin_valley") != :none
    assert Prologue.fetch("crossroads_ledger") != :none
    assert Prologue.fetch("zz_no_such_pack") == :none
  end
end
