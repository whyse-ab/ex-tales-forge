defmodule TalesForge.CharacterCreation.Slip.Fold do
  @moduledoc """
  How a `TalesForge.CharacterCreation.Slip` changes when a validated GM reply
  arrives: each field the reply holds replaces the slip's, and a field it
  leaves out keeps what the slip has. It never empties one. The origin is shown
  by its label. Plain maps only (the slip and the `Proposal`), so that `Slip`
  can call it without a compile-time cycle.
  """

  @doc "The slip after `proposal`, with the origin named by `canon`."
  @spec update(map(), map(), map()) :: map()
  def update(slip, proposal, canon) do
    %{
      slip
      | name: proposal.name || slip.name,
        origin: origin_label(canon, proposal.origin_id) || slip.origin,
        line: proposal.line || slip.line,
        appearance: proposal.appearance || slip.appearance,
        personality: proposal.personality || slip.personality
    }
  end

  defp origin_label(_canon, nil), do: nil

  defp origin_label(canon, id) do
    case Enum.find(canon.origins, &(&1.id == id)) do
      nil -> nil
      entry -> entry.label
    end
  end
end
