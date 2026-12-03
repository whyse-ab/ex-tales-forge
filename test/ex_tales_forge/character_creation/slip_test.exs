defmodule TalesForge.CharacterCreation.SlipTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.{Proposal, Slip}
  alias TalesForge.Game.WorldCanon

  setup_all do
    %{canon: WorldCanon.load("tin_valley")}
  end

  test "a new slip is not yet named, with a question mark for a seal" do
    slip = Slip.new()
    assert Slip.title(slip) == "Not yet named"
    assert Slip.initials(slip) == "?"
    assert slip.origin == nil and slip.line == nil
  end

  test "initials are the first letters of up to two words", %{canon: _} do
    assert Slip.initials(%Slip{name: "Senn"}) == "S"
    assert Slip.initials(%Slip{name: "senn of the adit"}) == "SO"
    assert Slip.initials(%Slip{name: "Åsa Lind"}) == "ÅL"
    assert Slip.initials(%Slip{name: "'-- "}) == "?"
  end

  test "an update fills fields, with the origin as its canon label", %{canon: canon} do
    proposal = %Proposal{
      move: :accept,
      say: "x",
      name: "Senn",
      origin_id: "miner",
      line: "Off the west road."
    }

    slip = Slip.update(Slip.new(), proposal, canon)
    assert slip.name == "Senn"
    assert slip.origin == Enum.find(canon.origins, &(&1.id == "miner")).label
    assert slip.line == "Off the west road."
    assert Slip.title(slip) == "Senn"
  end

  test "an update never empties a field", %{canon: canon} do
    slip = %Slip{name: "Senn", origin: "Miner", line: "Off the west road."}
    assert Slip.update(slip, %Proposal{move: :ask, say: "x"}, canon) == slip
  end
end
