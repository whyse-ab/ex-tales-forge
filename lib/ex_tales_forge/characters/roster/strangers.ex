defmodule TalesForge.Characters.Roster.Strangers do
  @moduledoc """
  The "Present NPCs" blocks of the GM prompt for the people that the
  character does not know by name (#1023, option A). Such a block has the
  person's neutral handle as `"id"` and no `"name"`. Only `"own_name"` holds
  the real name, and the GM says it only when that person gives their own
  name. The first-meeting rule gives a stranger by appearance and handle.
  """

  alias TalesForge.Characters.Cast.FirstMeeting

  @doc "The NPC `contexts` of the GM prompt as the character sees them, by slug, with `strangers` as the character does not know them."
  @spec blocks([map()], %{String.t() => map()}) :: [map()]
  def blocks(contexts, strangers), do: Enum.map(contexts, &as_seen(&1, strangers[&1["id"]]))

  # The block of a stranger: the handle, not the id or the name. Only
  # `"own_name"` holds the name.
  defp as_seen(context, nil), do: context

  defp as_seen(context, stranger) do
    context
    |> Map.delete("name")
    |> Map.merge(%{
      "id" => stranger["handle"],
      "own_name" =>
        "#{stranger["name"]}. The character does not know this name yet. " <>
          "Say it only when this person gives their own name."
    })
  end

  @doc "The GM's first-meeting rule of `contexts`, as its own block with the heading, or `\"\"` when there is none."
  @spec meeting_rule([map()], map(), %{String.t() => map()}) :: String.t()
  def meeting_rule(contexts, meeting, strangers) do
    contexts
    |> Enum.map(&{gm_name(&1, strangers[&1["id"]]), meeting[&1["id"]], Map.has_key?(&1, "hooks")})
    |> FirstMeeting.rule()
    |> case do
      nil -> ""
      rule -> "\n" <> rule <> "\n"
    end
  end

  defp gm_name(context, nil), do: context["name"]
  defp gm_name(_context, stranger), do: "#{stranger["appearance"]} (#{stranger["handle"]})"
end
