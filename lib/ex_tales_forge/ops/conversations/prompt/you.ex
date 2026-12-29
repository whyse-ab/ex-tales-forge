defmodule TalesForge.Ops.Conversations.Prompt.You do
  @moduledoc false

  alias TalesForge.Characters

  @conversation_keys ~w(demeanor motivations skills stats)

  @spec sheet(map()) :: map()
  def sheet(data) do
    extra =
      data
      |> Map.take(@conversation_keys)
      |> Map.update("motivations", nil, &without_traits/1)
      |> Map.reject(fn {_key, value} -> value in [nil, %{}] end)

    data |> Characters.static_sheet() |> Map.merge(extra)
  end

  defp without_traits(motivations) when is_map(motivations),
    do: Map.delete(motivations, "personality_traits")

  defp without_traits(_motivations), do: nil
end
