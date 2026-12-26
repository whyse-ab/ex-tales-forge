defmodule TalesForge.Game.Chronicle.Talk.Narration.Seller do
  @moduledoc """
  The seller that the chronicle narrator names after a completed purchase
  (`/buy` or `/accept`), when the character knows the seller. Pure.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names

  @purchases [:buy, :accept]

  @doc """
  The seller of a completed purchase, as `actor` sees them, when the purchase
  succeeded, the character knows the seller and the seller is here. Else nil.
  A `/buy` names the seller in `who`. An `/accept` buys the open offer, so
  it uses the last offer with a seller that is open to the actor. Other
  commands, such as `/sell`, `/decline` and `/offer`, name no seller.
  """
  @spec seller(map(), [Facts.row()], String.t()) :: String.t() | nil
  def seller(%{outcome: {:ok, _}, command: %Command{verb: verb} = c}, rows, actor)
      when verb in @purchases do
    id = if verb == :buy, do: c.who, else: offer_seller(rows, actor)
    known(rows, actor, id)
  end

  def seller(_said, _rows, _actor), do: nil

  defp offer_seller(rows, actor) do
    rows
    |> Facts.facts("offer")
    |> Enum.filter(&(&1["proposed_by"] && (&1["to"] == actor or is_nil(&1["to"]))))
    |> List.last(%{})
    |> Map.get("proposed_by")
  end

  defp known(_rows, _actor, nil), do: nil

  defp known(rows, actor, id) do
    if id != actor and Names.knows?(rows, actor, id) and
         id in Facts.perceived(rows, actor).people,
       do: Names.shown(rows, actor, id)
  end
end
