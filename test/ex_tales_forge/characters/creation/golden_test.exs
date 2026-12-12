defmodule TalesForge.Characters.Creation.GoldenTest do
  @moduledoc """
  Characterization tests built from current outputs: `options/1` against a
  captured fixture.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Characters.Creation, as: CC

  @fixture "test/support/fixtures/cc_options_tin_valley.exs"

  test "options/1 matches the captured output, field by field" do
    {expected, _} = Code.eval_file(@fixture)
    opts = CC.options("tin_valley")

    for key <-
          ~w(races classes occupations point_buy stat_roll skills skill_list name_max_length)a do
      assert plain(Map.fetch!(opts, key)) == Map.fetch!(expected, key), "options.#{key} changed"
    end

    for {race, i} <- Enum.with_index(expected.races) do
      got = Enum.at(opts.races, i)

      for key <- ~w(id description stats choice skill_bonus)a,
          do: assert(Map.fetch!(got, key) == Map.fetch!(race, key))
    end

    for {class, i} <- Enum.with_index(expected.classes) do
      got = Enum.at(opts.classes, i)

      for key <- ~w(id description stats skills occupation)a,
          do: assert(Map.fetch!(got, key) == Map.fetch!(class, key))
    end

    for {occ, i} <- Enum.with_index(expected.occupations) do
      got = Enum.at(opts.occupations, i)

      for key <- ~w(id description skills)a,
          do: assert(Map.fetch!(got, key) == Map.fetch!(occ, key))
    end
  end

  # Structs as plain maps, so the comparison holds whether options use structs or maps.
  defp plain(%_{} = struct), do: struct |> Map.from_struct() |> plain()
  defp plain(map) when is_map(map), do: Map.new(map, fn {k, v} -> {k, plain(v)} end)
  defp plain(list) when is_list(list), do: Enum.map(list, &plain/1)
  defp plain(other), do: other
end
