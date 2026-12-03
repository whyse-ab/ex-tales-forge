defmodule TalesForge.CharacterCreation.Slip do
  @moduledoc """
  The slip pinned beside the creation conversation: the name, the origin and
  one line of who the player is (docs/ui-suggestions/2026-12-03-character-creation).
  It fills in as the GM's `TalesForge.CharacterCreation.Proposal`s arrive, and
  only from validated ones. The name reads "Not yet named" until one is agreed.
  """

  alias TalesForge.CharacterCreation.Proposal
  alias TalesForge.Game.WorldCanon

  defstruct name: nil, origin: nil, line: nil

  @type t :: %__MODULE__{
          name: String.t() | nil,
          origin: String.t() | nil,
          line: String.t() | nil
        }

  @doc "An empty slip."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc "What the slip says after `proposal`: it fills a field and never empties one."
  @spec update(t(), Proposal.t(), WorldCanon.t()) :: t()
  def update(%__MODULE__{} = slip, %Proposal{} = p, %WorldCanon{} = canon) do
    %__MODULE__{
      name: p.name || slip.name,
      origin: origin_label(canon, p.origin_id) || slip.origin,
      line: p.line || slip.line
    }
  end

  @doc "The name, or \"Not yet named\"."
  @spec title(t()) :: String.t()
  def title(%__MODULE__{name: nil}), do: "Not yet named"
  def title(%__MODULE__{name: name}), do: name

  @doc "The seal: the first letters of up to two words of the name, or a question mark."
  @spec initials(t()) :: String.t()
  def initials(%__MODULE__{name: nil}), do: "?"

  def initials(%__MODULE__{name: name}) do
    name
    |> String.split(~r/[^\p{L}]+/u, trim: true)
    |> Enum.take(2)
    |> Enum.map_join(&String.upcase(String.first(&1)))
    |> case do
      "" -> "?"
      letters -> letters
    end
  end

  defp origin_label(_canon, nil), do: nil

  defp origin_label(canon, id) do
    case Enum.find(canon.origins, &(&1.id == id)) do
      nil -> nil
      entry -> entry.label
    end
  end
end
