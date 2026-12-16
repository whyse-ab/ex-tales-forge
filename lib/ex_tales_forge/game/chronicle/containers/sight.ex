defmodule TalesForge.Game.Chronicle.Containers.Sight do
  @moduledoc """
  Issue #1009 (decision 0060): the things out of sight. A place can author a
  container as hidden (`%{"fact" => "hidden", "thing" => id}`). A person sees
  a hidden container, and what is in it, only after a `revealed` fact for
  that person (`%{"fact" => "revealed", "thing" => id, "who" => person}`).
  `/look` reveals nothing. An NPC that shows or tells of the thing books
  `revealed` (the chronicle request `{:reveal, npc, thing, who}`).

  This module reads the raw rows and calls no other chronicle module.
  Pure: nothing here writes.
  """

  @doc "The ids of the hidden things that are not revealed to `actor`."
  @spec hidden([map()], String.t()) :: [String.t()]
  def hidden(rows, actor) do
    facts = for %{kind: "chronicle.fact", payload: payload} <- rows, do: payload
    revealed = for %{"fact" => "revealed", "who" => ^actor, "thing" => id} <- facts, do: id
    for %{"fact" => "hidden", "thing" => id} <- facts, id not in revealed, do: id
  end

  @doc "The booking of `revealed`: `who` sees the hidden thing `thing` from now on."
  @spec reveal(String.t(), String.t()) :: {:ok, [map()], String.t()}
  def reveal(thing, who),
    do:
      {:ok, [%{"fact" => "revealed", "thing" => thing, "who" => who}],
       "The #{thing} is in sight now."}
end
