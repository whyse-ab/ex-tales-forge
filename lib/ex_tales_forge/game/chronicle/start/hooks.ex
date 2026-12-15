defmodule TalesForge.Game.Chronicle.Start.Hooks do
  @moduledoc """
  The hook facts of the starting chronicle (#899): one `hook` fact per hook
  (id, text and names) and one `knows_hook` fact per hook a character knows,
  from its definition. A `hook` fact is booked once per hook, also when two
  characters know it or the hook is booked already.
  """

  alias TalesForge.Game.Chronicle.Facts

  @doc "One `hook` fact per hook and one `knows_hook` fact per hook `who` knows."
  @spec facts(String.t(), list() | nil) :: [map()]
  def facts(who, hooks) do
    Enum.flat_map(List.wrap(hooks), fn %{"id" => id, "text" => text} = hook ->
      [
        %{"fact" => "hook", "id" => id, "text" => text, "names" => List.wrap(hook["names"])},
        %{"fact" => "knows_hook", "npc" => who, "hook" => id}
      ]
    end)
  end

  @doc "The new starting `facts` without `hook` facts the chronicle `rows` has, and with each hook once."
  @spec once([map()], [Facts.row()]) :: [map()]
  def once(facts, rows) do
    booked = for %{"id" => id} <- Facts.facts(rows, "hook"), do: id

    facts
    |> Enum.reject(&(&1["fact"] == "hook" and &1["id"] in booked))
    |> Enum.uniq_by(&if(&1["fact"] == "hook", do: {:hook, &1["id"]}, else: make_ref()))
  end
end
