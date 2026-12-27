defmodule TalesForge.Game.Chronicle.Talk.Narration do
  @moduledoc """
  The input of the chronicle narrator (#1030): the character, the engine
  outcome, the new facts, and the items and people the character sees. Each
  present person is one line that keeps their looks together. After a completed
  purchase (`/buy` or `/accept`), the input also names the seller as the one
  who serves, when the character knows the seller. Pure: nothing here writes.
  """

  alias TalesForge.Game.Chronicle.Appearance
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Talk.Narration.Seller
  alias TalesForge.Game.Chronicle.Talk.Narration.Text

  @doc """
  What the character sees. A `/look` gives the narrator only the glance:
  appearances, no contents and no counts (#1022, decision 0064). A person
  that the character does not know by name is given by appearance (#1023).
  Otherwise each present person is one entry: a known person with their
  appearance, name and role, a stranger by appearance (#1030).
  """
  @spec perceives(Command.t(), [Facts.row()], String.t()) :: %{
          items: [String.t()],
          people: [String.t()]
        }
  def perceives(%Command{verb: :look}, rows, actor), do: Appearance.perceives(rows, actor)

  def perceives(_command, rows, actor),
    do: Map.put(Facts.perceives(rows, actor), :people, people(rows, actor))

  defp people(rows, actor) do
    Enum.map(Facts.perceived(rows, actor).people, &person(rows, actor, &1))
  end

  # A known person: appearance, name and role, on one line. A stranger: as
  # `Names.people/2` gives them, by appearance only.
  defp person(rows, actor, id) do
    looks = Names.appearance(rows, id)

    cond do
      not Names.knows?(rows, actor, id) -> Names.shown(rows, actor, id)
      is_nil(looks) -> named(rows, id)
      true -> "#{looks} (#{named(rows, id)})"
    end
  end

  defp named(rows, id) do
    case List.keyfind(Facts.things(rows), id, 0) do
      {_id, %{"role" => role}} -> "#{Facts.name(rows, id)}, the #{role}"
      _other -> Facts.name(rows, id)
    end
  end

  @doc "The seller of a completed purchase (`TalesForge.Game.Chronicle.Talk.Narration.Seller.seller/3`)."
  defdelegate seller(said, rows, actor), to: Seller

  @doc "The items that the new facts move to `actor` (`TalesForge.Game.Chronicle.Talk.Narration.Text.clues/3`)."
  defdelegate clues(facts, rows, actor), to: Text

  @doc "The narrator input `narration` as text (`TalesForge.Game.Chronicle.Talk.Narration.Text.text/1`)."
  defdelegate text(narration), to: Text
  @spec refusal_place(map(), [Facts.row()], String.t()) :: String.t() | nil
  def refusal_place(%{outcome: {:refused, _reason}}, rows, actor) do
    TalesForge.Game.Rules.Movement.name(Facts.world(rows), Facts.place(rows, actor))
  end

  def refusal_place(_said, _rows, _actor), do: nil
end
