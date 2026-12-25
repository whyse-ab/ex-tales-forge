defmodule TalesForge.Scenario.HooksTest do
  @moduledoc "Hooks as a script of typed commands (#946). No Jev, no LLM."
  use TalesForge.DataCase, async: true

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Scenario

  @keeper Ids.keeper_id()
  @lead hd(Ids.character(@keeper)["hooks"])["id"]

  defp offered(s), do: for(%{payload: %{"fact" => "hook.offered"}} = r <- rows(s), do: r)

  test "Brenna offers the Osric lead once, and /ask hands the ask back" do
    s = new(:tin_valley)

    s = play(s, ["/leads"])
    assert_reply(s, "You have no leads yet.")
    assert_no_booking(s)

    s = play(s, [{@keeper, "offer_lead #{@lead}"}])
    assert_booked(s, [%{"fact" => "hook.offered", "hook" => @lead}])

    s = play(s, ["/leads"])
    assert_reply(s, "Osric")
    assert_no_booking(s)

    s = play(s, [{@keeper, "offer_lead #{@lead}"}])
    assert_refused(s, "Elara Hald was already offered the lead #{@lead}")
    assert length(offered(s)) == 1

    s = play(s, ["/ask brenna about osric"])

    assert {:ask, %Command{verb: :ask, who: "brenna", about: @lead}} =
             Scenario.last(s).outcome

    assert_no_booking(s)
  end
end
