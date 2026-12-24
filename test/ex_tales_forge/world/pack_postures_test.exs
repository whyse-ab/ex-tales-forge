defmodule TalesForge.World.PackPosturesTest do
  @moduledoc "#1224: a malformed postures list fails when the adventure loads, and the error names the file."
  # async: false - writes a temporary adventure copy under priv/adventures
  use ExUnit.Case, async: false

  alias TalesForge.World.{Adventures, Pack}

  @id "postures_load_check"
  @aldo "npcs/aldo_of_brennick.json"

  setup do
    root = Adventures.root()
    dir = Path.join(root, @id)
    File.rm_rf!(dir)
    File.cp_r!(Path.join(root, "tin_valley"), dir)
    # Without its title, the copy stays out of the adventure list of other tests.
    adventure = Path.join(dir, "adventure.md")
    File.write!(adventure, adventure |> File.read!() |> String.replace(~r/^title:.*\n/m, ""))
    on_exit(fn -> File.rm_rf!(dir) end)
    %{dir: dir}
  end

  defp put_postures!(dir, postures) do
    path = Path.join(dir, @aldo)
    aldo = path |> File.read!() |> Jason.decode!() |> Map.put("postures", postures)
    File.write!(path, Jason.encode!(aldo))
  end

  test "the copied adventure loads when its postures are valid", %{dir: dir} do
    assert %{npcs: npcs} = Pack.load(@id)
    assert Enum.any?(npcs, &(&1["id"] == "aldo_of_brennick" and is_list(&1["postures"])))
    refute Enum.any?(npcs, &Map.has_key?(&1, "__source"))
    assert File.dir?(dir)
  end

  test "a malformed postures list fails at load time and names the file", %{dir: dir} do
    put_postures!(dir, "exposed")

    error = assert_raise ArgumentError, fn -> Pack.load(@id) end
    assert error.message =~ "priv/adventures/#{@id}/#{@aldo}: postures must be a list"
  end

  test "an invalid posture maslow fails at load time and names the file", %{dir: dir} do
    put_postures!(dir, [
      %{
        "id" => "bad",
        "when" => %{},
        "maslow" => "sleepy",
        "concerns" => [%{"text" => "Stay safe"}],
        "stance" => "The character stays safe."
      }
    ])

    error = assert_raise ArgumentError, fn -> Pack.load(@id) end
    assert error.message =~ "priv/adventures/#{@id}/#{@aldo}: posture bad: maslow must be one of"
  end
end
