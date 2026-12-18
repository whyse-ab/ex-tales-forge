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

  @purchases [:buy, :accept]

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
    |> Enum.filter(&(&1["seller"] && (&1["to"] == actor or is_nil(&1["to"]))))
    |> List.last(%{})
    |> Map.get("seller")
  end

  defp known(_rows, _actor, nil), do: nil

  defp known(rows, actor, id) do
    if id != actor and Names.knows?(rows, actor, id) and
         id in Facts.perceived(rows, actor).people,
       do: Names.shown(rows, actor, id)
  end

  @doc "The narrator input `narration` as text."
  @spec text(map()) :: String.t()
  def text(narration) do
    """
    Character: #{narration.actor}
    Engine outcome: #{outcome(narration.outcome)}
    New facts:
    #{Enum.map_join(narration.facts, "\n", &"- #{&1.kind}: #{Jason.encode!(&1.payload)}")}
    The character sees items: #{Enum.join(narration.perceives.items, ", ")}
    The character sees people, one per line:
    #{Enum.map_join(narration.perceives.people, "\n", &"- #{&1}")}
    """ <> seller_line(narration.seller)
  end

  defp seller_line(nil), do: ""
  defp seller_line(seller), do: "The seller who serves the character: #{seller}\n"

  defp outcome({:refused, reason}), do: "refused: #{reason}"
  defp outcome({_status, text}), do: text
end
