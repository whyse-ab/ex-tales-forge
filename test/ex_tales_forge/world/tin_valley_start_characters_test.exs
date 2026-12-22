defmodule TalesForge.World.TinValleyStartCharactersTest do
  @moduledoc "Issue #1107: the Tin Valley prologue, the characters in the inn and the characters that the player knows at start."
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Pack

  @dir Path.join(:code.priv_dir(:ex_tales_forge), "adventures/tin_valley")
  @inn ~w(innkeep marit_harrow elin_harrow ness_corrow aldo_of_brennick)
  @newcomers ~w(elin_harrow ness_corrow aldo_of_brennick)

  test "the prologue opens with the last hire and ends with Marit" do
    text = File.read!(Path.join(@dir, "prologue.md"))
    assert text =~ "You were the last one Elin Harrow hired."
    assert text =~ "her mother, **Marit Harrow**."
    refute text =~ "reckoning"
  end

  test "the adventure starts with five characters in the inn and four known names" do
    adventure = Pack.load("tin_valley")
    assert Enum.sort(adventure.initial_present_npc_ids) == Enum.sort(@inn)
    assert adventure.known_at_start == @newcomers ++ ["old_rook"]
  end

  test "the inn holds five characters, the yard holds Wil and the market holds Lem" do
    at = fn id ->
      [_, loc] =
        Regex.run(~r/default_location_id: (\w+)/, File.read!(Path.join(@dir, "npcs/#{id}.md")))

      loc
    end

    for id <- @inn, do: assert(at.(id) == "valley_inn", id)
    assert at.("wil_carrow") == "inn_yard"
    assert at.("lem_drury") == "market_square"
  end

  test "each newcomer has its Appearance line in the adventure" do
    looks = Map.new(Pack.load("tin_valley").npcs, &{&1["id"], &1["appearance"]})

    assert looks["elin_harrow"] ==
             "A wiry sixteen-year-old girl in an oversized wool coat and mud-caked boots, dark hair wind-tangled and a stubborn set to her jaw."

    assert looks["ness_corrow"] ==
             "A lean woman in her early thirties with long blonde hair in tight fighting braids pulled back close to her scalp, scarred knuckles, and a well-oiled blade at her hip."

    assert looks["aldo_of_brennick"] ==
             "A broad-shouldered man in his late forties with a grey-streaked beard, a faded soldier's cloak, and steady, tired eyes."
  end

  test "a new game knows Elin, Ness and Aldo and not Marit" do
    {:ok, session} = Sessions.create_session(%{name: "Characters", adventure_id: "tin_valley"})
    _started = Chronicle.run(session.id, :start)
    chronicle = Chronicle.load(session.id)
    knows? = &Names.knows?(chronicle, Cast.player(session.id), Session.id(session.id, &1))
    for id <- @newcomers, do: assert(knows?.(id), id)
    refute knows?.("marit_harrow")
  end

  test "Caldern Voss starts with the Guild survey writ and the never_write_tin hook" do
    prospector = Enum.find(Pack.load("tin_valley").npcs, &(&1["id"] == "prospector"))
    assert Enum.any?(prospector["inventory"], &(&1["id"] == "guild_survey_writ"))
    assert Enum.any?(prospector["hooks"], &(&1["id"] == "never_write_tin"))
  end
end
